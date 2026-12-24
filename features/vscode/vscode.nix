# VS Code, both halves: stock VS Code system-wide (NixOS), and dots' settings,
# keybindings and per-language profiles behind dots.vscode (home-manager).
# Another flake can import just the home half (dots.features.home.vscode)
# and pick its profiles; only the profiles it lists are built, so nothing of
# the others (their extensions, their tools) reaches its system.
#
# The home module's parts (the language features, the settings, the profile
# groups, the UI-state and workspace modules) are plain Nix files under _home/,
# which import-tree skips.
{inputs, ...}: {
  features.home.vscode = {
    description = "VS Code with dots' settings, keybindings and profiles.";
    modules = [
      ({
        lib,
        pkgs,
        config,
        ...
      }: let
        cfg = config.dots.vscode;

        # The features use nix-vscode-extensions' marketplace sets. A flake that
        # imports this module without that overlay gets it here, from dots' input.
        featurePkgs =
          if pkgs ? nix-vscode-extensions
          then pkgs
          else pkgs.extend inputs.nix-vscode-extensions.overlays.default;

        globalSettings = import ./_home/settings/global;
        globalKeybindings = import ./_home/keybindings.nix;
        vscodeLib = import ./_home/lib.nix {inherit lib globalSettings globalKeybindings;};
        localFeatures = builtins.mapAttrs (_: path:
          import path {
            inherit config;
            pkgs = featurePkgs;
          }) {
          nix = ./_home/features/nix.nix;
          kdl = ./_home/features/kdl.nix;
          ocaml = ./_home/features/ocaml.nix;
          erlang = ./_home/features/erlang.nix;
          go = ./_home/features/go.nix;
          haskell = ./_home/features/haskell.nix;
          python = ./_home/features/python.nix;
          java = ./_home/features/java.nix;
          sql = ./_home/features/sql.nix;
          web = ./_home/features/web.nix;
          ssh = ./_home/features/ssh.nix;
          git = ./_home/features/git.nix;
          pdf = ./_home/features/pdf.nix;
          json = ./_home/features/json.nix;
          toml = ./_home/features/toml.nix;
          latex = ./_home/features/latex.nix;
          vsrocq = ./_home/features/vsrocq.nix;
          markdown = ./_home/features/markdown.nix;
          languagetool = ./_home/features/languagetool.nix;
          tab-groups = ./_home/features/tab-groups.nix;
          spellcheck = ./_home/features/spellcheck.nix;
          better-comments = ./_home/features/better-comments.nix;
          disable-breakpoint = ./_home/features/disable-breakpoint.nix;
          unicode-math-symbols = ./_home/features/unicode-math-symbols.nix;
          claude = ./_home/features/claude.nix;
          theme = ./_home/features/theme.nix;
          utils = ./_home/features/utils.nix;
        };
        # forest-keeper pin/patches, forester-edit, settings and keybindings live in
        # the vscode-forester flake (the single source for the Forester setup).
        # Only evaluated when a listed profile uses it.
        features =
          localFeatures
          // {
            forester = inputs.vscode-forester.lib.vscodeFeature featurePkgs;
          };
        # profile name -> its list of features (groups.nix).
        groups = import ./_home/groups.nix {inherit features;};
        otherProfiles = lib.remove "default" (lib.attrNames groups);

        profiles = ["default"] ++ cfg.profiles;
        # A profile's features: its group from groups.nix, plus Remote-SSH in every
        # profile when dots.vscode.remoteSsh is on (unique, since a group may already
        # list it). Left as the plain group when off, so that costs nothing.
        profileFeatures = name:
          if cfg.remoteSsh
          then lib.unique (groups.${name} ++ [features.ssh])
          else groups.${name};
        enabledFeatures = lib.concatMap profileFeatures profiles;

        # Programs an extension shells out to and expects on PATH (a feature's
        # `extraPath`), from the enabled profiles' features only.
        extraPath = lib.unique (lib.concatMap (f: f.extraPath or []) enabledFeatures);
      in {
        key = "dots-vscode-home";

        # features/nixd/_home.nix declares dots.nixd, which _home/features/nix.nix reads:
        # imported here so the vscode module also works when imported on its own
        # (modules dedupe by path).
        imports = [./_home/profile-ui-state.nix ./_home/workspaces.nix ../../features/nixd/_home.nix];

        options.dots.vscode = {
          profiles = lib.mkOption {
            type = lib.types.listOf (lib.types.enum otherProfiles);
            default = otherProfiles;
            defaultText = lib.literalMD "every profile in `groups.nix`";
            example = ["python" "rocq"];
            description = "The profiles to build besides `default`, which is always built. Names are those in groups.nix.";
          };
          remoteSsh = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = ''
              Whether to add Remote-SSH (Microsoft's proprietary extension, with Remote
              Explorer and Remote-SSH Edit) to every profile, and have it install Claude Code
              on each host a remote window connects to. A remote window resolves its
              connection with the extensions of the profile it opens in, so a workspace pinned
              to any profile needs it, not only the profiles whose group already lists the
              `ssh` feature. Off by default: it is unfree and most setups never connect out.
            '';
          };
          extraPath = lib.mkOption {
            type = lib.types.listOf lib.types.package;
            readOnly = true;
            internal = true;
            default = extraPath;
            description = "What the enabled profiles' features put on VS Code's PATH (their extraPath).";
          };
        };

        config = {
          programs.vscode = {
            enable = true;
            # Nix never ships setuid-root binaries in the store (only NixOS's
            # security.wrappers provides that; a standalone home-manager host has
            # none - same class of issue as the hosts repo's worklaptop/modules/wm/niri.nix's
            # swaylock/unix_chkpwd fix). Electron's chrome-sandbox helper needs to be
            # setuid-root to use the SUID sandbox, so the unwrapped nix-store vscode
            # refuses to launch a GUI window at all ("SUID sandbox helper binary...
            # is not configured correctly"). --no-sandbox skips that requirement.
            #
            # The PATH prefix is the enabled features' extraPath: erlang's (erl/rebar3,
            # which ELP needs to load a project, see features/erlang.nix), so only a
            # machine with an Erlang-using profile gets Erlang, and latex's tex-fmt
            # (LaTeX Workshop's formatter, see features/latex.nix). It is a
            # safety net while per-profile extension activation stays an upstream
            # weak point (nix-community/home-manager#7880, #8793).
            package = pkgs.symlinkJoin {
              name = "vscode-no-sandbox";
              paths = [pkgs.vscode];
              nativeBuildInputs = [pkgs.makeWrapper];
              postBuild =
                ''
                  wrapProgram $out/bin/code --add-flags "--no-sandbox"''
                + lib.optionalString (extraPath != []) " --prefix PATH : ${lib.makeBinPath extraPath}"
                + "\n";
            };
            # false because profiles beyond `default` are declared below; the module
            # itself only supports mutableExtensionsDir=true when no non-default
            # profiles exist (otherwise it's a no-op with a warning anyway).
            mutableExtensionsDir = false;
            # Must set icons manually in vscode.
            profiles = lib.genAttrs profiles (name:
              (vscodeLib.mkProfile (profileFeatures name)).profile
              // lib.optionalAttrs (name == "default") {
                enableUpdateCheck = false;
                enableExtensionUpdateCheck = false;
              });
          };

          # UI layout persistence for the profiles above (globalStorage dirs + seeding
          # from the default profile). Standalone so other configs can import it too.
          dots.vscode.profileUiState.filesContainer = "workbench.views.service.sidebar.4337fe0b-3e0d-40ce-9701-c62f345cfd7a";
        };
      })
    ];
  };

  features.nixos.vscode = {
    description = "Stock VS Code, system-wide.";
    modules = [
      ({
        config,
        lib,
        pkgs,
        ...
      }: {
        # Explicit, since an inline module has no path to be told apart by: a
        # configuration that imports it twice gets it once.
        key = "dots-vscode-nixos";

        config = {
          environment.systemPackages = with pkgs; [
            vscode
          ];
        };
      })
    ];
  };
}

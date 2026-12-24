{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    # The flake is assembled by flake-parts from the feature directories under
    # features/, each file a flake-parts module found by import-tree (the dendritic
    # layout: devlog dots/dendritic.md). flake-parts has no release tags and is
    # followed through the lock, like nixpkgs; import-tree is pinned to a tag.
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    import-tree.url = "github:vic/import-tree/v0.3.0";
    # home-manager, used for managing user configuration
    home-manager = {
      url = "github:nix-community/home-manager/master";
      # The `follows` keyword in inputs is used for inheritance.
      # Here, `inputs.nixpkgs` of home-manager is kept consistent with
      # the `inputs.nixpkgs` of the current flake,
      # to avoid problems caused by different versions of nixpkgs.
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # nix-gaming. Deliberately NOT `inputs.nixpkgs.follows = "nixpkgs"`: the one
    # package taken from it, mo2installer (gaming profile), needs a Windows-target
    # gcc that does not evaluate on our nixos-unstable ("cannot coerce a set to a
    # string: { model = "win32"; ... }", tried 2026-11-22), so it builds with
    # nix-gaming's own nixpkgs. Its NixOS modules use the host's pkgs either way.
    nix-gaming.url = "github:fufexan/nix-gaming";

    # declarative disk partitioning (used by hosts installed via nixos-anywhere)
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # stylix
    stylix = {
      url = "github:nix-community/stylix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # DankMaterialShell (niri)
    dms = {
      url = "github:AvengeMedia/DankMaterialShell/stable";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    dms-plugin-registry = {
      url = "github:AvengeMedia/dms-plugin-registry";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # DankSearch (dsearch): the indexed filesystem search DMS's Spotlight
    # launcher uses for its Files tab / `/` prefix. Home-manager module only
    # (no nixosModule), wired alongside dms.homeModules below.
    danksearch = {
      url = "github:AvengeMedia/danksearch";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # DankCalendar (dcal): standalone calendar app + sync daemon (Local,
    # Google, Microsoft, CalDAV, iCloud) in DMS's design language. Has its
    # own home-manager module (programs.dank-calendar), wired below.
    dcal = {
      url = "github:AvengeMedia/dcal";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # for non-nixos hosts
    nixgl.url = "github:nix-community/nixGL";

    # Forester VS Code setup (forest-keeper pin/patches, forester-edit
    # extension, keybindings, scripts, dev shell) around the ocaml-forester
    # fork. Pick up changes with `nix flake update vscode-forester`.
    vscode-forester = {
      url = "github:thecathe/vscode-forester";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # vscode extensions
    nix-vscode-extensions = {
      url = "github:nix-community/nix-vscode-extensions";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # mddog https://github.com/qu8n/mddog
    mddog = {
      url = "github:qu8n/mddog";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    ## onto nvim plugin
    #   onto-nvim = {
    #     # url = "path:/home/cathe/Documents/git/thecathe/ontocaml";
    #     url = "github:thecathe/ontocaml";
    #     inputs.nixpkgs.follows = "nixpkgs";
    #   };
  };

  # dots defines no machines. Each host lives in its own flake (my own are in the
  # `hosts` repo) and consumes the constructors and module sets exported here,
  # reusing this flake's inputs so there is a single set of version pins.
  #
  # Every output is defined by a flake-parts module under features/: import-tree
  # imports each .nix file there, so a file is part of the flake by being in the
  # directory. A path with a component starting `_` is skipped, which is where a
  # feature keeps its plain Nix files (packages, data, the modules it imports).
  # features/flake/ holds what is the flake's own rather than a feature's: the
  # module sets hosts import, the tools, the checks and the templates.
  outputs = inputs:
    inputs.flake-parts.lib.mkFlake {inherit inputs;} {
      imports = [(inputs.import-tree ./features)];
    };
}

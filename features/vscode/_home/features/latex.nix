{pkgs, ...}: {
  # The formatter LaTeX Workshop runs (`formatting.latex` below); on VS Code's
  # PATH so Format Document works without a project devShell.
  extraPath = [pkgs.tex-fmt];

  extensions =
    [
      pkgs.vscode-extensions.james-yu.latex-workshop
    ]
    ++ [pkgs.nix-vscode-extensions.vscode-marketplace-release-universal.phr0s.bib];
  settings = {
    "[latex]" = {
      "editor" = {
        "foldingStrategy" = "indentation";
        # `bounded` wraps at whichever is smaller, the viewport or the
        # column, so a narrow pane still wraps. Alt+Z toggles between this
        # and off; `wordWrapColumn` would only ever wrap at column 72.
        "wordWrap" = "bounded";
        "wordWrapColumn" = 72;
        "rulers" = [72];
        "defaultFormatter" = "James-Yu.latex-workshop";
        # Formatting is on request only (Format Document, Shift+Alt+F), not
        # on every save, which is also what compiles.
        "formatOnSave" = false;
        "formatOnPaste" = false;
      };
    };
    "workbench" = {
      "editorAssociations" = {
        "*.pdf" = "latex-workshop-pdf-hook";
      };
    };
    "latex-workshop" = {
      "formatting" = {
        # The extension's default is "none", which makes a format request
        # (including formatOnSave) fail with "Please set your LaTeX
        # formatter". tex-fmt runs with `--nowrap` by default here, so it
        # leaves line breaks alone.
        "latex" = "tex-fmt";
      };
      "intellisense.unimathsymbols.enabled" = true;
      "linting.chktex.convertOutput.column.enabled" = false;
      "latex" = {
        "watch.pdf.delay" = 500;
        "search.rootFiles.exclude" = ["_*_only.tex"];
        "search.rootFiles.include" = ["main.tex"];
        "tools" = [
          {
            "name" = "tectonic";
            "command" = "tectonic";
            "args" = [
              "--synctex"
              "--keep-logs"
              "%DOC%.tex"
            ];
            "env" = {};
          }
          {
            # both need the `latex-texlive` template's devShell active (real
            # texlive) — not available from the global tectonic-only install
            "name" = "latexmk";
            "command" = "latexmk";
            "args" = [
              "-shell-escape"
              "-synctex=1"
              "-interaction=nonstopmode"
              "-file-line-error"
              "-pdf"
              "-outdir=%OUTDIR%"
              "%DOC%"
            ];
            "env" = {};
          }
          {
            "name" = "lualatexmk";
            "command" = "latexmk";
            "args" = [
              "-synctex=1"
              "-interaction=nonstopmode"
              "-file-line-error"
              "-lualatex"
              "-outdir=%OUTDIR%"
              "%DOC%"
            ];
            "env" = {};
          }
        ];
        "recipes" = [
          {
            "name" = "tectonic";
            "tools" = ["tectonic"];
          }
          {
            "name" = "latexmk";
            "tools" = ["latexmk"];
          }
          {
            "name" = "lualatexmk";
            "tools" = ["lualatexmk"];
          }
        ];
      };
      "view" = {
        "outline.sections" = [
          "part"
          "chapter"
          "section"
          "subsection"
          "subsubsection"
          "paragraph"
        ];
        "pdf" = {
          "trim" = 3;
          "viewer" = "tab";
          "zoom" = "page-width";
          "invertMode" = {
            "grayscale" = 0.2;
            "brightness" = 1.5;
          };
        };
      };
    };
  };
}

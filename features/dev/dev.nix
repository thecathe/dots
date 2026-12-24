# dev: development tools, a bundle: only `needs`.
{
  features.home.dev = {
    description = "development: VS Code, LaTeX, OCaml, and the repos and group commands.";
    needs = ["vscode" "latex" "opam" "repos" "group"];
  };

  features.nixos.dev = {
    description = "development: VS Code and Docker.";
    needs = ["vscode" "docker"];
  };
}

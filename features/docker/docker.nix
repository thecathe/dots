# docker: Docker, opt-in (membership of the docker group is root-equivalent).
{
  features.nixos.docker = {
    description = "Docker, with the user in the docker group. Membership of it is root-equivalent: anyone in it can start a privileged container.";
    modules = [./_nixos.nix];
    needs = ["identity"];
  };
}

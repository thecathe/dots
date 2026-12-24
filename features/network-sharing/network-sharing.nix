# network-sharing: Samba file sharing, advertised on the local network (wsdd, avahi).
{
  features.nixos.samba = {
    description = "Samba file sharing, advertised on the local network (wsdd, avahi).";
    modules = [./_nixos.nix];
    needs = ["identity"];
  };
}

# globalprotect: the GlobalProtect VPN client as a dots.services entry.
{
  features.home.globalprotect = {
    description = "The globalprotect command (GlobalProtect VPN through gpclient). The host sets `dots.globalprotect.portal`.";
    modules = [./_home.nix];
    needs = ["services"];
  };
}

# dank: DankMaterialShell, the bar, launcher and desktop shell, with dots' plugins
# (curated menu, services and repositories menus, the dictation indicator), search,
# calendar and display profiles. Its settings files stay in modules/home/dank/, where
# DMS edits them through the checkout (dots.checkout).
{inputs, ...}: {
  features.home.dank = {
    description = "DankMaterialShell with its menus and settings handling.";
    modules = [
      inputs.dms.homeModules.dank-material-shell
      inputs.dms-plugin-registry.homeModules.default
      inputs.danksearch.homeModules.default
      inputs.dcal.homeModules.default
      ./_home
    ];
    needs = ["services"];
  };

  features.nixos.dank = {
    description = "The system half of DankMaterialShell: the upstream modules alone.";
    modules = [
      inputs.dms.nixosModules.dank-material-shell
      inputs.dms-plugin-registry.nixosModules.default
    ];
  };
}

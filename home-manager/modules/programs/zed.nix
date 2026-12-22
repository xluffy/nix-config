{
  lib,
  pkgs-unstable,
  hasGUI ? true,
  ...
}:
lib.mkIf hasGUI {
  home.packages = [pkgs-unstable.zed-editor];

  xdg.configFile = {
    "zed/settings.json".source = ../../config/zed/settings.json;
    "zed/keymap.json".source = ../../config/zed/keymap.json;
  };
}

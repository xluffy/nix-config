{
  config,
  lib,
  pkgs,
  pkgs-unstable,
  hasGUI ? true,
  ...
}: {
  home.packages = pkgs.lib.optionals hasGUI (with pkgs;
    [
      _1password-gui
      # draw.io CLI needs a display, so install the renderer on GUI hosts only.
      mermaid-drawio
      pkgs-unstable.bruno
      pkgs-unstable.tailscale
    ]
    ++ (pkgs.lib.optionals pkgs.stdenv.hostPlatform.isDarwin [
      pkgs-unstable.betterdisplay
      commander-one
      flux-markdown
      hex
      oh-my-token
      tinycast
    ]));

  # Spotlight does not index symlinks. Copy the apps so Spotlight finds them.
  targets.darwin = pkgs.lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    linkApps.enable = false;
    copyApps.enable = true;
  };

  # Start oh-my-token at login. `open` starts the app through LaunchServices and
  # only brings it to the front when it already runs.
  launchd.agents.oh-my-token = lib.mkIf (hasGUI && pkgs.stdenv.hostPlatform.isDarwin) {
    enable = true;
    config = {
      ProgramArguments = [
        "/usr/bin/open"
        "-a"
        "${config.home.homeDirectory}/${config.targets.darwin.copyApps.directory}/oh-my-token.app"
      ];
      RunAtLoad = true;
    };
  };
}

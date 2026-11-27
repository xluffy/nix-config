{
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
      pkgs-unstable.karabiner-elements
      flux-markdown
      oh-my-token
    ]));

  # Spotlight does not index symlinks. Copy the apps so Spotlight finds them.
  targets.darwin = pkgs.lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    linkApps.enable = false;
    copyApps.enable = true;
  };
}

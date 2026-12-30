# Step 6 (phase 2): base system. Time zone, locale, Nix settings, and packages.
# base.nix sets the Nix experimental features and system.stateVersion.
{pkgs, ...}: {
  time.timeZone = "Asia/Ho_Chi_Minh";
  i18n.defaultLocale = "en_US.UTF-8";

  nix = {
    settings = {
      trusted-users = ["root"];
      auto-optimise-store = true;
    };
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 14d";
    };
  };

  environment.systemPackages = with pkgs; [
    dig
    git
    htop
    iw
    vim
  ];
}

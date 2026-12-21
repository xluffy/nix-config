# Step 6: base system. Time zone, locale, Nix settings, and packages.
{pkgs, ...}: {
  time.timeZone = "Asia/Ho_Chi_Minh";
  i18n.defaultLocale = "en_US.UTF-8";

  nix = {
    settings = {
      experimental-features = ["nix-command" "flakes"];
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

  # Do not change after the install. It is not the NixOS version.
  system.stateVersion = "26.05";
}

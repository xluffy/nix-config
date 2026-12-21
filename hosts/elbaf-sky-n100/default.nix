# NixOS system for the N100 Mini PC (Shenzhen Jumper, Intel N100).
# Step 1: the OS only. The DNS services come later (docs/006-dns-adblock-research.md).
{
  config,
  pkgs,
  ...
}: let
  keys = import ../../secrets/keys.nix;
in {
  imports = [
    ./hardware-configuration.nix
    ./disk.nix
    ./network.nix
    ./hardening.nix
  ];

  time.timeZone = "Asia/Ho_Chi_Minh";
  i18n.defaultLocale = "en_US.UTF-8";

  # systemd-boot. The ESP is /boot/efi. Kernels and initrds are in the XBOOTLDR partition /boot.
  boot.loader = {
    systemd-boot = {
      enable = true;
      xbootldrMountPoint = "/boot";
      # /boot is 512M. Each generation with a new kernel needs about 60M to 80M.
      configurationLimit = 5;
    };
    efi = {
      efiSysMountPoint = "/boot/efi";
      canTouchEfiVariables = true;
    };
  };

  # Nix owns all users and passwords. `passwd` changes do not stay.
  age.secrets.n100-admin-password.file = ../../secrets/n100-admin-password.age;
  users = {
    mutableUsers = false;
    users = {
      # No password login for root. SSH key only.
      root = {
        hashedPassword = "!";
        openssh.authorizedKeys.keys = [keys.users.xluffy];
      };
      xluffy-zzbot = {
        isNormalUser = true;
        extraGroups = ["wheel"];
        hashedPasswordFile = config.age.secrets.n100-admin-password.path;
        openssh.authorizedKeys.keys = [keys.users.xluffy];
      };
    };
  };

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

  system.stateVersion = "26.05";
}

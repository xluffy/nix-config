# Phase 1: the minimum system. `just n100-install` installs only this file.
# It has a small download, so the install works on a slow internet connection.
# After the first boot, the N100 joins the Wi-Fi and starts SSH. It needs no screen, keyboard, or USB stick.
# Phase 2 (default.nix) adds 06-system.nix and 07-hardening.nix with `just n100-deploy`.
{lib, ...}: {
  imports = [
    ./01-disk.nix
    ./02-hardware-configuration.nix
    ./03-boot.nix
    ./04-network.nix
    ./05-users.nix
  ];

  # SSH is in phase 1, because phase 2 needs SSH to deploy.
  services.openssh = {
    enable = true;
    openFirewall = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      # root: SSH key only. `just n100-deploy` logs in as root.
      PermitRootLogin = "prohibit-password";
      AllowUsers = ["root" "xluffy-zzbot"];
    };
    hostKeys = [
      {
        path = "/etc/ssh/ssh_host_ed25519_key";
        type = "ed25519";
      }
    ];
  };

  # mDNS: the Mac finds the N100 as elbaf-sky-n100.local on each network. You do not need the IP address.
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    openFirewall = true;
    settings.publish = {
      disable-publishing = false;
      publish-addresses = true;
    };
  };

  nix.settings.experimental-features = ["nix-command" "flakes"];

  # Less to download in phase 1. No manuals, no default packages.
  documentation.enable = lib.mkDefault false;
  environment.defaultPackages = lib.mkDefault [];

  # Do not change after the install. It is not the NixOS version.
  system.stateVersion = "26.05";
}

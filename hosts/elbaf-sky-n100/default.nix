# NixOS system for the N100 Mini PC (Shenzhen Jumper, Intel N100).
# Role: DNS ad blocker for the home LAN. See docs/006-dns-adblock-research.md.
{
  lib,
  pkgs,
  ...
}: let
  # The key of the admin user. The same key is in secrets/secrets.nix.
  adminKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAII6gzw6c40c8zowzZ6nR8iRwsYy0qg2sNvro09nFtTzF";
in {
  imports = [
    ./hardware-configuration.nix
    ./disk.nix
    ./dns.nix
  ];

  networking = {
    hostName = "elbaf-sky-n100";
    # systemd-networkd with DHCP on every Ethernet port.
    # Set a DHCP reservation on the router, or change systemd.network to a static address.
    useDHCP = false;
    useNetworkd = true;
    # The host uses its own AdGuard Home. Quad9 is the fallback when AdGuard Home stops.
    nameservers = ["127.0.0.1" "9.9.9.9"];
  };
  services.resolved.enable = false;

  time.timeZone = "Asia/Ho_Chi_Minh";
  i18n.defaultLocale = "en_US.UTF-8";

  boot.loader = {
    systemd-boot = {
      enable = true;
      configurationLimit = 10;
    };
    efi.canTouchEfiVariables = true;
  };

  systemd.network.networks."10-lan" = {
    matchConfig.Name = "en*";
    networkConfig = {
      DHCP = "yes";
      IPv6AcceptRA = true;
    };
    # Ignore the DNS servers from the router. The host uses networking.nameservers.
    dhcpV4Config.UseDNS = false;
    dhcpV6Config.UseDNS = false;
    ipv6AcceptRAConfig.UseDNS = false;
  };

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "prohibit-password";
    };
  };

  users.users = {
    root.openssh.authorizedKeys.keys = [adminKey];
    xluffy-zzbot = {
      isNormalUser = true;
      extraGroups = ["wheel"];
      openssh.authorizedKeys.keys = [adminKey];
    };
  };
  # The admin user has no password. Log in with the SSH key only.
  security.sudo.wheelNeedsPassword = false;

  nix = {
    settings = {
      experimental-features = ["nix-command" "flakes"];
      trusted-users = ["root" "@wheel"];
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
    vim
  ];

  # The box must run all the time. Do not suspend.
  systemd.sleep.settings.Sleep = {
    AllowSuspend = false;
    AllowHibernation = false;
  };

  system.stateVersion = lib.mkDefault "26.05";
}

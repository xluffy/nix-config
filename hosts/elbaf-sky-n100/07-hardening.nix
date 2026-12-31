# Step 7 (phase 2): OS hardening and tweaks for a server on the home LAN.
# Threat model: other devices on the LAN, and services that a bug can take over.
# Physical access to the box is out of scope.
{lib, ...}: let
  inherit (import ./addresses.nix) lanIp lanSubnet tailscaleIp;
in {
  boot = {
    loader.systemd-boot.editor = false; # No kernel command line changes at the boot menu (init=/bin/sh).
    tmp.cleanOnBoot = true;

    kernel.sysctl = {
      # Kernel
      "kernel.kptr_restrict" = 2;
      "kernel.dmesg_restrict" = 1;
      "kernel.unprivileged_bpf_disabled" = 1;
      "net.core.bpf_jit_harden" = 2;
      "kernel.yama.ptrace_scope" = 1;
      "kernel.sysrq" = 0;
      "kernel.perf_event_paranoid" = 3;
      "dev.tty.ldisc_autoload" = 0;
      "fs.protected_fifos" = 2;
      "fs.protected_regular" = 2;
      "fs.suid_dumpable" = 0;

      # Network: no routing, no redirects, no source routes.
      "net.ipv4.conf.all.rp_filter" = 1;
      "net.ipv4.conf.default.rp_filter" = 1;
      "net.ipv4.conf.all.accept_redirects" = 0;
      "net.ipv4.conf.default.accept_redirects" = 0;
      "net.ipv4.conf.all.secure_redirects" = 0;
      "net.ipv4.conf.default.secure_redirects" = 0;
      "net.ipv4.conf.all.send_redirects" = 0;
      "net.ipv4.conf.default.send_redirects" = 0;
      "net.ipv4.conf.all.accept_source_route" = 0;
      "net.ipv4.conf.default.accept_source_route" = 0;
      "net.ipv6.conf.all.accept_redirects" = 0;
      "net.ipv6.conf.default.accept_redirects" = 0;
      "net.ipv6.conf.all.accept_source_route" = 0;
      "net.ipv6.conf.default.accept_source_route" = 0;
      "net.ipv4.icmp_echo_ignore_broadcasts" = 1;
      "net.ipv4.icmp_ignore_bogus_error_responses" = 1;
      "net.ipv4.tcp_syncookies" = 1;
      "net.ipv4.tcp_rfc1337" = 1;

      # Tweaks: more UDP buffer for DNS and QUIC.
      "net.core.rmem_max" = 7500000;
      "net.core.wmem_max" = 7500000;
    };

    # Kernel modules that this box does not use.
    blacklistedKernelModules = [
      # Old or rare network protocols
      "dccp"
      "sctp"
      "rds"
      "tipc"
      "n-hdlc"
      "ax25"
      "netrom"
      "x25"
      "rose"
      "decnet"
      "econet"
      "af_802154"
      "ipx"
      "appletalk"
      "psnap"
      "p8023"
      "p8022"
      "can"
      "atm"
      # Rare file systems
      "cramfs"
      "freevxfs"
      "jffs2"
      "hfs"
      "hfsplus"
      "squashfs"
      "udf"
      # Hardware that the box does not use
      "firewire-core"
      "thunderbolt"
      "bluetooth"
      "btusb"
    ];
  };

  # No kexec and no hibernation. This also protects the kernel image in memory.
  security = {
    protectKernelImage = true;
    sudo.execWheelOnly = true;
    # xluffy-zzbot needs the password in secrets/n100-root-password.age for sudo.
    sudo.wheelNeedsPassword = true;
  };
  hardware.bluetooth.enable = false;

  # base.nix enables SSH with keys only. These settings add more limits.
  # Phase 2: SSH listens only on the LAN IP and the Tailscale IP. The firewall accepts only the LAN and tailscale0.
  services.openssh = {
    openFirewall = lib.mkForce false;
    listenAddresses = [
      {
        addr = lanIp;
        port = 22;
      }
      {
        addr = tailscaleIp;
        port = 22;
      }
    ];
    settings = {
      MaxAuthTries = 3;
      LoginGraceTime = 30;
      X11Forwarding = false;
      AllowAgentForwarding = false;
      AllowTcpForwarding = false;
      AllowStreamLocalForwarding = false;
      ClientAliveInterval = 300;
      ClientAliveCountMax = 2;
    };
  };

  # mDNS only on the Wi-Fi. base.nix opens port 5353 for all sources. Phase 2 accepts only the LAN.
  # Avahi is service discovery on a local network via the mDNS/DNS-SD protocol.
  # Compatible technology is found in Apple MacOS X (branded "Bonjour" and sometimes "Zeroconf", help connect via hostname.local
  services.avahi = {
    settings.server.allow-interfaces = ["wlan0"];
    openFirewall = lib.mkForce false;
  };

  networking.firewall = {
    enable = true;
    allowPing = true;
    logRefusedConnections = false;
    interfaces.tailscale0.allowedTCPPorts = [22];
    extraCommands = ''
      iptables -A nixos-fw -p tcp -s ${lanSubnet} --dport 22 -j nixos-fw-accept
      iptables -A nixos-fw -i wlan0 -p udp -s ${lanSubnet} --dport 5353 -j nixos-fw-accept
      ip6tables -A nixos-fw -i wlan0 -p udp -s fe80::/10 --dport 5353 -j nixos-fw-accept
    '';
  };

  # Only wheel can use the Nix daemon.
  nix.settings.allowed-users = ["@wheel"];

  # No core dumps. They can hold secrets.
  security.pam.loginLimits = [
    {
      domain = "*";
      item = "core";
      type = "hard";
      value = "0";
    }
  ];

  # Remove the default packages (perl, rsync, strace).
  environment.defaultPackages = lib.mkForce [];

  # Tweaks for a small box that runs all the time.
  services = {
    thermald.enable = true; # Intel thermal control
    fstrim.enable = true; # Weekly TRIM for the SSD
    journald.settings.Journal = {
      SystemMaxUse = "500M";
      MaxRetentionSec = "1month";
    };
  };
  zramSwap = {
    enable = true;
    memoryPercent = 25;
  };
  systemd = {
    coredump.settings.Coredump.Storage = "none";
    # The box must run all the time. No sleep.
    sleep.settings.Sleep = {
      AllowSuspend = false;
      AllowHibernation = false;
      AllowHybridSleep = false;
      AllowSuspendThenHibernate = false;
    };
    targets = {
      sleep.enable = false;
      suspend.enable = false;
      hibernate.enable = false;
      hybrid-sleep.enable = false;
    };
  };
}

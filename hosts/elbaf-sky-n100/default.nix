# NixOS system for the N100 Mini PC (Shenzhen Jumper, Intel N100).
# The install has 2 phases, because the internet at home is slow:
#
#   Phase 1 (base.nix, `just n100-install`): disk, boot, Wi-Fi, users, SSH, and mDNS.
#   Phase 2 (this file, `just n100-deploy`): all other settings. Do it on a fast network.
#
# The number in each file name is the order in which the system comes up.
# Read the files in that order:
#
#   01-disk.nix                    disko erases and partitions the disk (install only)
#   02-hardware-configuration.nix  kernel modules and CPU (nixos-anywhere writes it at install)
#   03-boot.nix                    systemd-boot loads the kernel
#   04-network.nix                 Wi-Fi and DHCP (needs the agenix secret n100-wifi)
#   05-users.nix                   root and xluffy-zzbot, SSH keys, sudo password
#   06-system.nix                  time zone, locale, Nix settings, and packages (phase 2)
#   07-hardening.nix               kernel, SSH, sudo, firewall, and system tweaks (phase 2)
#   08-tailscale.nix               Tailscale VPN (phase 2)
#   10-dns.nix                     AdGuard Home with DoH to Quad9, and the web UI on the tailnet (phase 2, docs/006-dns-adblock-research.md)
#
# addresses.nix has the LAN IP and the Tailscale IP. 07-hardening.nix and 10-dns.nix use them.
{
  imports = [
    ./base.nix
    ./06-system.nix
    ./07-hardening.nix
    ./08-tailscale.nix
    ./10-dns.nix
  ];
}

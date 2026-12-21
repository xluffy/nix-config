# NixOS system for the N100 Mini PC (Shenzhen Jumper, Intel N100).
# The number in each file name is the order in which the system comes up.
# Read the files in that order:
#
#   01-disk.nix                    disko erases and partitions the disk (install only)
#   02-hardware-configuration.nix  kernel modules and CPU (nixos-anywhere writes it at install)
#   03-boot.nix                    systemd-boot loads the kernel
#   04-network.nix                 Wi-Fi and DHCP (needs the agenix secret n100-wifi)
#   05-users.nix                   root and xluffy-zzbot, SSH keys, sudo password
#   06-system.nix                  time zone, locale, Nix settings, and packages
#   07-hardening.nix               kernel, SSH, sudo, firewall, and system tweaks
#
# Later: 10-dns.nix for AdGuard Home and Unbound (docs/006-dns-adblock-research.md).
{
  imports = [
    ./01-disk.nix
    ./02-hardware-configuration.nix
    ./03-boot.nix
    ./04-network.nix
    ./05-users.nix
    ./06-system.nix
    ./07-hardening.nix
  ];
}

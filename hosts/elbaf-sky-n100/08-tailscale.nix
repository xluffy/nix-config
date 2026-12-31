# Step 8 (phase 2): Tailscale VPN. The admin device reaches SSH and the AdGuard Home web UI over the tailnet.
# After the first deploy, log in one time on the N100: `sudo tailscale up`.
# No open port from the internet. Tailscale connects out through NAT, or through the Tailscale relays (DERP).
# tailscale0 is not a trusted interface. 07-hardening.nix and 10-dns.nix open only SSH and the web UI on it.
{
  services.tailscale = {
    enable = true;
    openFirewall = false;
    # Tailscale DNS (100.100.100.100) replaces /etc/resolv.conf. The N100 must use AdGuard Home (10-dns.nix), so turn it off.
    extraSetFlags = ["--accept-dns=false"];
  };
}

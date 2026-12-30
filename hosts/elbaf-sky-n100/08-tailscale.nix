# Step 8 (phase 2): Tailscale VPN. Reach the N100 from outside the home LAN.
# After the first deploy, log in one time on the N100: `sudo tailscale up`.
# The firewall opens only UDP port 41641 for direct connections.
# tailscale0 is not a trusted interface, so only the open ports (SSH) work over the tailnet.
{
  services.tailscale = {
    enable = true;
    openFirewall = true;
  };
}

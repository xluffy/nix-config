# The fixed addresses of the N100. 07-hardening.nix and 10-dns.nix use them.
# The addresses are not in git. Set them in .envrc.local (gitignored):
#
#   export N100_LAN_IP="<the LAN IP of the N100>"         # the DHCP reservation on the router
#   export N100_LAN_SUBNET="<the LAN subnet, a.b.c.0/24>"
#   export N100_TAILSCALE_IP="<the Tailscale IP of the N100>"  # `tailscale ip -4` on the N100
#
# builtins.getEnv needs an impure eval (`just n100-deploy`). A pure eval (`just check`) gets the
# documentation addresses below and a warning. `just n100-deploy` stops if a variable is not set.
let
  get = name: fallback: let
    value = builtins.getEnv name;
  in
    if value == ""
    then fallback
    else value;
  names = ["N100_LAN_IP" "N100_LAN_SUBNET" "N100_TAILSCALE_IP"];
in {
  lanIp = get "N100_LAN_IP" "192.0.2.10";
  lanSubnet = get "N100_LAN_SUBNET" "192.0.2.0/24";
  tailscaleIp = get "N100_TAILSCALE_IP" "100.64.0.10";
  missing = builtins.filter (name: builtins.getEnv name == "") names;
}

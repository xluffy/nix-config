# Step 4: network. iwd joins the Wi-Fi. systemd-networkd gets the address with DHCP.
# The Wi-Fi passwords are in secrets/n100-wifi.age (psk_home=<password>, psk_setup=<password>).
# At boot, iwd-known-networks writes them to /var/lib/iwd. Then iwd connects automatically.
# To scan and join another Wi-Fi, run `impala` (a TUI for iwd). The wheel group needs no sudo.
# iwd keeps the networks from impala in /var/lib/iwd, so they stay after a reboot.
{
  config,
  lib,
  pkgs,
  ...
}: let
  # The SSID is not in git. Set N100_WIFI_SSID in .envrc.local.
  # builtins.getEnv needs an impure eval. A pure eval gets "".
  envSsid = builtins.getEnv "N100_WIFI_SSID";
  wifiSsid =
    if envSsid == ""
    then "CHANGE_ME"
    else envSsid;
  # Optional: the Wi-Fi at the place with fast internet, for phase 2. Set N100_WIFI_SSID_SETUP in .envrc.local.
  setupSsid = builtins.getEnv "N100_WIFI_SSID_SETUP";
in {
  warnings = lib.optional (wifiSsid == "CHANGE_ME") "elbaf-sky-n100: set N100_WIFI_SSID in .envrc.local and use an impure eval.";

  age.secrets.n100-wifi.file = ../../secrets/n100-wifi.age;

  networking = {
    hostName = "elbaf-sky-n100";
    useDHCP = false;
    useNetworkd = true;
    # Public DNS servers. Change to 127.0.0.1 when the DNS services run on this host.
    nameservers = ["9.9.9.9" "1.1.1.1"];
    # iwd only connects. systemd-networkd does DHCP (EnableNetworkConfiguration is off by default).
    wireless.iwd.enable = true;
  };
  services.resolved.enable = false;

  environment.systemPackages = [pkgs.impala];

  # Write the Wi-Fi networks from the agenix secret as iwd known networks.
  # iwd names the file <SSID>.psk. An SSID with other characters than [A-Za-z0-9 _-] uses =<hex>.psk.
  systemd.services.iwd-known-networks = {
    description = "Write the iwd known networks from secrets/n100-wifi.age";
    before = ["iwd.service"];
    requiredBy = ["iwd.service"];
    # Run again at deploy when the secret changes. The path in /run/agenix stays the same.
    restartTriggers = [config.age.secrets.n100-wifi.file];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      UMask = "0077";
    };
    script = ''
      secret=${config.age.secrets.n100-wifi.path}
      write_network() {
        local ssid="$1" key="$2" pass name
        pass="$(sed -n "s/^$key=//p" "$secret" | head -n 1)"
        if [ -z "$pass" ]; then
          echo "No $key in $secret" >&2
          return 0
        fi
        if printf '%s' "$ssid" | grep -q '^[A-Za-z0-9 _-]*$'; then
          name="$ssid"
        else
          name="=$(printf '%s' "$ssid" | od -An -tx1 | tr -d ' \n')"
        fi
        mkdir -p /var/lib/iwd
        printf '[Security]\nPassphrase=%s\n' "$pass" > "/var/lib/iwd/$name.psk"
      }
      write_network ${lib.escapeShellArg wifiSsid} psk_home
      ${lib.optionalString (setupSsid != "") "write_network ${lib.escapeShellArg setupSsid} psk_setup"}
    '';
  };

  # Set a DHCP reservation on the router, so the IP address does not change.
  systemd.network.networks."10-wlan" = {
    matchConfig.Name = "wl*";
    networkConfig = {
      DHCP = "yes";
      IPv6AcceptRA = true;
    };
    # Ignore the DNS servers from the router. The host uses networking.nameservers.
    dhcpV4Config.UseDNS = false;
    dhcpV6Config.UseDNS = false;
    ipv6AcceptRAConfig.UseDNS = false;
    linkConfig.RequiredForOnline = "routable";
  };

  # Wi-Fi power saving adds delay to each DNS answer. Turn it off.
  systemd.services.wifi-powersave-off = {
    description = "Turn off Wi-Fi power saving";
    after = ["iwd.service"];
    wantedBy = ["multi-user.target"];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    path = [pkgs.iw];
    script = ''
      for dev in /sys/class/net/wl*; do
        [ -e "$dev" ] || continue
        iw dev "$(basename "$dev")" set power_save off || true
      done
    '';
  };
}

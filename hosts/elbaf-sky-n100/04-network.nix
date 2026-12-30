# Step 4: network. Wi-Fi only. The N100 has no Ethernet port.
# wpa_supplicant joins the Wi-Fi. systemd-networkd gets the address with DHCP.
# The Wi-Fi passwords are in secrets/n100-wifi.age (psk_home=<password>, psk_setup=<password>).
# The N100 connects automatically at boot. It tries the home Wi-Fi first, then the setup Wi-Fi.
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

    wireless = {
      enable = true;
      secretsFile = config.age.secrets.n100-wifi.path;
      networks =
        {
          ${wifiSsid} = {
            pskRaw = "ext:psk_home";
            priority = 10;
          };
        }
        // lib.optionalAttrs (setupSsid != "") {
          ${setupSsid} = {
            pskRaw = "ext:psk_setup";
            priority = 5;
          };
        };
    };
  };
  services.resolved.enable = false;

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
    after = ["wpa_supplicant.service"];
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

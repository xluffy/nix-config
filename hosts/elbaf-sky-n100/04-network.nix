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
  # If it is empty, use N100_WIFI_SSID.
  envSetupSsid = builtins.getEnv "N100_WIFI_SSID_SETUP";
  setupSsid =
    if envSetupSsid == ""
    then envSsid
    else envSetupSsid;

  # The script is plain bash in its own file. writeShellApplication runs ShellCheck on it at build time.
  iwdKnownNetworks = pkgs.writeShellApplication {
    name = "iwd-known-networks";
    runtimeInputs = [pkgs.coreutils];
    bashOptions = ["nounset" "pipefail"];
    text = builtins.readFile ./scripts/iwd-known-networks;
  };
  networkArgs =
    [wifiSsid "psk_home"]
    # Do not write the same SSID two times. psk_setup would replace psk_home.
    ++ lib.optionals (setupSsid != "" && setupSsid != wifiSsid) [setupSsid "psk_setup"];
in {
  warnings = lib.optional (wifiSsid == "CHANGE_ME") "elbaf-sky-n100: set N100_WIFI_SSID in .envrc.local and use an impure eval.";

  age.secrets.n100-wifi.file = ../../secrets/n100-wifi.age;

  networking = {
    hostName = "elbaf-sky-n100";
    useDHCP = false;
    useNetworkd = true;
    # IPv4 only on the LAN. This sets the net.ipv6.conf.*.disable_ipv6 sysctls to 1.
    enableIPv6 = false;
    # Public DNS servers for phase 1. Phase 2 (10-dns.nix) uses AdGuard Home on 127.0.0.1 first.
    nameservers = ["9.9.9.9" "1.1.1.1"];
    # iwd only connects. systemd-networkd does DHCP (EnableNetworkConfiguration is off by default).
    wireless.iwd.enable = true;
  };
  services.resolved.enable = false;

  environment.systemPackages = [pkgs.impala];

  # Write the Wi-Fi networks from the agenix secret as iwd known networks (scripts/iwd-known-networks).
  systemd.services.iwd-known-networks = {
    description = "Write the iwd known networks from secrets/n100-wifi.age";
    before = ["iwd.service"];
    # wantedBy, not requiredBy: with Requires=, a restart of this unit also restarts iwd, and the Wi-Fi goes down.
    # iwd watches /var/lib/iwd, so it reads the new password without a restart.
    wantedBy = ["iwd.service"];
    # Run again at deploy when the secret changes. The path in /run/agenix stays the same.
    restartTriggers = [config.age.secrets.n100-wifi.file];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      UMask = "0077";
    };
    # script runs in bash, so escapeShellArgs is safe. ExecStart would expand % and $ in an SSID.
    script = lib.escapeShellArgs (["${iwdKnownNetworks}/bin/iwd-known-networks" config.age.secrets.n100-wifi.path] ++ networkArgs);
  };

  # Set a DHCP reservation on the router, so the IP address does not change.
  systemd.network.networks."10-wlan" = {
    matchConfig.Name = "wl*";
    networkConfig = {
      DHCP = "ipv4";
      IPv6AcceptRA = false;
      LinkLocalAddressing = "no";
    };
    # Ignore the DNS servers from the router. The host uses networking.nameservers.
    dhcpV4Config.UseDNS = false;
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

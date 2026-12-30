let
  keys = import ./keys.nix;
  inherit (keys.users) xluffy;
  n100 = keys.hosts.elbaf-sky-n100;
in {
  "deepseek.age".publicKeys = [xluffy];

  # elbaf-sky-n100 (NixOS). See docs/017-guide-n100-nixos.md.
  # Content: psk_home=<home Wi-Fi password>
  # Add psk_setup=<setup Wi-Fi password> on a second line when N100_WIFI_SSID_SETUP is set.
  "n100-wifi.age".publicKeys = [xluffy n100];
  # Content: the hash from `mkpasswd -m yescrypt`, or `!` for no password login.
  "n100-admin-password.age".publicKeys = [xluffy n100];
}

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
  "n100-root-password.age".publicKeys = [xluffy n100];
  # Content: the bcrypt hash of the AdGuard Home web UI password for the user admin.
  # Make it with: nix shell nixpkgs#apacheHttpd -c htpasswd -nbBC 10 "" '<password>' | tr -d ':\n'
  "n100-adguard-password.age".publicKeys = [xluffy n100];
  # Content: my own AdGuard Home rules, one rule on each line ("!" starts a comment). Edit with `just n100-rules`.
  # It is a secret, because some rules show the sites that I visit.
  "n100-adguard-user-rules.age".publicKeys = [xluffy n100];
}

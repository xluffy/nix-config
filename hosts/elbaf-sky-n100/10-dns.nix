# Step 10 (phase 2): the DNS ad blocker. The design is in docs/006-dns-adblock-research.md.
#
#   AdGuard Home  plain DNS on port 53 for the LAN. It blocks ads.
#   Upstream      DoH to Quad9. The ISP cannot read the domains.
#   Web UI        127.0.0.1:3000. Only `tailscale serve` on the tailnet reaches it.
#
# The firewall accepts DNS only from the LAN subnet. The internet cannot connect.
{
  config,
  lib,
  pkgs,
  ...
}: let
  addresses = import ./addresses.nix;
  inherit (addresses) lanIp lanSubnet;
  webUi = "127.0.0.1:3000";
  # The preStart step puts the hash from agenix here. The hash does not go in the Nix store.
  passwordPlaceholder = "@ADGUARD_PASSWORD_HASH@";
in {
  warnings = lib.optional (addresses.missing != []) "elbaf-sky-n100: set ${lib.concatStringsSep ", " addresses.missing} in .envrc.local and use an impure eval.";

  age.secrets = {
    n100-adguard-password.file = ../../secrets/n100-adguard-password.age;
    # My own rules. They are a secret, because some rules show the sites that I visit.
    n100-adguard-user-rules.file = ../../secrets/n100-adguard-user-rules.age;
  };

  # AdGuard Home and SSH listen on fixed addresses. They can start before DHCP gives the LAN IP.
  boot.kernel.sysctl."net.ipv4.ip_nonlocal_bind" = 1;

  # The N100 also uses AdGuard Home, so its own queries go out with DoH.
  # 9.9.9.9 is the fallback when AdGuard Home does not run. Then the host can still deploy a fix.
  networking.nameservers = lib.mkForce ["127.0.0.1" "9.9.9.9"];
  # openresolv writes only the local servers when one server is local. Keep the fallback in /etc/resolv.conf.
  networking.resolvconf.extraConfig = "resolv_conf_local_only=NO";

  services.adguardhome = {
    enable = true;
    # Nix owns AdGuardHome.yaml. Changes in the web UI do not stay after a restart.
    mutableSettings = false;
    settings = {
      http.address = webUi;
      users = [
        {
          name = "admin";
          password = passwordPlaceholder;
        }
      ];
      dns = {
        bind_hosts = ["127.0.0.1" lanIp];
        port = 53;
        allowed_clients = ["127.0.0.1" lanSubnet];
        upstream_dns = ["https://dns.quad9.net/dns-query"];
        # Only to find the IP address of dns.quad9.net. All other queries use DoH.
        bootstrap_dns = ["9.9.9.9" "149.112.112.112"];
        # No plain DNS fallback. If Quad9 does not answer, the query fails.
        fallback_dns = [];
        # Do not send PTR queries for LAN addresses to a server outside the N100.
        use_private_ptr_resolvers = false;
        enable_dnssec = true;
        # 50 queries each second for each client IP address, not for the full /24.
        ratelimit = 50;
        ratelimit_subnet_len_ipv4 = 32;
      };
      # No DoT, DoH, or DoQ listener. The LAN uses plain DNS.
      tls.enabled = false;
      filters = [
        {
          id = 1;
          enabled = true;
          name = "AdGuard DNS filter";
          url = "https://adguardteam.github.io/HostlistsRegistry/assets/filter_1.txt";
        }
        {
          id = 2;
          enabled = true;
          name = "ftpihole: smartphone ads and tracking";
          url = "https://raw.githubusercontent.com/ftpmorph/ftpihole/master/blocklists/smartphone-ads-tracking.txt";
        }
        {
          id = 3;
          enabled = true;
          name = "ftpihole: Huawei trackers";
          url = "https://raw.githubusercontent.com/ftpmorph/ftpihole/master/blocklists/huawei-trackers.txt";
        }
        {
          id = 4;
          enabled = true;
          name = "ftpihole: Xiaomi ads and tracking";
          url = "https://raw.githubusercontent.com/ftpmorph/ftpihole/master/blocklists/xiaomi-ads-tracking.txt";
        }
      ];
      # preStart replaces this list with the rules from the secret n100-adguard-user-rules.
      user_rules = [];
      filtering = {
        protection_enabled = true;
        filtering_enabled = true;
      };
      # The query log keeps each query for 14 days. Review it each week, then add rules with `just n100-rules`.
      querylog = {
        enabled = true;
        file_enabled = true;
        interval = "336h";
      };
      # The dashboard shows the totals of the last 7 days: the top domains, the blocked domains, and the clients.
      statistics = {
        enabled = true;
        interval = "168h";
      };
      dhcp.enabled = false;
    };
  };

  systemd.services.adguardhome = {
    # systemd copies the secret to $CREDENTIALS_DIRECTORY. The DynamicUser of AdGuard Home can read it there.
    # A deploy with a changed secret restarts AdGuard Home, so it loads the new rules.
    restartTriggers = [
      config.age.secrets.n100-adguard-password.file
      config.age.secrets.n100-adguard-user-rules.file
    ];
    serviceConfig.LoadCredential = [
      "password-hash:${config.age.secrets.n100-adguard-password.path}"
      "user-rules:${config.age.secrets.n100-adguard-user-rules.path}"
    ];
    # Each line of the rules secret that is not empty and is not a comment ("!") becomes one rule.
    preStart = lib.mkAfter ''
      ${lib.getExe pkgs.replace-secret} '${passwordPlaceholder}' "$CREDENTIALS_DIRECTORY/password-hash" "$STATE_DIRECTORY/AdGuardHome.yaml"
      # No `yq -i`: it calls chown to keep the file owner, and the sandbox kills a chown call (SIGSYS).
      RULES_FILE="$CREDENTIALS_DIRECTORY/user-rules" ${lib.getExe pkgs.yq-go} \
        '.user_rules = (load_str(strenv(RULES_FILE)) | split("\n") | map(trim) | map(select(length > 0 and (test("^!") | not))))' \
        "$STATE_DIRECTORY/AdGuardHome.yaml" > "$STATE_DIRECTORY/AdGuardHome.yaml.new"
      mv "$STATE_DIRECTORY/AdGuardHome.yaml.new" "$STATE_DIRECTORY/AdGuardHome.yaml"
    '';
  };

  # The web UI on the tailnet: https://<tailscale host name>.<tailnet>.ts.net.
  # Turn on "HTTPS Certificates" in the Tailscale admin console first. Never use `tailscale funnel`.
  systemd.services.tailscale-serve-adguard = {
    description = "Serve the AdGuard Home web UI on the tailnet";
    after = ["tailscaled.service" "adguardhome.service"];
    wants = ["tailscaled.service"];
    wantedBy = ["multi-user.target"];
    path = [config.services.tailscale.package pkgs.jq];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      state=""
      for _ in $(seq 30); do
        state="$(tailscale status --json | jq -r .BackendState)" || true
        [ "$state" = "Running" ] && break
        sleep 1
      done
      if [ "$state" != "Running" ]; then
        echo "Tailscale is not logged in (state: $state). Run 'sudo tailscale up', then restart this service."
        exit 0
      fi
      timeout 60 tailscale serve --bg --https=443 "http://${webUi}"
    '';
  };

  networking.firewall = {
    # Accept DNS only from the LAN subnet to the LAN IP. IPv6 gets no DNS rule, so it drops.
    extraCommands = ''
      iptables -A nixos-fw -p udp -s ${lanSubnet} -d ${lanIp} --dport 53 -j nixos-fw-accept
      iptables -A nixos-fw -p tcp -s ${lanSubnet} -d ${lanIp} --dport 53 -j nixos-fw-accept
    '';
    interfaces.tailscale0.allowedTCPPorts = [443];
  };
}

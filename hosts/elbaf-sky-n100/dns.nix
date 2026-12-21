# DNS ad blocker: AdGuard Home in front, Unbound behind it.
#
#   LAN client -> AdGuard Home (:53, DoH :443, DoT and DoQ :853) -> Unbound (127.0.0.1:5335) -> root servers
#
# Nix owns the AdGuard Home configuration (mutableSettings = false).
# Changes in the web UI stop at the next restart. Make all changes in this file.
{
  config,
  lib,
  ...
}: let
  cfg = config.custom.dns;
  domain = "dns.taoquangne.com";
  certDir = config.security.acme.certs.${domain}.directory;
  unboundPort = 5335;
in {
  options.custom.dns.tls.enable = lib.mkEnableOption ''
    DoH, DoT, and DoQ with a Let's Encrypt certificate for ${domain}.
    Needs secrets/cloudflare-dns.age, encrypted for the host key of this machine
  '';

  config = lib.mkMerge [
    {
      services.unbound = {
        enable = true;
        # AdGuard Home is the DNS server of this host, not Unbound.
        resolveLocalQueries = false;
        settings.server = {
          interface = ["127.0.0.1"];
          port = unboundPort;
          access-control = ["127.0.0.0/8 allow"];
          prefetch = true;
          qname-minimisation = true;
          harden-glue = true;
          harden-dnssec-stripped = true;
        };
      };

      services.adguardhome = {
        enable = true;
        mutableSettings = false;
        settings = {
          http.address = "0.0.0.0:80";
          dns = {
            bind_hosts = ["0.0.0.0"];
            port = 53;
            upstream_dns = ["127.0.0.1:${toString unboundPort}"];
            # Used only to resolve the hosts of the filter lists when Unbound is not ready.
            bootstrap_dns = ["9.9.9.9" "149.112.112.112"];
            fallback_dns = ["https://dns.quad9.net/dns-query"];
            cache_size = 4194304;
            enable_dnssec = true;
          };
          filtering = {
            protection_enabled = true;
            filtering_enabled = true;
          };
          filters = [
            {
              enabled = true;
              id = 1;
              name = "AdGuard DNS filter";
              url = "https://adguardteam.github.io/HostlistsRegistry/assets/filter_1.txt";
            }
            {
              enabled = true;
              id = 2;
              name = "HaGeZi Multi PRO";
              url = "https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/pro.txt";
            }
            {
              # Public DoH, DoT, VPN, and proxy servers. Stops clients that bypass this DNS server.
              enabled = true;
              id = 3;
              name = "HaGeZi Encrypted DNS/VPN/TOR/Proxy Bypass";
              url = "https://raw.githubusercontent.com/hagezi/dns-blocklists/main/adblock/doh-vpn-proxy-bypass.txt";
            }
          ];
          user_rules = [
            # Firefox turns off its own DoH when this domain does not resolve.
            "||use-application-dns.net^$dnsrewrite=NXDOMAIN;;"
            # Apple devices turn off iCloud Private Relay on this network.
            "||mask.icloud.com^$dnsrewrite=NXDOMAIN;;"
            "||mask-h2.icloud.com^$dnsrewrite=NXDOMAIN;;"
          ];
          querylog = {
            enabled = true;
            interval = "720h";
          };
          statistics = {
            enabled = true;
            interval = "720h";
          };
        };
      };

      networking.firewall = {
        allowedTCPPorts = [53 80];
        allowedUDPPorts = [53];
      };
    }

    (lib.mkIf cfg.tls.enable {
      # File content: CLOUDFLARE_DNS_API_TOKEN=<token with Zone:DNS:Edit on taoquangne.com>
      age.secrets.cloudflare-dns.file = ../../secrets/cloudflare-dns.age;

      security.acme = {
        acceptTerms = true;
        certs.${domain} = {
          dnsProvider = "cloudflare";
          environmentFile = config.age.secrets.cloudflare-dns.path;
          reloadServices = ["adguardhome.service"];
        };
      };

      services.adguardhome.settings.tls = {
        enabled = true;
        server_name = domain;
        force_https = false;
        port_https = 443;
        port_dns_over_tls = 853;
        port_dns_over_quic = 853;
        certificate_path = "${certDir}/fullchain.pem";
        private_key_path = "${certDir}/key.pem";
      };

      # acme-<domain>.service makes a self-signed certificate first, so AdGuard Home can start.
      # acme-order-renew-<domain>.service then gets the real certificate and reloads AdGuard Home.
      # AdGuard Home uses DynamicUser. The acme group can read the certificate.
      systemd.services.adguardhome = {
        wants = ["acme-${domain}.service"];
        after = ["acme-${domain}.service"];
        serviceConfig.SupplementaryGroups = ["acme"];
      };

      networking.firewall = {
        allowedTCPPorts = [443 853];
        allowedUDPPorts = [443 853];
      };
    })
  ];
}

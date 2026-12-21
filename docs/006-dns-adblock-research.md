---
title: "DNS Ad Blocker on a Linux Host"
date: 2026-12-21
tags:
  - dns
  - ad-blocker
  - adguard-home
  - routedns
  - doh
  - dot
  - linux
  - nixos
  - n100
  - research
status: research
---

# DNS Ad Blocker on a Linux Host

This document records the research to host a DNS server with an ad blocker on a separate Linux host on the home LAN.

## Goals

- Block ads and trackers for all devices on the home Wi-Fi, similar to NextDNS.
- Serve DNS over HTTPS (DoH) and DNS over TLS (DoT) to clients.
- Force all devices on the Wi-Fi to use this DNS server.
- Serve only the home LAN. The DNS server is not open to the internet.
- Show statistics in a web UI on the LAN.

## Constraints

- The solution does not have to be one all-in-one tool.
- The solution can combine many separate parts, if each part does its job well.
  For example: one part blocks ads, one part serves DoH and DoT, and one part resolves recursively.

## Host

- Machine: Shenzhen Jumper N100 Mini PC, Intel Alder Lake-N N100, 12 V 3 A power.
- Current host name in this repo: `elbaf-sky-n100` (Home Manager only).
- System: `x86_64-linux` (amd64).
- OS: NixOS. Install the NixOS system again on the box.
- The DNS software runs directly on the host as NixOS services. No Docker.
- The host has a static IP address on the home LAN.

### Why NixOS

- The OS and the DNS configuration are both code in this repo.
- nixpkgs has NixOS modules for each part:
  - `services.adguardhome`: AdGuard Home. With `mutableSettings = false`, Nix owns `AdGuardHome.yaml`.
  - `services.unbound`: the recursive resolver.
  - `security.acme`: Let's Encrypt certificates with the DNS-01 challenge (`lego`).
  - `networking.firewall`: open ports only on the LAN interface.
- agenix already exists in this repo. It can keep the Cloudflare API token.
- A rollback to the previous system generation is one command.
- Ubuntu with Home Manager cannot manage system services, `/etc`, or the firewall.

## Candidates

Data from nixpkgs `nixos-unstable` and GitHub on 2026-12-21.

| Option | Version | `x86_64-linux` in nixpkgs | Serves DoH, DoT, DoQ | Web UI | License |
|---|---|---|---|---|---|
| AdGuard Home | 1.0.2 | Yes (`adguardhome`) | DoH, DoT, DoQ, DNSCrypt | Yes | GPL-3.0 |
| Blocky | 0.38.0 | Yes (`blocky`) | DoH, DoT | No (Prometheus and Grafana) | Apache-2.0 |
| RouteDNS | 1.1.12 (nixpkgs: 1.0.8) | Yes (`routedns`) | DoH, DoT, DoQ, DTLS, ODoH | No (Prometheus metrics) | BSD-3-Clause |
| DNSCrypt doh-server | 0.11.2 (nixpkgs: 0.11.1) | Yes (`doh-proxy-rust`) | DoH and ODoH only | No | MIT |
| Unbound (resolver only) | 1.26.2 | Yes (`unbound`) | DoT | No | BSD-3-Clause |

### Notes on each candidate

- **AdGuard Home:**
  - One Go binary.
  - Has filter lists, settings for each client, a query log, safe search, and a block for each service.
  - Makes `.mobileconfig` profiles for Apple devices.
- **Blocky:**
  - Uses one YAML file, which fits a Nix workflow.
  - Has no web UI. Statistics need Prometheus and Grafana.
- **RouteDNS:**
  - One Go binary. One TOML file, which fits a Nix workflow.
  - Uses a pipeline: listeners, then routers and modifiers, then resolvers.
  - Serves and forwards plain DNS, DoT, DoH, DoQ, DTLS, and ODoH.
  - Has blocklists in domain, regex, hosts, and wildcard formats. It refreshes the lists from HTTP or file sources.
  - Has a cache, DNSSEC validation, routing by client IP, and rate limits.
  - Publishes Docker images for amd64, arm64, and armv7.
  - Has no web UI and no query log UI.
- **DNSCrypt doh-server (`doh-proxy`):**
  - One Rust binary. It is in production use since 2018.
  - Serves only DoH and ODoH. It does not serve DoT or DoQ.
  - Does not resolve and does not block. It sends queries to a DNS server behind it.
  - RouteDNS already serves DoH, so the two tools overlap.
- **Unbound:**
  - A recursive resolver. It does not need a public upstream resolver.
  - Validates DNSSEC.

## Setups with Many Parts

Each setup has three layers: an encrypted front end, a blocker, and a resolver.

| Setup | Front end (DoH, DoT, DoQ) | Blocker | Resolver | Web UI |
|---|---|---|---|---|
| A | AdGuard Home | AdGuard Home | Unbound or a public DoH resolver | Yes |
| B | RouteDNS | RouteDNS | Unbound or a public DoH resolver | No |
| C | RouteDNS | Blocky | Unbound | No (Grafana) |
| D | doh-server (DoH) and RouteDNS (DoT, DoQ) | Blocky or RouteDNS | Unbound | No |

Notes:

- Setup A is the only setup with a web UI, a query log for each client, and Apple `.mobileconfig` profiles.
- Setup B has the fewest parts. All configuration is in one TOML file.
- Setup D adds doh-server only for DoH. RouteDNS already serves DoH, so doh-server adds a part with no new function.

## Decision

Status: accepted.

- Host: the N100 Mini PC with NixOS.
- Install: NixOS services directly on the host. No Docker.
- Domain: `dns.taoquangne.com`. Cloudflare hosts the `taoquangne.com` zone.
- Setup A: AdGuard Home with Unbound.

Setup A matches the goals best:

1. It is the self-hosted tool that is most similar to NextDNS.
2. It serves DoH, DoT, and DoQ with no extra proxy.
3. It has a web UI with statistics for each client.
4. It makes Apple configuration profiles for DoH and DoT.

Upstream resolvers:

- Default: Quad9 or Cloudflare over DoH.
- Option: a local Unbound for full recursion.

## How to Force Clients to Use the DNS Server

The DNS host cannot do this alone. The router must enforce the rules.

### Network devices

- Router: the ISP router.
- Wi-Fi: a TP-Link access point (AP).
- The TP-Link AP in AP mode does not route traffic. It cannot redirect DNS or block ports.

### Limits of the ISP router

Most ISP routers do not support these rules:

- A NAT rule that redirects port 53.
- A firewall rule that blocks outbound port 853.

If the ISP router does not support them, use these steps:

1. Set the DNS server in the DHCP settings of the ISP router to the N100.
2. If the ISP router locks the DHCP DNS setting, disable DHCP on the ISP router. Use the DHCP server of AdGuard Home (`allowDHCP = true`).
3. Block public DoH domains and the canary domains in AdGuard Home.
4. Accept that a device with a manual DNS setting can bypass the filter.

### Full list of rules

| Path | Action on the router or on AdGuard Home |
|---|---|
| DHCP | Set the DNS host as the only DNS server. Do not add a public secondary DNS server. |
| Plain DNS (port 53) | Add a NAT rule that sends all outbound port 53 traffic to the DNS host. |
| DoT and DoQ (port 853) | Block outbound port 853 on TCP and UDP. |
| DoH (port 443) | Block public DoH domains in AdGuard Home. Block public resolver IP addresses on the router. |
| Firefox | Return NXDOMAIN for `use-application-dns.net`. Firefox then disables its own DoH. |
| iCloud Private Relay | Return NXDOMAIN for `mask.icloud.com` and `mask-h2.icloud.com`. |
| VPN | Only router firewall rules or VLAN rules can stop a VPN. |

Note: Android "Private DNS" in automatic mode falls back to the DHCP DNS server when port 853 is blocked. In strict mode, DNS fails.

## Risks

### IPv6 DNS from the ISP router

- Many ISP routers send their own IPv6 DNS server in router advertisements (RDNSS).
- Clients then use the ISP DNS over IPv6 and bypass AdGuard Home.
- Disable IPv6 on the LAN side of the ISP router, or set the IPv6 DNS server to the N100.

### Configuration file

- With `mutableSettings = false`, Nix writes `AdGuardHome.yaml` at each start.
- The service drops changes from the web UI at the next restart.
- Make all changes in this repo. Use the web UI only to read statistics and the query log.

### TLS certificate

- DoH and DoT use the domain `dns.taoquangne.com`.
- Cloudflare hosts the zone (`boyd.ns.cloudflare.com`, `irma.ns.cloudflare.com`).
- `security.acme` gets a Let's Encrypt certificate with the DNS-01 challenge and the `cloudflare` provider.
- Make a Cloudflare API token with the `Zone:DNS:Edit` permission for `taoquangne.com` only. Keep it in agenix.
- The DNS-01 challenge does not need an open port, so it works for a server on the LAN only.
- Add an `A` record from `dns.taoquangne.com` to the LAN IP address of the N100. Set the Cloudflare proxy to off (DNS only).
- AdGuard Home can also answer `dns.taoquangne.com` with a DNS rewrite to the LAN IP address.
- Android "Private DNS" and Apple profiles need a hostname with a valid certificate.

### Single point of failure

When the DNS host stops, DNS stops for all devices. To decrease this risk:

1. Set the BIOS to power on after a power failure.
2. NixOS starts the DNS services with systemd at boot.
3. Optional: run a second AdGuard Home on a second host. Use `adguardhome-sync` to copy the configuration.

### Network

- The N100 has no Ethernet port. It uses Wi-Fi. Turn off Wi-Fi power saving.
- The service is for the LAN only. Do not forward ports 53, 443, or 853 on the router.

## Open Questions

1. Which model is the ISP router? Can it change the DHCP DNS server, disable DHCP, or disable IPv6 on the LAN?
2. Does the N100 need a static IP address in NixOS, or is a DHCP reservation on the ISP router enough?

The install procedure is in [017-guide-n100-nixos.md](017-guide-n100-nixos.md). The repo adds `nixosConfigurations.elbaf-sky-n100`. Home Manager stays a separate configuration.

## References

- AdGuard Home: <https://github.com/AdguardTeam/AdGuardHome>
- AdGuard Home encryption: <https://github.com/AdguardTeam/AdGuardHome/wiki/Encryption>
- Blocky: <https://github.com/0xERR0R/blocky>
- RouteDNS: <https://github.com/folbricht/routedns>
- DNSCrypt doh-server: <https://github.com/DNSCrypt/doh-server>
- Unbound: <https://github.com/NLnetLabs/unbound>
- adguardhome-sync: <https://github.com/bakito/adguardhome-sync>
- Firefox canary domain: <https://support.mozilla.org/kb/canary-domain-use-application-dnsnet>
- iCloud Private Relay for networks: <https://developer.apple.com/support/prepare-your-network-for-icloud-private-relay>

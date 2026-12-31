---
title: "DNS Ad Blocker on the N100"
date: 2026-12-30
tags:
  - dns
  - ad-blocker
  - adguard-home
  - doh
  - quad9
  - tailscale
  - nixos
  - n100
---

# DNS Ad Blocker on the N100

This document describes the DNS server with an ad blocker on the N100 Mini PC. The N100 serves DNS to all devices on the home LAN.

- Machine: Shenzhen Jumper N100 Mini PC, Intel Alder Lake-N N100.
- Host name: `elbaf-sky-n100`.
- System: NixOS on `x86_64-linux`. The install procedure is in [017-guide-n100-nixos.md](017-guide-n100-nixos.md).
- Network: Wi-Fi with iwd. The router gives the N100 a fixed IP address with a DHCP reservation.

## 1. Goals

- **Block ads and trackers** for all devices on the home Wi-Fi, similar to NextDNS.
- Serve plain DNS to the LAN.
- **Encrypt all queries that leave the N100. The ISP cannot read the domains.**
- Give this DNS server to all devices with DHCP. A device can still set a different DNS server.
- Listen only on the LAN IP address, the Tailscale IP address, or `127.0.0.1`. No device on the internet can connect to the N100.
- Show the web UI only on the tailnet.

## 2. Solution

The solution has two parts. Both parts run as NixOS services on the N100. There is no Docker.

| Part         | NixOS module           | Function                                                                                                    |
| ------------ | ---------------------- | ----------------------------------------------------------------------------------------------------------- |
| AdGuard Home | `services.adguardhome` | The DNS server for the LAN. It blocks ads, sends the other queries to Quad9 with DoH, and shows the web UI. |
| Tailscale    | `services.tailscale`   | The only path to the web UI. `tailscale serve` sends the tailnet requests to the web UI.                    |

Other NixOS modules help these parts:

| Module                 | Function                                               |
| ---------------------- | ------------------------------------------------------ |
| `age.secrets` (agenix) | Keeps the password hash of the web UI and your rules.  |
| `networking.firewall`  | Accepts connections only from the LAN and the tailnet. |

The configuration is in `hosts/elbaf-sky-n100/10-dns.nix`.

### 2.1 Plain DNS on the LAN

Plain DNS is enough on the LAN:

- LAN traffic does not go through the ISP. The ISP sees only the traffic that leaves the router.
- WPA2 or WPA3 encrypts the Wi-Fi link between each client and the AP.
- Only a device on the LAN can read the plain DNS queries. You control these devices.
- DoT or DoH on the LAN needs a domain, a public certificate, and ACME. These parts add work and give little protection on a home LAN.

The risk that we accept: a hacked device on the LAN can read or change the DNS queries of other devices.

### 2.2 DoH to the Upstream

All queries that leave the N100 go to Quad9 with DoH (`https://dns.quad9.net/dns-query`).

**The advantage of DoH: it looks like normal HTTPS traffic. Thus the ISP cannot easily see it or block it.**

- The N100 is only a DoH client. It checks the certificate of Quad9. It needs no certificate of its own.
- AdGuard Home uses plain DNS only one time, to find the IP address of `dns.quad9.net` (`bootstrap_dns`).
- There is no plain DNS fallback. If Quad9 does not answer, the query fails.
- The N100 also uses AdGuard Home for its own queries (`127.0.0.1`). If AdGuard Home stops, the N100 uses `9.9.9.9` with plain DNS. Then you can still deploy a fix.

The ISP can still see the IP addresses that the clients connect to. It can also see the domain in the TLS SNI of most HTTPS connections. Only a VPN hides all of this.

### 2.3 Quad9 and Cloudflare

Quad9 now sees the queries, not the ISP. This table compares the logging policies of Quad9 and Cloudflare `1.1.1.1`:

|                        | Quad9 (`9.9.9.9`)                               | Cloudflare (`1.1.1.1`)        |
| ---------------------- | ----------------------------------------------- | ----------------------------- |
| Owner                  | A non-profit foundation                         | A company                     |
| Country                | Switzerland (Swiss law and GDPR)                | United States                 |
| Client IP address      | Never kept                                      | Not written to disk           |
| Query logs             | Only totals for each domain, with no IP address | Deleted after 25 hours        |
| Audit                  | No public audit                                 | A yearly audit by KPMG        |
| Blocks malware domains | Yes                                             | No (`1.1.1.2` blocks malware) |

Both policies come from the websites of Quad9 and Cloudflare. Read them again before you trust them.

### 2.4 Weekly Review of the Query Log

AdGuard Home keeps each query in the query log for 14 days. The dashboard shows the totals of the last 7 days.

1. Open the web UI on the tailnet.
2. Read the query log and the top domains.
3. Run `just n100-rules`, and add your block and allow rules.
4. Run `just n100-deploy elbaf-sky-n100.local`.

Your rules are in the secret `secrets/n100-adguard-user-rules.age`, because some rules show the sites that you visit. At each start, AdGuard Home loads each line into its user rules. A line that starts with `!` is a comment.

## 3. How Clients Get the DNS Server

The ISP router gives each client the address of the DNS server with DHCP. The TP-Link AP only bridges the Wi-Fi to the LAN.

<!--
```mermaid
sequenceDiagram
    participant C as Client
    participant AP as TP-Link AP
    participant R as ISP router
    participant N as N100

    C->>AP: Join the Wi-Fi
    C->>R: DHCP request (through the AP)
    R--&gt;>C: IP address, gateway, and DNS server = the LAN IP of the N100
    C->>N: DNS query (through the AP)
    N->>R: AdGuard Home sends the query to Quad9 with DoH
    R--&gt;>N: Answer from Quad9
    N--&gt;>C: Answer
```
-->

![The client gets the DNS server from the ISP router with DHCP](images/006-dns-dhcp-flow.png)

If the ISP router cannot change the DNS server in its DHCP settings, the DHCP server of AdGuard Home gives the DNS server.

## 4. Query Flow

<!--
```mermaid
flowchart LR
    client["Client<br/>phone, laptop, TV"]
    ap["TP-Link AP<br/>Wi-Fi bridge"]

    subgraph n100["N100"]
        subgraph agh["AdGuard Home"]
            listen["Listener<br/>plain DNS 53"]
            find["Find the client<br/>and its settings"]
            filter["Check the filters,<br/>the user rules, and<br/>the blocked services"]
            blocked["Answer 0.0.0.0"]
            cache["Check the cache"]
            cached["Cached answer"]
            log[("Query log<br/>and statistics")]
        end
    end

    router["ISP router<br/>gateway"]
    quad9["Quad9<br/>dns.quad9.net"]

    client --&gt;|Wi-Fi| ap
    ap --&gt;|query| listen
    listen --&gt; find
    find --&gt; filter
    filter --&gt;|blocked| blocked
    filter --&gt;|allowed| cache
    cache --&gt;|hit| cached
    cache --&gt;|miss| router
    router --&gt;|DoH 443| quad9
    find -.-&gt; log
```
-->

![The DNS query flow from the client through AdGuard Home to Quad9](images/006-dns-query-flow.png)

AdGuard Home sends each answer back to the client on the same protocol: `0.0.0.0`, the cached answer, or the answer from Quad9.

## 5. Security of the N100

The N100 never accepts a connection from the internet. Each component listens only on a private address:

- The LAN IP address of the N100.
- The Tailscale IP address of the N100.
- `127.0.0.1`.

No component listens on `0.0.0.0` or on the public IPv6 address.

The addresses are not in git. Set `N100_LAN_IP`, `N100_LAN_SUBNET`, and `N100_TAILSCALE_IP` in `.envrc.local`. `hosts/elbaf-sky-n100/addresses.nix` reads them. `just n100-deploy` stops if one is not set.

<!--
```mermaid
flowchart LR
    lan["LAN client<br/>LAN subnet"]
    admin["Admin device<br/>on the tailnet"]

    subgraph n100["N100"]
        dns["AdGuard Home DNS<br/>LAN IP:53"]
        serve["tailscale serve<br/>Tailscale IP:443"]
        ui["AdGuard Home web UI<br/>127.0.0.1:3000"]
    end

    lan --&gt;|DNS query| dns
    admin --&gt;|HTTPS| serve
    serve --&gt; ui
```
-->

![Only the LAN and the tailnet can reach the N100](images/006-dns-access.png)

The LAN clients use the DNS server on the LAN IP address. The admin device uses only the web UI on the Tailscale IP address. The NixOS firewall drops all other connections.

### 5.1 Listen Addresses

| Component               | Address              | Port           | Clients                |
| ----------------------- | -------------------- | -------------- | ---------------------- |
| AdGuard Home: plain DNS | LAN IP               | 53/udp, 53/tcp | LAN                    |
| AdGuard Home: plain DNS | `127.0.0.1`          | 53/udp, 53/tcp | The N100               |
| AdGuard Home: web UI    | `127.0.0.1`          | 3000/tcp       | `tailscale serve` only |
| `tailscale serve`       | Tailscale IP         | 443/tcp        | tailnet                |
| SSH                     | LAN IP, Tailscale IP | 22/tcp         | LAN, tailnet           |
| mDNS (Avahi)            | `wlan0`              | 5353/udp       | LAN                    |

Set the `net.ipv4.ip_nonlocal_bind` sysctl to `1`. Then AdGuard Home can listen on the LAN IP address before DHCP gives the address to the N100.

### 5.2 Firewall

The firewall blocks all traffic first. Then it allows only the necessary traffic.

- Drop all incoming connections on IPv4 and IPv6.
- Do not open the Tailscale port 41641 (`openFirewall = false`). Tailscale connects out through NAT, or through the Tailscale relays (DERP).
- Do not forward a port to the N100 on the ISP router.
- Accept port 53 only from the LAN subnet.
- Accept port 443 only from `tailscale0`.
- Accept SSH only from the LAN subnet and from `tailscale0`.

### 5.3 Web UI

- The web UI listens only on `127.0.0.1:3000`. The LAN cannot reach it.
- `tailscale serve` gives the web UI at `https://<tailscale host name>.<tailnet>.ts.net` with a Tailscale certificate. Do not use `tailscale funnel`, because it opens the service to the internet.
- A Tailscale ACL lets only your user connect to port 443 of the N100.
- The web UI also needs a user name and a password. agenix keeps the password hash.
- Nix owns the configuration (`mutableSettings = false`). A change in the web UI does not stay after a restart.

### 5.4 DNS Server

- AdGuard Home answers only the clients in the LAN subnet and `127.0.0.1`. Thus the N100 is not an open resolver.
- A rate limit stops one client from flooding the server.

### 5.5 Secrets

- agenix keeps the password hash of the web UI (`secrets/n100-adguard-password.age`) and your rules (`secrets/n100-adguard-user-rules.age`).
- systemd gives the secrets to AdGuard Home at start. The secrets are not in the Nix store.

### 5.6 Host

`07-hardening.nix` already hardens the kernel, SSH, sudo, and the mount options. See [017-guide-n100-nixos.md](017-guide-n100-nixos.md).

## 6. Open Questions

1. Which model is the ISP router?
2. Can the ISP router change the DHCP DNS server?

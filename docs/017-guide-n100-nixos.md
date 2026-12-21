---
title: "Install NixOS on the N100 DNS Host"
date: 2026-12-21
tags:
  - nixos
  - nixos-anywhere
  - disko
  - n100
  - adguard-home
  - dns
---

# Install NixOS on the N100 DNS Host

This guide installs NixOS on the N100 Mini PC from this repo. The host runs AdGuard Home and Unbound. See [006-dns-adblock-research.md](006-dns-adblock-research.md) for the design.

## Files

| File | Content |
|---|---|
| `hosts/elbaf-sky-n100/default.nix` | Boot, network, SSH, users, and Nix settings |
| `hosts/elbaf-sky-n100/disk.nix` | The disk layout for disko |
| `hosts/elbaf-sky-n100/hardware-configuration.nix` | A placeholder. The install replaces it. |
| `hosts/elbaf-sky-n100/dns.nix` | AdGuard Home, Unbound, and the optional TLS part |
| `flake.nix` | `nixosConfigurations.elbaf-sky-n100` |
| `justfile` | `n100-install` and `n100-deploy` |

## Requirements

- A USB stick with 2 GB or more.
- A monitor and a keyboard for the N100. You need them one time only.
- An Ethernet cable from the N100 to the router.
- The Mac and the N100 on the same LAN.

## Procedure

### 1. Make the USB stick

1. Download the NixOS minimal ISO for `x86_64-linux` from <https://nixos.org/download>.
2. Find the USB disk with `diskutil list`. In the next steps, `diskN` is that disk.
3. Write the ISO to the USB stick:

   ```sh
   diskutil unmountDisk /dev/diskN
   sudo dd if=nixos-minimal-*.iso of=/dev/rdiskN bs=4m status=progress
   ```

### 2. Boot the installer on the N100

1. Connect the Ethernet cable, the monitor, the keyboard, and the USB stick.
2. Push **Del** at power on. Turn off Secure Boot.
3. Boot from the USB stick.
4. Add your SSH key for the `nixos` user:

   ```sh
   mkdir -p ~/.ssh
   curl -L https://github.com/<github-user>.keys > ~/.ssh/authorized_keys
   ```

   If the N100 cannot reach GitHub, set a password with `passwd`.
5. Get the IP address with `ip -br a`.
6. Find the disk name with `lsblk`. Make sure that `hosts/elbaf-sky-n100/disk.nix` uses the same device.

### 3. Install NixOS from the Mac

1. Run the install. Replace `<ip>` with the IP address of the N100:

   ```sh
   just n100-install <ip>
   ```

2. Type `yes` when the recipe asks. nixos-anywhere then does these steps:
   - It erases and partitions the disk with disko.
   - It builds the system on the N100.
   - It writes `hosts/elbaf-sky-n100/hardware-configuration.nix` on the Mac.
   - It reboots the N100.
3. Remove the USB stick.
4. Commit `hosts/elbaf-sky-n100/hardware-configuration.nix`.

### 4. Check the DNS server

1. Open `http://<ip>` in a browser. The AdGuard Home web UI shows.
2. Send a query to the N100:

   ```sh
   dig @<ip> example.com
   dig @<ip> doubleclick.net
   ```

   The second query returns `0.0.0.0`.

### 5. Set the router

1. Give the N100 a DHCP reservation on the ISP router.
2. Set the N100 as the only DNS server in the DHCP settings of the ISP router.
3. If the router announces its own IPv6 DNS server, disable IPv6 on the LAN side.

### 6. Turn on DoH, DoT, and DoQ

1. In Cloudflare, add an `A` record from `dns.taoquangne.com` to the IP address of the N100. Set the proxy to off (DNS only).
2. Make a Cloudflare API token with the `Zone:DNS:Edit` permission for `taoquangne.com` only.
3. Get the host key of the N100:

   ```sh
   ssh-keyscan -t ed25519 <ip>
   ```

4. Add the key to `secrets/secrets.nix`:

   ```nix
   n100 = "ssh-ed25519 AAAA...";
   "cloudflare-dns.age".publicKeys = [xluffy n100];
   ```

5. Make the secret. Write one line: `CLOUDFLARE_DNS_API_TOKEN=<token>`.

   ```sh
   cd secrets && agenix -e cloudflare-dns.age
   ```

6. Set `custom.dns.tls.enable = true;` in `hosts/elbaf-sky-n100/default.nix`.
7. Deploy the change:

   ```sh
   just n100-deploy <ip>
   ```

8. Test DoH and DoT:

   ```sh
   curl -s -H 'accept: application/dns-json' 'https://dns.taoquangne.com/dns-query?name=example.com&type=A'
   kdig -d @dns.taoquangne.com +tls example.com
   ```

## Change the Configuration

1. Edit the files in `hosts/elbaf-sky-n100/`.
2. Run `just check`.
3. Run `just n100-deploy <ip>`.

To go back to the previous system, run `nixos-rebuild switch --rollback` on the N100.

## Home Manager on the N100

The NixOS install does not include Home Manager. To use the existing `xluffy-zzbot@elbaf-sky-n100` configuration, clone this repo on the N100. Then run:

```sh
nix run home-manager/release-26.05 -- switch --flake .#xluffy-zzbot@elbaf-sky-n100
```

## Known Limits

- The AdGuard Home web UI has no login. Only devices on the LAN can open it.
- Nix owns the AdGuard Home configuration. The service drops changes from the web UI at the next restart.
- The network uses DHCP. The N100 needs a DHCP reservation on the router.

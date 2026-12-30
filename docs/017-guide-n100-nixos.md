---
title: "Install NixOS on the N100"
date: 2026-12-30
tags:
  - nixos
  - two-phase-install
  - nixos-anywhere
  - disko
  - agenix
  - n100
  - hardening
---

# Install NixOS on the N100

This guide installs NixOS on the N100 Mini PC from this repo. The DNS services come later. See [006-dns-adblock-research.md](006-dns-adblock-research.md) for the design.

## Two Phases

The internet at home is slow. Thus the install has 2 phases:

| Phase | Flake output          | Command                                 | Network                | Content                                                                                                           |
| ----- | --------------------- | --------------------------------------- | ---------------------- | ----------------------------------------------------------------------------------------------------------------- |
| 1     | `elbaf-sky-n100-base` | `just n100-install <ip>`                | The home Wi-Fi (slow)  | `base.nix`: disk, boot, Wi-Fi, users, SSH, and mDNS. No manuals, no extra packages. Uses the input `nixpkgs-iso`. |
| 2     | `elbaf-sky-n100`      | `just n100-deploy elbaf-sky-n100.local` | The setup Wi-Fi (fast) | All files: phase 1, `06-system.nix`, and `07-hardening.nix`. Uses the input `nixpkgs`.                            |

Phase 1 uses the input `nixpkgs-iso`. This input has the same nixpkgs revision as the ISO on the USB stick. Thus the install takes almost all packages from the ISO. With the ISO `nixos-minimal-26.11.3810.c0e0185d28c3`, phase 1 downloads approximately 21 MiB. With a different nixpkgs revision, phase 1 can download more than 1 GiB.

`nixpkgs-iso` stays at the ISO revision. `nixpkgs` changes with `nix flake update`. Both inputs use NixOS 26.11.

`just n100-install` compares the revision of the ISO with the revision of `nixpkgs-iso`. If they are different, the install stops.

After phase 1, the N100 needs no screen, keyboard, mouse, or USB stick. At each boot, it joins the Wi-Fi and starts SSH. The Mac finds it with mDNS as `elbaf-sky-n100.local`.

## Files

The number in each file name is the order in which the system comes up. Read the files in that order.

| File in `hosts/elbaf-sky-n100/` | Content                                                                                                 |
| ------------------------------- | ------------------------------------------------------------------------------------------------------- |
| `default.nix`                   | Phase 2. It imports `base.nix`, `06-system.nix`, and `07-hardening.nix`.                                |
| `base.nix`                      | Phase 1. It imports `01` to `05`. It also sets SSH and mDNS.                                            |
| `01-disk.nix`                   | The disk layout for disko. Used only during the install.                                                |
| `02-hardware-configuration.nix` | Kernel modules and CPU. A placeholder. The install replaces it.                                         |
| `03-boot.nix`                   | The systemd-boot boot loader                                                                            |
| `04-network.nix`                | Wi-Fi with iwd (`impala` TUI), and DHCP with systemd-networkd. The home Wi-Fi and the setup Wi-Fi.      |
| `05-users.nix`                  | `root` and `xluffy-zzbot`, SSH keys, and the `sudo` password                                            |
| `06-system.nix`                 | Time zone, locale, Nix settings, and packages                                                           |
| `07-hardening.nix`              | Kernel, SSH, sudo, firewall, and system tweaks                                                          |

Other files:

| File                             | Content                                          |
| -------------------------------- | ------------------------------------------------ |
| `secrets/keys.nix`               | The public SSH keys of root and of the host      |
| `secrets/n100-wifi.age`          | The Wi-Fi passwords (`psk_home`, `psk_setup`)    |
| `secrets/n100-root-password.age` | The password hash of `xluffy-zzbot` for `sudo`   |

## Disk Layout

The install erases the whole disk. This includes `/home`.

| Partition | Size     | File system | Mount point | Content                                               |
| --------- | -------- | ----------- | ----------- | ----------------------------------------------------- |
| `sda1`    | 1G       | vfat        | `/boot`     | EFI system partition: systemd-boot, kernels, initrds  |
| `sda2`    | 64G      | ext4        | `/`         | The system and `/nix`                                 |
| `sda3`    | The rest | ext4        | `/home`     | User data                                             |

`/boot` must be vfat, because the firmware reads it. The boot menu keeps 5 generations, so that `/boot` does not get full.

The layout has no XBOOTLDR partition. The N100 firmware does not let systemd-boot read a second vfat partition. Then systemd-boot finds no boot entries. It shows only "Reboot Into Firmware Interface", and the N100 goes back to the BIOS in a loop.

## Keys and Secrets

| Key                                    | Private key location                                                                      | Use                                                                                                     |
| -------------------------------------- | ----------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------- |
| Root key (`keys.users.xluffy`)         | 1Password, `~/.ssh/ssh-ed25519:quang@2meo.com.pub` on the MacBook                         | SSH login for `root` and `xluffy-zzbot`. agenix cannot use it, because 1Password keeps the private key. |
| Host key (`keys.hosts.elbaf-sky-n100`) | `~/.config/nix-config/elbaf-sky-n100/extra-files/etc/ssh/ssh_host_ed25519_key` on the Mac | The SSH host key of the N100. agenix uses it on the N100 to decrypt the secrets.                        |

To edit a secret on the Mac, use the host key as the identity:

```sh
cd secrets
agenix -e <file>.age -i ~/.config/nix-config/elbaf-sky-n100/extra-files/etc/ssh/ssh_host_ed25519_key
```

The install copies the host key to the N100. Then agenix can decrypt the Wi-Fi password at the first boot. Keep a backup of the host key. If you lose it, make a new key with `just n100-host-key`, update `secrets/keys.nix`, and run `agenix --rekey`.

## Procedure

### 1. Prepare the repo

1. Set the SSIDs in `.envrc.local`. Git ignores this file. Then run `direnv allow`.

   ```sh
   export N100_WIFI_SSID="<home ssid>"
   # The Wi-Fi at the place with fast internet, for phase 2:
   export N100_WIFI_SSID_SETUP="<setup ssid>"
   ```

   `just n100-install` and `just n100-deploy` use an impure eval to read the SSIDs. A pure eval, for example `just check`, uses `CHANGE_ME` and shows a warning. The N100 tries the home Wi-Fi first (priority 10), then the setup Wi-Fi (priority 5).

2. Put the Wi-Fi passwords in the secret. Write one line for each network:

   ```text
   psk_home=<home password>
   psk_setup=<setup password>
   ```

   If you set `N100_WIFI_SSID_SETUP`, the `psk_setup` line must be in the secret. Use this command to edit the secret:

   ```sh
   cd secrets && agenix -e n100-wifi.age -i ~/.config/nix-config/elbaf-sky-n100/extra-files/etc/ssh/ssh_host_ed25519_key
   ```

3. Make a password hash for `sudo`:

   ```sh
   nix run nixpkgs#mkpasswd -- -m yescrypt
   ```

4. Put the hash in the secret. Write the hash on one line.

   ```sh
   cd secrets && agenix -e n100-root-password.age -i ~/.config/nix-config/elbaf-sky-n100/extra-files/etc/ssh/ssh_host_ed25519_key
   ```

5. Run `just check`.

### 2. Make the USB stick

1. Download the NixOS minimal ISO for `x86_64-linux` from <https://nixos.org/download>.
   - If you use a new ISO, get the revision from the file name. Example: `nixos-minimal-26.11.3810.c0e0185d28c3-x86_64-linux.iso` has the revision `c0e0185d28c3`.
   - Write the full revision in the input `nixpkgs-iso` in `flake.nix`. Then run `nix flake lock`.
2. Connect the USB stick to the Mac.
3. Find the USB disk. In the next steps, `diskN` is that disk:

   ```sh
   diskutil list external physical
   ```

4. Write the ISO to the USB stick. Make sure that `diskN` is correct, because `dd` erases that disk:

   ```sh
   diskutil unmountDisk /dev/diskN
   sudo dd if=nixos-minimal-*.iso of=/dev/rdiskN bs=4M status=progress
   ```

### 3. Boot the installer on the N100

1. Connect the monitor, the keyboard, and the USB stick.
2. Push **Del** at power on. Turn off Secure Boot.
3. Boot from the USB stick.
4. Join the Wi-Fi. The installer uses NetworkManager, so `wpa_cli` does not work. Use `nmtui`:

   1. Run `sudo nmtui`.
   2. Select **Activate a connection**.
   3. Select your SSID, then type the password.
   4. Select **Quit**.
   5. Make sure that the N100 has a connection to the internet:

      ```sh
      ip addr show wlp1s0
      ping -c 3 nixos.org
      ```

   If you prefer one command, run `sudo nmcli device wifi connect '<ssid>' password '<password>'`. If the Wi-Fi does not work, connect an Ethernet cable to `enp2s0`.

5. Add your SSH key for the `nixos` user:

   ```sh
   mkdir -p ~/.ssh
   curl -L https://github.com/<github-user>.keys > ~/.ssh/authorized_keys
   ```

   If the N100 cannot reach GitHub, set a password with `passwd`.

6. Get the IP address with `ip -br a`.
7. Find the disk with `lsblk`. Make sure that `hosts/elbaf-sky-n100/01-disk.nix` uses the same device. The default is `/dev/sda`.

### 4. Phase 1: Install the minimum system from the Mac

Do this step on the home Wi-Fi. Only phase 1 downloads packages, so the download is small.

Phase 1 takes approximately 8 minutes. The measured time on 2026-12-30 was 7m 52s, from the disk erase to the reboot. The recipe prints the start time, the end time, and the total time.

1. Run the install. Replace `<ip>` with the IP address of the N100:

   ```sh
   just n100-install <ip>
   ```

2. Type `yes` when the recipe asks. nixos-anywhere then does these steps:
   - It erases and partitions the disk with disko.
   - It copies the host key to `/etc/ssh/`.
   - It builds the phase 1 system (`elbaf-sky-n100-base`) on the N100.
   - It writes `hosts/elbaf-sky-n100/02-hardware-configuration.nix` on the Mac.
   - It reboots the N100.
3. Remove the USB stick.
4. Commit `hosts/elbaf-sky-n100/02-hardware-configuration.nix`.
5. Make sure that the N100 comes back after the reboot:

   ```sh
   ssh xluffy-zzbot@elbaf-sky-n100.local
   ```

6. Disconnect the monitor, the keyboard, and the mouse.

### 5. Phase 2: Apply the full system on a fast network

1. Turn off the N100 with `ssh root@elbaf-sky-n100.local poweroff`.
2. Move the N100 to the place with fast internet. Connect only the power.
3. Connect the Mac to the same Wi-Fi as the N100 (`N100_WIFI_SSID_SETUP`).
4. Wait 1 minute. Then make sure that the Mac finds the N100:

   ```sh
   ping -c 3 elbaf-sky-n100.local
   ```

   If mDNS does not work on that network, get the IP address from the DHCP list of the router.

5. Apply the full system:

   ```sh
   just n100-deploy elbaf-sky-n100.local
   ```

6. Move the N100 back home. It joins the home Wi-Fi automatically.

### 6. Check the system

1. Log in: `ssh xluffy-zzbot@elbaf-sky-n100.local`.
2. Make sure that `sudo -v` asks for the password from step 1.
3. Give the N100 a DHCP reservation on the ISP router.

## Change the Configuration

1. Edit the files in `hosts/elbaf-sky-n100/`.
2. Run `just check`.
3. Run `just n100-deploy <ip>`. You can also use `elbaf-sky-n100.local` as `<ip>`.

To go back to the previous system, select an older generation in the boot menu, or run `sudo nixos-rebuild switch --rollback` on the N100.

## Hardening

| Area           | Settings                                                                                                                    |
| -------------- | --------------------------------------------------------------------------------------------------------------------------- |
| Boot           | The boot menu editor is off. Nobody can add `init=/bin/sh` at boot.                                                         |
| Kernel         | `kptr_restrict`, `dmesg_restrict`, no unprivileged BPF, `ptrace_scope=1`, no SysRq, no kexec (`protectKernelImage`).        |
| Kernel modules | Blocks rare network protocols, rare file systems, FireWire, Thunderbolt, and Bluetooth.                                     |
| Network        | No redirects, no source routes, `rp_filter`, and SYN cookies. The firewall opens only TCP port 22 and UDP port 5353 (mDNS). |
| SSH            | Keys only. `root` cannot log in with a password. Only `root` and `xluffy-zzbot` can log in. No forwarding.                  |
| Users          | Nix owns all users (`mutableUsers = false`). `root` has no password. `sudo` needs the password and works only for `wheel`.  |
| Mounts         | `/boot`: `nosuid`, `nodev`, `noexec`. `/home`: `nosuid`, `nodev`.                                                          |
| Nix            | Only `wheel` can use the Nix daemon. Only `root` is a trusted user.                                                         |
| Other          | No core dumps, no default packages, and `/tmp` is cleaned at boot.                                                          |

## Tweaks

- `thermald` controls the Intel CPU temperature.
- `fstrim` runs each week for the SSD.
- zram swap uses 25% of the RAM.
- journald keeps 500M of logs for 1 month.
- Suspend and hibernation are off.
- Wi-Fi power saving is off, so that each answer does not get extra delay.
- Nix removes generations older than 14 days each week and deduplicates the store.

## Home Manager on the N100

The NixOS install does not include Home Manager. To use the existing `xluffy-zzbot@elbaf-sky-n100` configuration, clone this repo on the N100. Then run:

```sh
nix run home-manager/release-26.11 -- switch --flake .#xluffy-zzbot@elbaf-sky-n100
```

## Known Limits

- `just n100-deploy` logs in as `root` with the SSH key.
- Physical access to the box is out of scope. The disk is not encrypted.
- The network uses DHCP. The N100 needs a DHCP reservation on the router.
- Phase 1 has no hardening from `07-hardening.nix`. Do phase 2 soon after phase 1.
- Some networks block mDNS, for example guest Wi-Fi. Then use the IP address from the router.

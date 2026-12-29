---
title: "Install NixOS on the N100"
date: 2026-12-29
tags:
  - nixos
  - nixos-anywhere
  - disko
  - agenix
  - n100
  - hardening
---

# Install NixOS on the N100

This guide installs NixOS on the N100 Mini PC from this repo. Step 1 installs and hardens the OS only. The DNS services come later. See [006-dns-adblock-research.md](006-dns-adblock-research.md) for the design.

## Files

The number in each file name is the order in which the system comes up. Read the files in that order.

| File in `hosts/elbaf-sky-n100/` | Content                                                         |
| ------------------------------- | --------------------------------------------------------------- |
| `default.nix`                   | The entry point. It imports the files below in order.           |
| `01-disk.nix`                   | The disk layout for disko. Used only during the install.        |
| `02-hardware-configuration.nix` | Kernel modules and CPU. A placeholder. The install replaces it. |
| `03-boot.nix`                   | The systemd-boot boot loader                                    |
| `04-network.nix`                | Wi-Fi with wpa_supplicant, and DHCP with systemd-networkd       |
| `05-users.nix`                  | `root` and `xluffy-zzbot`, SSH keys, and the `sudo` password    |
| `06-system.nix`                 | Time zone, locale, Nix settings, and packages                   |
| `07-hardening.nix`              | Kernel, SSH, sudo, firewall, and system tweaks                  |

Other files:

| File                              | Content                                          |
| --------------------------------- | ------------------------------------------------ |
| `secrets/keys.nix`                | The public SSH keys of the admin and of the host |
| `secrets/n100-wifi.age`           | The Wi-Fi password                               |
| `secrets/n100-admin-password.age` | The password hash of `xluffy-zzbot` for `sudo`   |

## Disk Layout

The install erases the whole disk. This includes `/home`.

| Partition | Size     | File system | Mount point | Content                             |
| --------- | -------- | ----------- | ----------- | ----------------------------------- |
| `sda1`    | 1G       | vfat        | `/boot/efi` | EFI system partition (systemd-boot) |
| `sda2`    | 512M     | vfat        | `/boot`     | XBOOTLDR: kernels and initrds       |
| `sda3`    | 64G      | ext4        | `/`         | The system and `/nix`               |
| `sda4`    | The rest | ext4        | `/home`     | User data                           |

`/boot` must be vfat, because the firmware reads it. The boot menu keeps 5 generations, so that `/boot` does not get full.

## Keys and Secrets

| Key                                    | Private key location                                                                      | Use                                                                                                     |
| -------------------------------------- | ----------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------- |
| Admin key (`keys.users.xluffy`)        | 1Password, `~/.ssh/ssh-ed25519:quang@2meo.com.pub` on the MacBook                         | SSH login for `root` and `xluffy-zzbot`. agenix cannot use it, because 1Password keeps the private key. |
| Host key (`keys.hosts.elbaf-sky-n100`) | `~/.config/nix-config/elbaf-sky-n100/extra-files/etc/ssh/ssh_host_ed25519_key` on the Mac | The SSH host key of the N100. agenix uses it on the N100 to decrypt the secrets.                        |

To edit a secret on the Mac, use the host key as the identity:

```sh
cd secrets
agenix -e <file>.age -i ~/.config/nix-config/elbaf-sky-n100/extra-files/etc/ssh/ssh_host_ed25519_key
```

The install copies the host key to the N100. Then agenix can decrypt the Wi-Fi password at the first boot. Keep a backup of the host key. If you lose it, make a new key with `just n100-host-key`, update `secrets/keys.nix`, and run `agenix --rekey`.

## Procedure

### 1. Prepare the repo

1. Set the SSID in `.envrc.local`. Git ignores this file. Then run `direnv allow`.

   ```sh
   export N100_WIFI_SSID="<ssid>"
   ```

   `just n100-install` and `just n100-deploy` use an impure eval to read the SSID. A pure eval, for example `just check`, uses `CHANGE_ME` and shows a warning.

2. Put the Wi-Fi password in the secret. Write one line: `psk_home=<password>`.

   ```sh
   cd secrets && agenix -e n100-wifi.age -i ~/.config/nix-config/elbaf-sky-n100/extra-files/etc/ssh/ssh_host_ed25519_key
   ```

3. Make a password hash for `sudo`:

   ```sh
   nix run nixpkgs#mkpasswd -- -m yescrypt
   ```

4. Put the hash in the secret. Write the hash on one line.

   ```sh
   cd secrets && agenix -e n100-admin-password.age -i ~/.config/nix-config/elbaf-sky-n100/extra-files/etc/ssh/ssh_host_ed25519_key
   ```

5. Run `just check`.

### 2. Make the USB stick

1. Download the NixOS minimal ISO for `x86_64-linux` from <https://nixos.org/download>.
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

### 4. Install NixOS from the Mac

1. Run the install. Replace `<ip>` with the IP address of the N100:

   ```sh
   just n100-install <ip>
   ```

2. Type `yes` when the recipe asks. nixos-anywhere then does these steps:
   - It erases and partitions the disk with disko.
   - It copies the host key to `/etc/ssh/`.
   - It builds the system on the N100.
   - It writes `hosts/elbaf-sky-n100/02-hardware-configuration.nix` on the Mac.
   - It reboots the N100.
3. Remove the USB stick.
4. Commit `hosts/elbaf-sky-n100/02-hardware-configuration.nix`.

### 5. Check the system

1. Log in: `ssh xluffy-zzbot@<ip>`.
2. Make sure that `sudo -v` asks for the password from step 1.
3. Give the N100 a DHCP reservation on the ISP router.

## Change the Configuration

1. Edit the files in `hosts/elbaf-sky-n100/`.
2. Run `just check`.
3. Run `just n100-deploy <ip>`.

To go back to the previous system, select an older generation in the boot menu, or run `sudo nixos-rebuild switch --rollback` on the N100.

## Hardening

| Area           | Settings                                                                                                                   |
| -------------- | -------------------------------------------------------------------------------------------------------------------------- |
| Boot           | The boot menu editor is off. Nobody can add `init=/bin/sh` at boot.                                                        |
| Kernel         | `kptr_restrict`, `dmesg_restrict`, no unprivileged BPF, `ptrace_scope=1`, no SysRq, no kexec (`protectKernelImage`).       |
| Kernel modules | Blocks rare network protocols, rare file systems, FireWire, Thunderbolt, and Bluetooth.                                    |
| Network        | No redirects, no source routes, `rp_filter`, and SYN cookies. The firewall opens only port 22.                             |
| SSH            | Keys only. `root` cannot log in with a password. Only `root` and `xluffy-zzbot` can log in. No forwarding.                 |
| Users          | Nix owns all users (`mutableUsers = false`). `root` has no password. `sudo` needs the password and works only for `wheel`. |
| Mounts         | `/boot` and `/boot/efi`: `nosuid`, `nodev`, `noexec`. `/home`: `nosuid`, `nodev`.                                          |
| Nix            | Only `wheel` can use the Nix daemon. Only `root` is a trusted user.                                                        |
| Other          | No core dumps, no default packages, and `/tmp` is cleaned at boot.                                                         |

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
nix run home-manager/release-26.05 -- switch --flake .#xluffy-zzbot@elbaf-sky-n100
```

## Known Limits

- `just n100-deploy` logs in as `root` with the SSH key.
- Physical access to the box is out of scope. The disk is not encrypted.
- The network uses DHCP. The N100 needs a DHCP reservation on the router.

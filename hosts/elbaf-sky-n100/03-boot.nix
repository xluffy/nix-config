# Step 3: boot loader. systemd-boot.
# The ESP is /boot/efi. Kernels and initrds are in the XBOOTLDR partition /boot (see 01-disk.nix).
{
  boot.loader = {
    systemd-boot = {
      enable = true;
      xbootldrMountPoint = "/boot";
      # /boot is 512M. Each generation with a new kernel needs about 60M to 80M.
      configurationLimit = 5;
    };
    efi = {
      efiSysMountPoint = "/boot/efi";
      canTouchEfiVariables = true;
    };
  };
}

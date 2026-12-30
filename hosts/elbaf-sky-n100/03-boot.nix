# Step 3: boot loader. systemd-boot.
# The ESP is /boot. It holds systemd-boot, the kernels, and the initrds (see 01-disk.nix).
{
  boot.loader = {
    systemd-boot = {
      enable = true;
      # The ESP is 1G. Each generation with a new kernel needs about 60M to 80M.
      configurationLimit = 5;
    };
    efi = {
      efiSysMountPoint = "/boot";
      canTouchEfiVariables = true;
    };
  };
}

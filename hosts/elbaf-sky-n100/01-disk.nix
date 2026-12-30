# Step 1: disk layout for disko. nixos-anywhere ERASES the whole disk during the install, /home included.
# Check the device name in the installer with `lsblk` before the install.
#
#   sda1  1G     vfat  /boot  EFI system partition: systemd-boot, kernels, and initrds
#   sda2  64G    ext4  /
#   sda3  rest   ext4  /home
#
# No XBOOTLDR partition. The N100 firmware does not let systemd-boot read it,
# so systemd-boot finds no entries and shows only "Reboot Into Firmware Interface".
{
  disko.devices.disk.main = {
    type = "disk";
    device = "/dev/sda";
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          priority = 1;
          size = "1G";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = ["umask=0077" "nosuid" "nodev" "noexec"];
          };
        };
        root = {
          priority = 2;
          size = "64G";
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/";
            mountOptions = ["noatime"];
          };
        };
        home = {
          priority = 3;
          size = "100%";
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/home";
            mountOptions = ["noatime" "nosuid" "nodev"];
          };
        };
      };
    };
  };
}

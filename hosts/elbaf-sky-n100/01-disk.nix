# Step 1: disk layout for disko. nixos-anywhere ERASES the whole disk during the install, /home included.
# Check the device name in the installer with `lsblk` before the install.
#
#   sda1  1G     vfat  /boot/efi  EFI system partition (systemd-boot)
#   sda2  512M   vfat  /boot      XBOOTLDR: kernels and initrds (must be vfat, the firmware reads it)
#   sda3  64G    ext4  /
#   sda4  rest   ext4  /home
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
            mountpoint = "/boot/efi";
            mountOptions = ["umask=0077" "nosuid" "nodev" "noexec"];
          };
        };
        boot = {
          priority = 2;
          size = "512M";
          # XBOOTLDR partition type (bc13c2ff-59e6-4262-a352-b275fd779172).
          type = "EA00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = ["umask=0077" "nosuid" "nodev" "noexec"];
          };
        };
        root = {
          priority = 3;
          size = "64G";
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/";
            mountOptions = ["noatime"];
          };
        };
        home = {
          priority = 4;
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

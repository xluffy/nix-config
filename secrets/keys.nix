# Public SSH keys. secrets.nix uses them to encrypt secrets. NixOS hosts use them for SSH login.
{
  users = {
    # Private key: 1Password, ~/.ssh/ssh-ed25519:quang@2meo.com.pub on the MacBook.
    xluffy = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAII6gzw6c40c8zowzZ6nR8iRwsYy0qg2sNvro09nFtTzF";
  };
  hosts = {
    # Private key: ~/.config/nix-config/elbaf-sky-n100/extra-files/etc/ssh/ssh_host_ed25519_key
    # on the Mac (made by `just n100-host-key`). `just n100-install` copies it to the host.
    elbaf-sky-n100 = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEogKadxODs11uES/K8gS0YvZLrZ1IqohHsIxuP4S8Cy";
  };
}

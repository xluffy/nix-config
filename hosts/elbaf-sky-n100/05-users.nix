# Step 5: users. Nix owns all users and passwords. `passwd` changes do not stay.
# SSH keys are in secrets/keys.nix. The sudo password hash is in secrets/n100-admin-password.age.
{config, ...}: let
  keys = import ../../secrets/keys.nix;
in {
  age.secrets.n100-admin-password.file = ../../secrets/n100-admin-password.age;

  users = {
    mutableUsers = false;
    users = {
      # No password login for root. SSH key only.
      root = {
        hashedPassword = "!";
        openssh.authorizedKeys.keys = [keys.users.xluffy];
      };
      xluffy-zzbot = {
        isNormalUser = true;
        extraGroups = ["wheel"];
        hashedPasswordFile = config.age.secrets.n100-admin-password.path;
        openssh.authorizedKeys.keys = [keys.users.xluffy];
      };
    };
  };
}

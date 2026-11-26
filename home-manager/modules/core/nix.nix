{
  config,
  lib,
  pkgs,
  ...
}: {
  home.packages = with pkgs; [
    alejandra
    deadnix
    nix-tree
    nixfmt
    statix
  ];

  # Upstream Home Manager still runs `nix profile install`, which Nix >= 2.30
  # reports as a deprecated alias for `add`. Use `add` when the local Nix has it.
  # Drop this override once home-manager modules/home-environment.nix switches.
  home.activation.installPackages = lib.mkForce (lib.hm.dag.entryAfter ["writeBoundary"] ''
    if [[ -e ${config.home.profileDirectory}/manifest.json ]] ; then
      if nix profile add --help >/dev/null 2>&1; then
        INSTALL_CMD="nix profile add"
      else
        INSTALL_CMD="nix profile install"
      fi
      LIST_CMD="nix profile list"
      REMOVE_CMD_SYNTAX='nix profile remove {number | store path}'
      nixProfileRemove 'home-manager-path'
      run $INSTALL_CMD ${config.home.path} || INSTALL_FAILED=1
    else
      INSTALL_CMD="nix-env -i"
      LIST_CMD="nix-env -q"
      REMOVE_CMD_SYNTAX='nix-env -e {package name}'
      run nix-env -i ${config.home.path} || INSTALL_FAILED=1
    fi

    if [[ -v INSTALL_FAILED ]] ; then
      echo
      _iError $'Oops, Nix failed to install your new Home Manager profile!\n\nPerhaps there is a conflict with a package that was installed using\n"%s"? Try running\n\n    %s\n\nand if there is a conflicting package you can remove it with\n\n    %s\n\nThen try activating your Home Manager configuration again.' "$INSTALL_CMD" "$LIST_CMD" "$REMOVE_CMD_SYNTAX"
      exit 1
    fi
    unset INSTALL_CMD LIST_CMD REMOVE_CMD_SYNTAX INSTALL_FAILED
  '');
}

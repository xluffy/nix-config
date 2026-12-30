{
  description = "Home manager configuration";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";
    # Phase 1 of the N100 install. It must be the same revision as the ISO on the USB stick
    # (nixos-minimal-26.11.3810.c0e0185d28c3). Then the install takes most packages from the ISO, not the internet.
    nixpkgs-iso.url = "github:nixos/nixpkgs/c0e0185d28c3e3e945c9a937dc59cc1f7ea5c684";
    llm-agents.url = "github:numtide/llm-agents.nix";

    pi = {
      url = "github:earendil-works/pi/stable";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-index-database.url = "github:nix-community/nix-index-database";
    nix-index-database.inputs.nixpkgs.follows = "nixpkgs";

    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Declarative disk layout. nixos-anywhere uses it to install NixOS hosts.
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = {
    nixpkgs,
    nixpkgs-unstable,
    nixpkgs-iso,
    llm-agents,
    pi,
    home-manager,
    nix-index-database,
    agenix,
    disko,
    ...
  }: let
    # Shared config for nixpkgs imports
    nixpkgsConfig = {
      config.allowUnfree = true;
      config.permittedInsecurePackages = [];
    };

    overlays = import ./overlays;

    mkHomeConfig = {
      system,
      username,
      homeDirectory ? null,
      hasGUI ? true,
      extraModules ? [],
    }: let
      pkgsUnstable = import nixpkgs-unstable (nixpkgsConfig
        // {
          inherit system;
          overlays = [
            # Upstream bug: drv version 0.1.1, but pyproject.toml says 0.1.0.
            # Remove when nixpkgs fixes npm-lockfile-fix (drawio build dep).
            (_: prev: {
              npm-lockfile-fix = prev.npm-lockfile-fix.overridePythonAttrs {
                dontCheckPythonMetadata = true;
              };
            })
          ];
        });
      pkgs = import nixpkgs (nixpkgsConfig
        // {
          inherit system;
          overlays = [
            (overlays.additionsUnstable pkgsUnstable)
          ];
        });
      resolvedHomeDir =
        if homeDirectory != null
        then homeDirectory
        else
          (
            if pkgs.stdenv.hostPlatform.isDarwin
            then "/Users/${username}"
            else "/home/${username}"
          );
    in
      home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        modules =
          [
            ./home-manager/home.nix
            nix-index-database.homeModules.nix-index
            agenix.homeManagerModules.default
            {
              home = {
                inherit username;
                homeDirectory = resolvedHomeDir;
              };
            }
          ]
          ++ extraModules;
        extraSpecialArgs = {
          pkgs-unstable = pkgsUnstable;
          llm-agents = llm-agents.packages.${system};
          pi = pi.packages.${system}.default;
          agenix-cli = agenix.packages.${system}.default;
          inherit hasGUI;
        };
      };

    # Helper to apply overlays for standalone nixpkgs access
    forAllSystems = nixpkgs.lib.genAttrs [
      "aarch64-darwin"
      "x86_64-linux"
    ];
  in {
    homeConfigurations = {
      "quang.van.nguyen@Nguyens-MacBook-Pro.local" = mkHomeConfig {
        system = "aarch64-darwin";
        username = "quang.van.nguyen";
        hasGUI = true;
        extraModules = [
          {
            custom.shell.promptColor = {
              primary = "33";
              host = "34";
              user = "38;5;46";
            };
            custom.ssh.identityFile = "~/.ssh/ssh-ed25519:quang@2meo.com.pub";
            custom.tmux.prefix = "C-a";
          }
        ];
      };
      "quangne@Quangs-Mac-mini" = mkHomeConfig {
        system = "aarch64-darwin";
        username = "quangne";
        hasGUI = true;
        extraModules = [
          {
            custom.shell.promptColor = {
              primary = "33"; # Yellow
              host = "35"; # Magenta
              user = "38;5;51"; # Cyan username
            };
            # Terminal only: no 1Password agent. Keep the key pair in ~/.ssh.
            custom.ssh.use1Password = false;
            custom.ssh.identityFile = "~/.ssh/id_ed25519";
          }
        ];
      };
      "xluffy-zzbot@elbaf-sky-n100" = mkHomeConfig {
        system = "x86_64-linux";
        username = "xluffy-zzbot";
        hasGUI = false;
        extraModules = [
          {
            custom.shell.promptColor = {
              primary = "33"; # Yellow
              host = "31"; # Red
              user = "38;5;214"; # Orange username
            };
            custom.ssh.identityFile = "~/.ssh/id_ed25519";
          }
        ];
      };
    };

    # NixOS hosts. Phase 1: `just n100-install <ip>` installs the -base system.
    # Phase 2: `just n100-deploy <ip>` applies the full system.
    nixosConfigurations = let
      mkN100 = pkgsSrc: module:
        pkgsSrc.lib.nixosSystem {
          modules = [
            disko.nixosModules.disko
            agenix.nixosModules.default
            module
          ];
        };
    in {
      elbaf-sky-n100-base = mkN100 nixpkgs-iso ./hosts/elbaf-sky-n100/base.nix;
      elbaf-sky-n100 = mkN100 nixpkgs ./hosts/elbaf-sky-n100;
    };

    # Custom packages; accessible via 'nix build .#kage', 'nix shell .#kage', etc
    packages = forAllSystems (
      system:
        import ./pkgs {
          pkgs = import nixpkgs (nixpkgsConfig // {inherit system;});
          pkgsUnstable = import nixpkgs-unstable (nixpkgsConfig // {inherit system;});
        }
    );

    # Custom overlays; consumers can import these
    inherit overlays;

    devShells = forAllSystems (
      system: let
        pkgs = import nixpkgs (nixpkgsConfig // {inherit system;});
      in
        {
          default = import ./shell.nix {inherit pkgs;};
        }
        // nixpkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
          swift = import ./apps/oh-my-token/shell.nix {inherit pkgs;};
        }
    );
  };
}

{
  pkgs,
  config,
  ...
}: {
  programs = {
    git = {
      enable = true;
      lfs.enable = true;

      includes = [
        {
          condition = "gitdir:~/code/me/";
          contents = {
            user = {
              user = "xluffy";
              email = "quang@2meo.com";
            };
            url = {};
          };
          path = "~/.gitconfig-me";
        }
        {
          condition = "gitdir:~/code/work/";
          contents = {
            user = {
              user = "xluffy";
              email = "quang@2meo.com";
            };
            url = {};
          };
          path = "~/.gitconfig-work";
        }
      ];

      ignores = [
        ".DS_Store"
        ".env"
        "__pycache__"
        ".terraform"
        "terraform.tfvars"
        "*.key"
        "*.pem"
        "*.crt"
        ".vault_*"
      ];

      settings = {
        user = {
          email = "quang@2meo.com";
          name = "xluffy";
          signingkey =
            if pkgs.stdenv.hostPlatform.isDarwin
            then "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAII6gzw6c40c8zowzZ6nR8iRwsYy0qg2sNvro09nFtTzF"
            else "${config.custom.ssh.identityFile}.pub";
        };

        alias = {
          a = "add";
          p = "push";
          pul = "pull";
          ci = "commit -S";
          st = "status -uno";
          stt = "status";
          co = "checkout";
          br = "branch";
          lol = "log --graph --decorate --pretty=oneline --abbrev-commit";
          lola = "log --graph --decorate --pretty=oneline --abbrev-commit --all";
        };

        color = {
          branch = "auto";
          diff = "auto";
          status = "auto";
        };

        commit = {
          gpgSign = true;
        };

        branch = {
          sort = "-committerdate";
        };

        init = {
          defaultBranch = "main";
        };

        gpg =
          {
            format = "ssh";
          }
          // (
            if pkgs.stdenv.hostPlatform.isDarwin
            then {
              ssh = {
                program = "/Applications/1Password.app/Contents/MacOS/op-ssh-sign";
              };
            }
            else {}
          );

        push = {
          default = "current";
        };

        pull = {
          rebase = false;
        };

        tag = {
          gpgSign = true;
        };

        url = {
          "git@github.com:" = {
            insteadOf = "https://github.com";
          };
          "ssh://git@github.com" = {
            insteadOf = "https://github.com";
          };
        };

        lfs."customtransfer.xet" = {
          path = "git-xet";
          args = "transfer";
          concurrent = true;
        };
      };
    };

    diff-so-fancy = {
      enable = true;
      enableGitIntegration = true;
    };
  };
}

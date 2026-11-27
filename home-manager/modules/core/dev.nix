{
  pkgs,
  pkgs-unstable,
  ...
}: {
  home.packages = with pkgs; [
    caddy
    gcc
    gnumake
    golangci-lint
    govulncheck
    # taoquangne.com needs Hugo >= 0.169.0 extended (its "latest - 1" policy).
    # Drop the override when nixpkgs ships hugo >= 0.169.0.
    # doCheck is off: the upstream test suite is slow and needs network access.
    (hugo.overrideAttrs (finalAttrs: _old: {
      version = "0.169.0";
      src = fetchFromGitHub {
        owner = "gohugoio";
        repo = "hugo";
        tag = "v${finalAttrs.version}";
        hash = "sha256-7y96YlXPHWJ8MxdJ7L/YWzVNa7D0ahA33Bd8cbdPsVY=";
      };
      vendorHash = "sha256-Tjr9P65g4sd/+RklBubYInN7zJm8CJup2pqxABl7sL0=";
      doCheck = false;
    }))
    k6
    libjpeg
    libpng
    librsvg
    maple-mono.NF-unhinted
    maple-mono.truetype
    mkcert
    pkg-config
    pkgs-unstable.ansible-lint
    pkgs-unstable.bruno-cli
    pkgs-unstable.bun
    pkgs-unstable.cursor-cli
    pkgs-unstable.git-xet
    pkgs-unstable.go
    pkgs-unstable.node-gyp
    pkgs-unstable.nodejs_24
    prometheus.cli
    # pip 26.2.2 distrusts the compromised eMudhra CAs. Drop the override when
    # nixpkgs ships pip >= 26.2.2.
    (python313.withPackages (ps: [
      (ps.pip.overridePythonAttrs rec {
        version = "26.2.2";
        src = fetchFromGitHub {
          owner = "pypa";
          repo = "pip";
          tag = version;
          hash = "sha256-iH5O1kneYzoHpzbfgrJc/8gVr57CNX3/xpwel4ueNqE=";
        };
      })
    ]))
    regal
    rustc
    rustup
    scc
    uv
    yarn
    zlib
  ];
}

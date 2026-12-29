{
  pkgs,
  pkgs-unstable,
  ...
}: {
  home.packages = with pkgs; [
    caddy
    gcc
    gitleaks
    gnumake
    golangci-lint
    govulncheck
    # taoquangne.com needs Hugo >= 0.169.0 extended (its "latest - 1" policy).
    hugo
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
    pkgs-unstable.git-xet
    pkgs-unstable.go
    pkgs-unstable.node-gyp
    pkgs-unstable.nodejs_24
    prometheus.cli
    # pip >= 26.2.2 distrusts the compromised eMudhra CAs. nixos-26.11 ships 26.2.2.
    (python313.withPackages (ps: [ps.pip]))
    regal
    rustc
    rustup
    scc
    uv
    yarn
    zlib
  ];
}

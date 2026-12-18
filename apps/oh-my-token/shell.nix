# Package.swift needs Swift 5.10. The default uses the nixpkgs input of the
# root flake in flake.lock, not the <nixpkgs> channel, which can have Swift 5.8.
{
  pkgs ? let
    inherit (builtins.fromJSON (builtins.readFile ../../flake.lock)) nodes;
    lock = nodes.${nodes.root.inputs.nixpkgs}.locked;
  in
    import (fetchTarball {
      url = "https://github.com/${lock.owner}/${lock.repo}/archive/${lock.rev}.tar.gz";
      sha256 = lock.narHash;
    }) {},
}:
pkgs.mkShell {
  packages = [
    pkgs.swift
    pkgs.swiftpm
    pkgs.apple-sdk_14
  ];

  SDKROOT = "${pkgs.apple-sdk_14}/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk";
  # SwiftPM passes an explicit --target. The nix cc-wrapper warns about it on every compile.
  NIX_CC_WRAPPER_SUPPRESS_TARGET_WARNING = "1";
}

{pkgs ? import <nixpkgs> {}}:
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

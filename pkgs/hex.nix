{
  lib,
  stdenvNoCC,
  fetchurl,
  unzip,
}:
stdenvNoCC.mkDerivation rec {
  pname = "hex";
  version = "3.8.1";

  src = fetchurl {
    url = "https://github.com/anomalyco/hex/releases/download/v${version}/hex-${version}-macos-arm64.zip";
    hash = "sha256-3GBGh51pBTsXZqPk3WfqqFcmEEspTq5u+CvpVVdApkg=";
  };

  nativeBuildInputs = [unzip];

  sourceRoot = ".";

  # Keep the code signature intact.
  dontFixup = true;

  installPhase = ''
    mkdir -p $out/Applications
    cp -r Hex.app $out/Applications/
  '';

  meta = with lib; {
    description = "Local voice dictation for mac, windows and linux";
    homepage = "https://github.com/anomalyco/hex";
    license = licenses.mit;
    mainProgram = "hex";
    platforms = ["aarch64-darwin"];
    sourceProvenance = with sourceTypes; [binaryNativeCode];
  };
}

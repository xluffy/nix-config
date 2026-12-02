{
  lib,
  stdenvNoCC,
  fetchurl,
  unzip,
}:
stdenvNoCC.mkDerivation rec {
  pname = "tinycast";
  version = "0.17.0";

  src = fetchurl {
    url = "https://github.com/abue-ammar/tinycast/releases/download/v${version}/Tinycast-${version}.zip";
    hash = "sha256-rZ4lXn4dbM3YA7xk29b3ZUXltj79wjf1OG/X5vzdW/8=";
  };

  nativeBuildInputs = [unzip];

  sourceRoot = ".";
  # Preserve the notarized vendor signature.
  dontFixup = true;

  installPhase = ''
    mkdir -p $out/Applications
    cp -r Tinycast.app $out/Applications/
  '';

  meta = with lib; {
    description = "Native macOS launcher that runs Raycast extensions";
    homepage = "https://github.com/abue-ammar/tinycast";
    license = licenses.agpl3Only;
    mainProgram = "Tinycast";
    platforms = ["aarch64-darwin"];
    maintainers = with maintainers; [];
  };
}

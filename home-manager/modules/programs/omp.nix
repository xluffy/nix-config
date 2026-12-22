{
  config,
  lib,
  options,
  pkgs,
  ...
}: let
  agentDirs = [
    ".omp/agent"
    ".omp/profiles/personal/agent"
    ".omp/profiles/work/agent"
  ];
  # OMP prompt name -> pi template file name.
  # The bundled /review command shadows a template named review, so review.md becomes /code-review.
  prompts =
    lib.genAttrs [
      "arch-map"
      "audit-me"
      "git-ci"
      "grill-me"
      "manual-review"
      "show-me"
      "spec-quick"
      "spec-workflow"
    ]
    lib.id
    // {code-review = "review";};
  promptFiles = lib.listToAttrs (lib.concatMap (
      agentDir:
        lib.mapAttrsToList (name: file: {
          name = "${agentDir}/prompts/${name}.md";
          value.source = ../../config/pi/prompts + "/${file}.md";
        })
        prompts
    )
    agentDirs);
  # OMP appends APPEND_SYSTEM.md from the agent directory to its system prompt.
  appendSystemFiles = map (agentDir: "${agentDir}/APPEND_SYSTEM.md") agentDirs;
  minimalSettings = {
    input.bareSlashCommands = false;
    security.enabled = false;
    plan.enabled = false;
    goal.enabled = false;
    computer.enabled = false;
    ratchet.enabled = false;
    prewalk.enabled = false;
    extendedContext = false;
    collab.autoStart = "off";
    # Structural code search with the built-in ast-grep engine. OMP ships it disabled.
    astGrep.enabled = true;
    spelling = {
      typoDetection = true;
      autocomplete = "auto";
    };
    extensions = [
      "${config.home.homeDirectory}/.omp/minimal-commands.ts"
      "${config.home.homeDirectory}/.omp/profile-indicator.ts"
      "${config.home.homeDirectory}/.omp/repo-map.ts"
    ];
  };
in {
  programs.omp = {
    enable = true;
    # The Apple Foundation Models bridge needs Swift 6.4+ with a macOS 27 SDK.
    # nixpkgs ships Swift 6.3, so the native build fails with the bridge on.
    package = options.programs.omp.package.default.override {withAppleFm = false;};
    settings =
      minimalSettings
      // {
        startup.quiet = true;
        theme.dark = "titanium";
        defaultThinkingLevel = "xhigh";
      };
  };

  # The repo_map tool in repo-map.ts runs this command.
  home.packages = [pkgs.repo-map];

  home.file =
    promptFiles
    // lib.genAttrs appendSystemFiles (_: {
      source = ../../config/omp/APPEND_SYSTEM.md;
    })
    // {
      ".omp/minimal-commands.ts".source = ../../config/omp/minimal-commands.ts;
      ".omp/minimal.yml".source = (pkgs.formats.yaml {}).generate "omp-minimal.yml" minimalSettings;
      ".omp/profile-indicator.ts".source = ../../config/omp/profile-indicator.ts;
      ".omp/repo-map.ts".source = ../../config/omp/repo-map.ts;
      ".omp/profile-status.yml".source = ../../config/omp/profile-status.yml;
    };
}

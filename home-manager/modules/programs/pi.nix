{lib, ...}: let
  # Each profile has its own agent directory, so each keeps its own auth.json and sessions.
  # The pi function in shell/function.sh selects the directory with PI_CODING_AGENT_DIR.
  agentDirs = [
    ".pi/profiles/personal/agent"
    ".pi/profiles/work/agent"
  ];
  src = ../../config/pi;
  agentFiles =
    lib.genAttrs [
      "settings.json"
      "models.json"
      "APPEND_SYSTEM.md"
      "README.md"
      "skills/bash-scripting/SKILL.md"
      "skills/data-charts/SKILL.md"
      "skills/laravel-helper/SKILL.md"
      "skills/nix-config-helper/SKILL.md"
      "skills/nix-helper/SKILL.md"
      "extensions/accounts.ts"
      "extensions/company-provider.ts"
      "extensions/context.ts"
      "extensions/minimal-footer.ts"
      "prompts/audit-me.md"
      "prompts/review.md"
      "prompts/git-ci.md"
      "prompts/spec-workflow.md"
      "prompts/spec-quick.md"
      "prompts/grill-me.md"
      "prompts/handoff.md"
      "prompts/show-me.md"
    ] (file: {source = src + "/${file}";})
    // lib.genAttrs [
      "skills/laravel-best-practices"
      "extensions/pi-usage-widget"
      "extensions/word-autocomplete"
    ] (dir: {
      source = src + "/${dir}";
      recursive = true;
    });
in {
  home.file =
    lib.listToAttrs (lib.concatMap (agentDir:
      lib.mapAttrsToList (name: value: {
        name = "${agentDir}/${name}";
        inherit value;
      })
      agentFiles)
    agentDirs)
    // {
      # Shared by both profiles (models.json apiKey commands) and the opencode wrapper.
      ".pi/cached-op.sh" = {
        source = src + "/cached-op.sh";
        executable = true;
      };
    };
}

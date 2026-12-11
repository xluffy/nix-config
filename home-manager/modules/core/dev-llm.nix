{
  pkgs,
  pkgs-unstable,
  llm-agents,
  pi,
  ...
}: {
  home.packages = with pkgs; [
    pkgs-unstable.llama-cpp
    llm-agents.antigravity-cli
    llm-agents.claude-code
    pi
    pkgs.gitingest
  ];
}

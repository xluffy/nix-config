_: {
  programs.fzf = {
    enable = true;
    enableBashIntegration = true;
    changeDirWidget.options = ["--preview 'tree -C {} | head -200'"];
    # atuin owns Ctrl-R (programs/atuin.nix). An empty command removes the fzf Ctrl-R binding.
    historyWidget.command = "";
    defaultOptions = [
      "--height 90%"
      "--border"
    ];
  };
}

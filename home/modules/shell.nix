{ ... }: {
  programs.atuin.enable = true;
  programs.mise.enable = true;
  programs.zoxide.enable = true;

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  programs.fzf = {
    enable = true;
    historyWidget = {
      command = "";
    };
  };

  programs.starship = {
    enable = true;
    settings = import ./config/starship.nix;
  };

  programs.zsh = {
    enable = true;
    autosuggestion.enable = true;
    # zsh picks vi mode from EDITOR=nvim; unbound ^[[H/^[[F fall back to ESC and drop into vicmd
    initContent = ''
      for km in viins vicmd; do
        bindkey -M $km '^[[H' beginning-of-line
        bindkey -M $km '^[[F' end-of-line
      done
    '';
  };
}

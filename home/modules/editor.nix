{
  config,
  lib,
  pkgs,
  ...
}:
{
  # language servers, formatters and linters driven by neovim
  home.packages =
    with pkgs;
    [
      ansible-language-server
      bash-language-server
      curl
      docker-compose-language-service
      dockerfile-language-server
      gofumpt
      gopls
      gotools
      hadolint
      lua-language-server
      markdown-toc
      markdownlint-cli2
      marksman
      nil
      nixfmt
      prettier
      pyright
      ruff
      shellcheck
      shfmt
      statix
      stylua
      taplo
      tree-sitter
      vscode-langservers-extracted
      yaml-language-server
    ]
    # nvim-treesitter compiles parsers; macOS has clang from the Command Line Tools
    ++ lib.optional stdenv.hostPlatform.isLinux gcc;

  # LazyVim manages its own colorscheme; this would only add a second plugin copy lazy.nvim warns about.
  catppuccin.nvim.enable = false;

  programs.neovim = {
    enable = true;
    defaultEditor = true;
    sideloadInitLua = true;
    withRuby = false;
    withPython3 = false;
  };

  # Out-of-store so lazy.nvim can write lazy-lock.json and edits apply without a switch.
  xdg.configFile."nvim".source =
    config.lib.file.mkOutOfStoreSymlink "${config.repoPath}/home/modules/nvim";
}

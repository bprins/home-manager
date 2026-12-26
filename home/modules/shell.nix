{ lib, pkgs, ... }:
let
  # Workaround until nixos-unstable has mise 2026.12.19 or higher: its darwin build lacks TLS 1.3.
  miseVersion = "2026.12.19";

  miseRelease =
    pkgs.runCommand "mise-${miseVersion}"
      {
        pname = "mise";
        version = miseVersion;
        src = pkgs.fetchurl {
          url = "https://github.com/jdx/mise/releases/download/v${miseVersion}/mise-v${miseVersion}-macos-arm64.tar.xz";
          hash = "sha256-dpkP58kbFSsScjDeEVhiIMPsqbfzxfs+c6wutZM9x3w=";
        };
        nativeBuildInputs = [ pkgs.installShellFiles ];
        meta.mainProgram = "mise";
      }
      ''
        tar -xf $src
        install -Dm755 mise/bin/mise -t $out/bin
        installManPage mise/man/man1/mise.1

        export HOME=$TMPDIR
        for shell in bash fish zsh; do
          $out/bin/mise completion $shell > mise.$shell
        done
        installShellCompletion mise.{bash,fish,zsh}

        mkdir -p $out/lib/mise
        touch $out/lib/mise/.disable-self-update
      '';

  needsMiseRelease =
    pkgs.stdenv.hostPlatform.isDarwin && lib.versionOlder pkgs.mise.version miseVersion;
in
{
  warnings = lib.optional (pkgs.stdenv.hostPlatform.isDarwin && !needsMiseRelease) ''
    nixpkgs has mise ${pkgs.mise.version}: remove the release binary workaround in home/modules/shell.nix.
  '';

  programs.atuin.enable = true;
  programs.mise = {
    enable = true;
    package = if needsMiseRelease then miseRelease else pkgs.mise;
  };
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

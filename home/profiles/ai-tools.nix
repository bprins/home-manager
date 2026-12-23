{ lib, pkgs, ... }:
{
  imports = [ ./openshell.nix ];

  programs.claude-code = {
    enable = true;
    # Read-only once managed: settings changed from inside Claude Code (/config,
    # voice toggle) no longer persist and have to be made here instead.
    settings = {
      model = "claude-opus-5-6";
      cleanupPeriodDays = 365;
      attribution.commit = "";
      statusLine = {
        type = "command";
        command = lib.getExe (
          pkgs.writeShellApplication {
            name = "claude-statusline";
            runtimeInputs = with pkgs; [
              git
              jq
            ];
            text = builtins.readFile ./claude/statusline.sh;
          }
        );
      };
      tui = "fullscreen";
      voice = {
        enabled = true;
        mode = "hold";
      };
      preferredNotifChannel = "ghostty";
      agentPushNotifEnabled = true;
    };
    # Linked per file, so Claude Code's own skills/synced directory is left alone.
    skills = ./claude/skills;
  };

  home.packages = [ pkgs.python3Packages.huggingface-hub ];
}

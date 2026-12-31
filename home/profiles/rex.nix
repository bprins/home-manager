{ ... }: {
  programs.rex.enable = true;

  services.rex = {
    enable = true;
    tailscale = {
      enable = true;
      # Not the default "rex": keeps the node already enrolled on the tailnet.
      hostname = "agentlab-rex";
    };
  };
}

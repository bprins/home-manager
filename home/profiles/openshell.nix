{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Bump all of these together: the gateway, driver, sandbox binary and image
  # tag have to come from one release. nixpkgs only packages the old CLI.
  version = "0.1.14";
  coreSrc = pkgs.fetchFromGitHub {
    owner = "ai-openshell";
    repo = "openshell";
    tag = "v${version}";
    hash = "sha256-a6xQKPAs708/WuQyYRyzNvgW4IIW1cNt/yZWAsj0k4U=";
  };
  # Untagged upstream: use the commit whose flake.lock pins openshell to the
  # release above ("build(deps): bump OpenShell to vX").
  desktopSrc = pkgs.fetchFromGitHub {
    owner = "ai-openshell";
    repo = "desktop";
    rev = "a3843cb1cce87f50683cc5cda7e37bec01b6697a";
    hash = "sha256-NCwF7zsptbTGw5684IdB/MF+lL+JfYJZTNbFFWq21Cw=";
  };

  common = {
    inherit version;
    nativeBuildInputs = [
      pkgs.pkg-config
      pkgs.rustPlatform.bindgenHook
    ];
    buildInputs = [
      pkgs.aws-lc
      pkgs.sqlite
      pkgs.z3
    ];
    env = {
      OPENSHELL_IMAGE_TAG = version;
      OPENSHELL_GIT_VERSION = version;
    };
    doCheck = false;
  };

  openshell = pkgs.rustPlatform.buildRustPackage (
    common
    // {
      pname = "openshell";
      src = coreSrc;
      cargoHash = "sha256-RlAOoAdIEQ5esB5CazZFu1uKgtoZBgkSva3akJfroy4=";
      cargoBuildFlags = [
        "--package=openshell-cli"
        "--package=openshell-gateway"
        "--package=openshell-prover-cli"
      ];
      nativeInstallCheckInputs = [ pkgs.versionCheckHook ];
      doInstallCheck = true;
      meta.mainProgram = "openshell";
    }
  );

  podmanDriver = pkgs.rustPlatform.buildRustPackage (
    common
    // {
      pname = "openshell-driver-podman";
      src = desktopSrc;
      cargoHash = "sha256-wnPgu6u3M/ZZ1FKPdy7LbJ+Da09qswzCry1QDd4IET4=";
      cargoBuildFlags = [ "--package=openshell-driver-podman" ];
      # openshell-core compiles ../../proto, which vendoring leaves behind.
      postPatch = ''
        ln -s ${coreSrc}/proto "$cargoDepsCopy/proto"
      '';
    }
  );

  # Runs inside the Podman VM, so it is a Linux binary even on macOS.
  sandboxRuntime =
    pkgs.runCommand "openshell-sandbox-${version}"
      {
        src = pkgs.fetchurl {
          url = "https://github.com/ai-openshell/openshell/releases/download/v${version}/openshell-sandbox-aarch64-unknown-linux-musl.tar.gz";
          hash = "sha256-Abd3N1sawYlDijxchcOvUbONaisNsnkAVhlYfaQpveY=";
        };
      }
      ''
        mkdir -p $out/bin
        tar -xzf $src -C $out/bin openshell-sandbox
      '';

  # Merged over ~/.config/openshell/gateway.toml. Not linked into gateway.d:
  # the gateway refuses symlinks that leave that directory.
  gatewayConfigDir = pkgs.writeTextDir "10-home-manager.toml" ''
    [openshell]
    version = 2

    [openshell.gateway]
    driver_dir = "${podmanDriver}/bin"

    [openshell.drivers.podman]
    sandbox_runtime_path = "${sandboxRuntime}/bin/openshell-sandbox"
  '';

  gatewayLog = "${config.home.homeDirectory}/Library/Logs/openshell-gateway.log";

  # The gateway exits when Podman is down and launchd would restart it forever.
  gatewayLauncher = pkgs.writeShellScript "openshell-gateway-launcher" ''
    log=${lib.escapeShellArg gatewayLog}
    if [ "$(/usr/bin/stat -f %z "$log" 2>/dev/null || echo 0)" -gt 52428800 ]; then
      : > "$log"
    fi

    sock="$(/usr/bin/getconf DARWIN_USER_TEMP_DIR)podman/podman-machine-default-api.sock"
    until /usr/bin/curl --silent --fail --max-time 5 --output /dev/null \
      --unix-socket "$sock" http://localhost/_ping; do
      /bin/sleep 10
    done

    export OPENSHELL_GATEWAY_CONFIG_DIR=${gatewayConfigDir}
    exec ${openshell}/bin/openshell-gateway
  '';

  # Same path `openshell sandbox ssh-config` uses, with the host alias as name.
  knownHostsDir = "${config.xdg.configHome}/openshell/known_hosts/openshell";

  # ssh-config only varies by --name, so one wildcard block replaces running it
  # per sandbox and gives host aliases plain ssh can resolve.
  openshellProxy = pkgs.writeShellScript "openshell-ssh-proxy" ''
    name=''${1#openshell-}
    exec ${openshell}/bin/openshell ssh-proxy --gateway-name openshell \
      --name "''${name%.default}" --workspace default \
      --known-hosts ${lib.escapeShellArg knownHostsDir}/"$1"
  '';

  tlsDir = "${config.xdg.stateHome}/openshell/tls";
in
{
  home.packages = [ openshell ];

  programs.ssh.settings."openshell-*.default" = {
    User = "sandbox";
    # The proxy checks the host key against the gateway and writes it here.
    StrictHostKeyChecking = "yes";
    UserKnownHostsFile = "${knownHostsDir}/%n";
    GlobalKnownHostsFile = "/dev/null";
    HostKeyAlgorithms = "ssh-ed25519";
    VerifyHostKeyDNS = "no";
    UpdateHostKeys = "no";
    ControlMaster = "no";
    ControlPath = "none";
    LogLevel = "ERROR";
    ServerAliveInterval = 15;
    ServerAliveCountMax = 3;
    ProxyCommand = "${openshellProxy} %n";
  };

  # Idempotent: keeps existing PKI and only fills in what is missing.
  home.activation.openshellCerts = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${openshell}/bin/openshell-gateway generate-certs \
      --output-dir ${lib.escapeShellArg tlsDir} \
      --server-san host.openshell.internal
  '';

  launchd.agents.openshell-gateway = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    enable = true;
    config = {
      ProgramArguments = [ "${gatewayLauncher}" ];
      RunAtLoad = true;
      KeepAlive.SuccessfulExit = false;
      ThrottleInterval = 60;
      StandardOutPath = gatewayLog;
      StandardErrorPath = gatewayLog;
    };
  };

  # osh <sandbox> [command...]: SSH into an OpenShell sandbox
  programs.zsh.initContent = ''
    osh() { ssh -t "openshell-$1.default" "''${@:2}"; }
  '';
}

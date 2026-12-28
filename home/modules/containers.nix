{ lib, pkgs, ... }:
let
  # Workaround until nixos-unstable has https://github.com/NixOS/nixpkgs/pull/607718: podman needs gfxstream on darwin.
  gfxstreamOverlay =
    _: prev:
    lib.optionalAttrs prev.stdenv.hostPlatform.isDarwin {
      gfxstream =
        if prev.gfxstream.version == "0.1.2" && !lib.hasInfix "MacNative.m" prev.gfxstream.postPatch then
          prev.gfxstream.overrideAttrs (old: {
            postPatch = old.postPatch + ''
              substituteInPlace host/gl/glestranslator/EGL/MacNative.m \
                --replace-fail 'IOSurfaceRef* surface = (IOSurfaceRef*)iosurface;' 'IOSurfaceRef surface = (IOSurfaceRef)iosurface;'
            '';
          })
        else
          lib.warn "nixpkgs has a changed gfxstream: remove the overlay in home/modules/containers.nix." prev.gfxstream;
    };
in
{
  nixpkgs.overlays = [ gfxstreamOverlay ];

  home.packages = with pkgs; [
    kubectl
    kubernetes-helm
    kustomize
    podman
    podman-compose
    popeye
    skopeo
  ];

  programs.k9s.enable = true;
}

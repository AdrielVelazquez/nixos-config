{
  config,
  lib,
  pkgs,
  piLib,
  ...
}:
let
  generated = pkgs.runCommand "openspec-pi-files-${pkgs.openspec.version}" { } ''
    export HOME="$TMPDIR/home"
    export XDG_CONFIG_HOME="$TMPDIR/config"
    export OPENSPEC_TELEMETRY=0
    export CI=true
    mkdir -p "$HOME"
    # --scope project keeps skills under the target dir; the v2 default writes them to $HOME.
    ${lib.getExe pkgs.openspec} init "$TMPDIR/client" --tools pi --profile core --scope project --force --no-animation
    mkdir -p "$out"
    cp -R "$TMPDIR/client/.agents/skills" "$out/skills"
  '';
in
{
  options.local.pi.openspec.enable = piLib.mkFeatureEnable "OpenSpec skills for Pi";
  config = lib.mkIf (config.local.pi.enable && config.local.pi.openspec.enable) {
    home.packages = lib.optional (!config.local.openspec.enable) pkgs.openspec;
    local.pi.extraSettings = {
      skills = [ "${generated}/skills" ];
    };
  };
}

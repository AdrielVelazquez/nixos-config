{
  config,
  lib,
  inputs,
  piLib,
  ...
}:
{
  options.local.pi.workflow.enable =
    piLib.mkFeatureEnable "Pi Superpowers and durable project-learning skills";
  config = lib.mkIf (config.local.pi.enable && config.local.pi.workflow.enable) {
    local.pi.extraSettings = {
      packages = [ "${inputs.superpowers}" ];
      skills = [
        "${inputs.compound-engineering}/skills/ce-compound"
      ];
    };
    programs.pi-coding-agent.context = builtins.readFile ../../../dotfiles/pi/AGENTS.md;
  };
}

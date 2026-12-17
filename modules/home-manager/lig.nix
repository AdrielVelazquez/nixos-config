{
  lib,
  config,
  inputs,
  ...
}:

let
  cfg = config.local.lig;
in
{
  imports = [ inputs.lig.homeModules.default ];

  options.local.lig.enable = lib.mkEnableOption "lig";

  config = lib.mkIf cfg.enable {
    programs.lig = {
      enable = true;
      enableZshIntegration = true;
      settings.behavior.history = false; # leave Ctrl+R to fzf
    };
  };
}

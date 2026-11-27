# modules/home-manager/quickemu.nix
{
  lib,
  config,
  pkgs,
  ...
}:

let
  cfg = config.local.quickemu;
in
{
  options.local.quickemu = {
    enable = lib.mkEnableOption "Enables quickemu for user-space QEMU/KVM virtual machines";
  };

  # The quickemu wrapper puts qemu and swtpm on PATH, so no extra packages are needed.
  config = lib.mkIf cfg.enable {
    home.packages = [ pkgs.quickemu ];
  };
}

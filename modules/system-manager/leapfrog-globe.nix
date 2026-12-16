# modules/system-manager/leapfrog-globe.nix
# Gives the logged-in desktop user access to the LeapFrog Magic Adventures Globe
# (0f63:006f) so quickemu can pass it through to a VM without root.
{
  lib,
  config,
  ...
}:

let
  cfg = config.local.leapfrog-globe;
in
{
  options.local.leapfrog-globe = {
    enable = lib.mkEnableOption "udev access to the LeapFrog Magic Adventures Globe for VM USB passthrough";
  };

  config = lib.mkIf cfg.enable {
    environment.etc."udev/rules.d/71-leapfrog-globe.rules".text = ''
      # MANAGED BY SYSTEM-MANAGER
      SUBSYSTEM=="usb", ATTR{idVendor}=="0f63", ATTR{idProduct}=="006f", TAG+="uaccess"
    '';
  };
}

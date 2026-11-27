{
  pkgs,
  config,
  ...
}:

{

  imports = [
    ./../../modules/system-manager/default.nix
  ];
  config = {
    local.kanata = {
      enable = true;
      devices = [
        "/dev/input/by-path/platform-i8042-serio-0-event-kbd"
      ];
    };

    local.mediatek-wifi.enable = true;

    local.niri.enable = true;

    local.apple-studio-display-brightness.enable = true;
    local.apple-studio-display-hbr3.enable = true;
    local.bolt = {
      enable = true;
      disableThunderboltHostReset = true;
    };

    local.zsa-keyboard.enable = true;
    local.leapfrog-globe.enable = true;
    local.keychron-keyboard = {
      enable = true;
      inputGroupFallback = true;
    };

    local.docker.enable = true;
    local.nix-maintenance.enable = true;

    local.endpoint-agent-limits.enable = true;

    local.sops.enable = true;

    local.orbit = {
      enable = true;
      enableScripts = true;
      desktop.enable = true;
    };

    local.falcon-sensor.enable = true;

    local.snoocert = {
      enable = true;
      certPath = "/home/adriel/.config/certs/snoodev-ca.crt";
      distro = "arch";
    };

    system-graphics.enable32Bit = true;

    nixpkgs.hostPlatform = "x86_64-linux";
    nixpkgs.config.allowUnfree = true;

    nix.enable = true;
    nix.settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
    };

    environment.systemPackages = [
      pkgs.zsh
      pkgs.gparted
      pkgs.nixfmt
      pkgs.kitty.terminfo
    ];
    environment.etc."systemd/sleep.conf.d/10-suspend-then-hibernate.conf".text = ''
      [Sleep]
      AllowSuspend=yes
      AllowHibernation=yes
      AllowSuspendThenHibernate=yes
      HibernateDelaySec=45min
      HibernateOnACPower=yes
      HibernateMode=shutdown
    '';
    environment.etc."systemd/logind.conf.d/10-lid-switch.conf".text = ''
      [Login]
      HandleLidSwitch=suspend-then-hibernate
      HandleLidSwitchExternalPower=suspend-then-hibernate
      HandleLidSwitchDocked=ignore
    '';
    environment.etc."modprobe.d/99-amdgpu-resume.conf".text = ''
      # Disable PSR to reduce Framework AMD display/GPU resume failures.
      options amdgpu dcdebugmask=0x10
    '';
    environment.etc."udev/rules.d/70-usb-wakeup.rules".text = ''
      # MANAGED BY SYSTEM-MANAGER
      # Let the Corne, Magic Trackpad and the Apple hub they sit behind (Studio Display) wake the system from sleep
      SUBSYSTEM=="usb", ACTION=="add", ATTR{idVendor}=="1d50", ATTR{idProduct}=="615e", ATTR{power/wakeup}="enabled"
      SUBSYSTEM=="usb", ACTION=="add", ATTR{idVendor}=="05ac", ATTR{idProduct}=="0324", ATTR{power/wakeup}="enabled"
      SUBSYSTEM=="usb", ACTION=="add", ATTR{idVendor}=="05ac", ATTR{idProduct}=="8013", ATTR{power/wakeup}="enabled"
    '';
    services.userborn.enable = false;
  };
}

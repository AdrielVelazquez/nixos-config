#  hosts/razer14/system-overrides.nix
{
  config,
  pkgs,
  lib,
  ...
}:
{

  imports = [
    ./openrazer-sleep.nix
    ./openrazer-path-modules-install-cer.nix
  ];
  # local.cosmic.enable = true;
  local.niri.enable = true;
  local.apple-studio-display-brightness.enable = true;
  local.cuda.enable = true;

  # Pin CUDA arch to this GPU only. Default in nixpkgs-unstable is
  # [ "7.5" "8.0" "8.6" "8.9" "9.0" "10.0" "10.3" "12.0" "12.1" ], which makes
  # every CUDA translation unit (e.g. ggml/llama-cpp, stable-diffusion-cpp) get
  # compiled 9 times via nvcc/ptxas -- the main reason `just switch razer14`
  # takes forever lately. RTX 5070 Laptop (Blackwell GB206) is sm_120.
  # Verify with: `nvidia-smi --query-gpu=compute_cap --format=csv,noheader`.
  nixpkgs.config.cudaCapabilities = [ "12.0" ];
  local.mullvad.enable = true;
  local.mullvad.autoStart = false;
  local.steam.enable = true;
  local.docker.enable = true;
  local.docker.autoStart = false;
  local.docker.users = [ "adriel" ];
  local.kanata.enable = true;
  local.ollama.enable = false;
  local.ollama.autoStart = false;
  # Runtime layer switching: hold backtick + 1 (Colemak-DH) or 2 (Gallium)
  local.kanata.devices = [
    "/dev/input/by-id/usb-Razer_Razer_Blade-event-kbd"
    "/dev/input/by-id/usb-Razer_Razer_Blade-if01-event-kbd"
  ];
  local.kanata.extraGroups = [ "openrazer" ];
  local.mediatek-wifi.enable = true;
  local.mediatek-wifi.useIwd = true;
  local.zsa-keyboard.enable = true;
  local.zsa-keyboard.users = [ "adriel" ];

  # NOTE: Removed powerManagement.powertop.enable - conflicts with power-profiles-daemon
  # PPD is enabled in laptop.nix and integrates with COSMIC's power slider
  # powertop package is still available for diagnostics (in laptop.nix)

  # 64GB RAM: 50% zram cap prevents thrashing, writeback for cold pages
  zramSwap = {
    enable = true;
    algorithm = "zstd";
    memoryPercent = 50;
    writebackDevice = "/dev/disk/by-partlabel/writeback";
  };

  services.earlyoom.enable = false;
  systemd.oomd = {
    enable = true;
    enableUserSlices = true;
    enableSystemSlice = false;
    enableRootSlice = false;
  };
  boot.resumeDevice = "/dev/mapper/cryptswap";
  boot.consoleLogLevel = 3;

  # Scripted stage 1 was removed, so `preLVM` and `boot.initrd.verbose` no
  # longer exist. systemd stage 1 activates LUKS devices before mounting.
  boot.initrd.luks.devices."cryptswap".device = "/dev/disk/by-partlabel/swap";

  # Audio power management - 10 second timeout before codec sleeps
  # If you hear pops when audio resumes, change back to power_save=0
  boot.extraModprobeConfig = lib.mkAfter ''
    options snd_hda_intel power_save=10
  '';

  boot.kernel.sysctl = {
    # -----------------------------------------------------------------------
    # MEMORY & ZRAM TUNING
    # -----------------------------------------------------------------------
    "vm.swappiness" = 100;
    # 0 is required for ZRAM (disables read-ahead to save CPU).
    "vm.page-cluster" = 0;

    # -----------------------------------------------------------------------
    # WRITEBACK TUNING (Fixed for 64GB RAM)
    # -----------------------------------------------------------------------

    # Fixed-byte thresholds for 64 GiB RAM. Ratio writes reset these values.
    "vm.dirty_background_bytes" = 268435456; # 256MB -- start background flush early
    "vm.dirty_bytes" = 1073741824; # 1GB -- force app pause ceiling

    "vm.dirty_expire_centisecs" = 3000; # 30s
    # dirty_writeback_centisecs (1500, 15s) inherited from laptop.nix

    # -----------------------------------------------------------------------
    # FILESYSTEM & CACHE
    # -----------------------------------------------------------------------
    # Keep directory structure in RAM longer (makes 'ls' and 'find' snappy)
    "vm.vfs_cache_pressure" = 30;

    # Essential for gaming (Proton/Wine) and heavy apps (ES/Kafka)
    "vm.max_map_count" = 2147483642;

    "fs.file-max" = 2097152;

    # -----------------------------------------------------------------------
    # NETWORK (BBR + Optimization)
    # -----------------------------------------------------------------------
    "net.core.default_qdisc" = "fq";
    "net.ipv4.tcp_congestion_control" = "bbr";
    "net.core.rmem_max" = 2500000;
    "net.core.wmem_max" = 2500000;
    "net.ipv4.tcp_fastopen" = 3;
  };

  boot.kernelParams = [
    "quiet"
    "udev.log_level=3"
    "systemd.show_status=auto"
    "nowatchdog"
    # AMD GPU power efficiency
    "amdgpu.freesync_video=1" # VRR for video playback (match frame rate)
    # Explicitly disable PSR to prevent the wake-up standoff
    "amdgpu.dcdebugmask=0x10"
    # Consider Re-enabling
    # "amdgpu.abmlevel=2" # Adaptive Backlight Management (1-4, higher = more savings, 2 = balanced)
    # nvidia-drm.fbdev=1 is already added by hardware.nvidia.modesetting.enable
  ];

  services.udev.extraRules = ''
    # NVMe Optimization: Disable kernel scheduler (latency/CPU win)
    ACTION=="add|change", KERNEL=="nvme[0-9]n[0-9]", ATTR{queue/scheduler}="none"

    # USB wake-from-sleep for the external Corne, Magic Trackpad and the Apple hub they sit behind (Studio Display)
    ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="1d50", ATTR{idProduct}=="615e", ATTR{power/wakeup}="enabled"
    ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="05ac", ATTR{idProduct}=="0324", ATTR{power/wakeup}="enabled"
    ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="05ac", ATTR{idProduct}=="8013", ATTR{power/wakeup}="enabled"
  '';

  services.journald.settings.Journal = {
    SystemMaxUse = "500M";
    RuntimeMaxUse = "100M";
  };

  systemd.coredump.enable = false;
  services.dbus.implementation = "broker";
  systemd.sleep.settings.Sleep = {
    AllowSuspend = true;
    AllowHibernation = true;
    AllowSuspendThenHibernate = true;
    HibernateDelaySec = "45min";
    HibernateOnACPower = true;
    HibernateMode = "shutdown";
  };

  services.logind.settings.Login = {
    HandleLidSwitch = "suspend-then-hibernate";
    HandleLidSwitchExternalPower = "suspend-then-hibernate";
    HandleLidSwitchDocked = "ignore";
  };

  services.upower = {
    percentageLow = 20;
    percentageCritical = 10;
    percentageAction = 5;
    criticalPowerAction = "Hibernate";
  };

  environment.systemPackages = with pkgs; [
    zig
    alsa-tools
    i2c-tools
    cmake
    python3
    polychromatic
    (stable-diffusion-cpp.override { cudaSupport = true; })
  ];

  environment.etc."xdg/autostart/polychromatic-autostart.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=Polychromatic
    Hidden=true
  '';

  programs.localsend.enable = true;

  services.xserver.videoDrivers = [
    "amdgpu"
    "nvidia"
  ];
  hardware.enableAllFirmware = true;
  # hardware.cpu.amd.updateMicrocode defaults to enableRedistributableFirmware,
  # which enableAllFirmware implies, so it's already true.
  hardware.amdgpu.initrd.enable = true;

  boot.kernelPackages = pkgs.linuxPackages_latest;

  hardware.nvidia = {
    modesetting.enable = true;
    powerManagement.enable = false;
    powerManagement.finegrained = true;
    nvidiaPersistenced = false; # Allow D3cold for battery
    open = true;
    nvidiaSettings = false;
    package = config.boot.kernelPackages.nvidiaPackages.latest;
  };

  hardware.nvidia.prime = {
    offload.enable = true;
    offload.enableOffloadCmd = true;
    amdgpuBusId = "PCI:197:0:0";
    nvidiaBusId = "PCI:196:0:0";
  };

  # OpenRazer: keyStatistics disabled to prevent conflict with kanata
  hardware.openrazer = {
    enable = true;
    keyStatistics = false;
    users = [ "adriel" ];
  };

  networking.extraHosts = ''
    192.168.4.27 plex-nix
  '';

  local.wifi-profiles.cotu.enable = true;
  local.wifi-profiles.reddit-guest.enable = true;

  security.sudo.extraConfig = ''
    Defaults env_keep += "SSH_AUTH_SOCK"
  '';
}

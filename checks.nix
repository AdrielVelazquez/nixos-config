# checks.nix
{
  inputs,
  lib,
  pkgs,
  system,
  src,
  nixosConfigurations,
  homeConfigurations,
  systemConfigs,
}:

let
  checkSources = import ./checks/sources.nix {
    inherit lib;
    root = src;
  };
  nixosOutputNames = builtins.attrNames nixosConfigurations;
  homeOutputNames = builtins.attrNames homeConfigurations;
  systemOutputNames = builtins.attrNames systemConfigs;
  sharedSubstituters = [
    "https://cache.nixos.org"
    "https://nix-community.cachix.org"
    "https://cache.nixos-cuda.org"
  ];
  sharedTrustedPublicKeys = [
    "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
    "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
    "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M="
  ];
  hasSharedSubstituters =
    settings: lib.all (substituter: builtins.elem substituter settings.substituters) sharedSubstituters;
  hasSharedTrustedPublicKeys =
    settings:
    lib.all (publicKey: builtins.elem publicKey settings.trusted-public-keys) sharedTrustedPublicKeys;
  hasNoNiriCache =
    settings:
    lib.all (substituter: !(lib.hasInfix "niri" substituter)) settings.substituters
    && lib.all (publicKey: !(lib.hasPrefix "niri" publicKey)) settings.trusted-public-keys;
  frameworkSystem = systemConfigs.cachyos-framework13.config;
  frameworkHomeOutput = homeConfigurations.cachyos-framework13;
  frameworkHome = frameworkHomeOutput.config;
  homeFilesByTarget =
    home: lib.mapAttrs' (_: file: lib.nameValuePair file.target file) home.home.file;
  frameworkHomeFiles = homeFilesByTarget frameworkHome;
  frameworkPortalPackages = map toString frameworkHome.xdg.portal.extraPortals;
  frameworkGraphics = frameworkSystem.system-graphics;
  razerSystemOutput = nixosConfigurations.razer14;
  razerSystem = razerSystemOutput.config;
  razerSysctl = razerSystem.boot.kernel.sysctl;
  razerHome = razerSystem.home-manager.users.adriel;
  razerHomeFiles = homeFilesByTarget razerHome;
  frameworkWorkHome = nixosConfigurations.framework-work.config.home-manager.users.adriel;
  niriUpstream = lib.attrByPath [ "packages" system "niri" ] null inputs.niri;
  nativeNiri = home: lib.attrByPath [ "wayland" "windowManager" "niri" ] { } home;
  razerNativeNiri = nativeNiri razerHome;
  frameworkNativeNiri = nativeNiri frameworkHome;
  enabledHomeNiriProfiles = [
    razerNativeNiri
    frameworkNativeNiri
  ];
  homeNiriUsesUpstream =
    niri: (niri.package or null) != null && toString niri.package == toString niriUpstream;
  homeNiriOwnsOnlyConfig =
    niri:
    (niri.checkConfig or false)
    && !(lib.attrByPath [ "systemd" "enable" ] true niri)
    && (niri.portalPackage or null) == null
    && (niri.xwaylandSatellitePackage or null) == null;
  integratedGpuEnv = {
    DRI_PRIME = "0";
    __NV_PRIME_RENDER_OFFLOAD = "0";
    __GLX_VENDOR_LIBRARY_NAME = "mesa";
    __VK_LAYER_NV_optimus = "non_NVIDIA_only";
  };
  hasNoIntegratedGpuSessionVariables =
    homeConfig:
    lib.all (name: !(builtins.hasAttr name homeConfig.home.sessionVariables)) (
      builtins.attrNames integratedGpuEnv
    );

  expectedZenEssentials = {
    "Google Gemini" = {
      url = "https://gemini.google.com/";
      position = 101;
      isEssential = true;
    };
    "GitHub" = {
      url = "https://github.com/";
      position = 102;
      isEssential = true;
    };
    "Google Messages" = {
      url = "https://messages.google.com/web/conversations";
      position = 103;
      isEssential = true;
    };
    "Aster Mail" = {
      url = "https://app.astermail.org/u/0";
      position = 104;
      isEssential = true;
    };
  };
  hasZenEssentialsContract =
    home:
    let
      profile = home.programs.zen-browser.profiles.default;
      essentials = lib.mapAttrs (_: pin: { inherit (pin) url position isEssential; }) profile.pins;
    in
    profile.pinsForce && profile.pinsForceAction == "demote" && essentials == expectedZenEssentials;
  packagesNamed =
    pname: packages: builtins.filter (package: (package.pname or null) == pname) packages;
  learningSkillNames = [
    "ce-compound"
    "ce-compound-refresh"
  ];
  learningSkills = pkgs.linkFarm "opencode-learning-skills" (
    map (name: {
      inherit name;
      path = razerHome.programs.opencode.skills.${name};
    }) learningSkillNames
  );
  hasPinnedOpenCodeSkills =
    home:
    home.programs.opencode.enable
    && builtins.elem {
      package = "file://${inputs.superpowers}";
    } home.programs.opencode.settings.plugins
    &&
      lib.filter (lib.hasPrefix "ce-") (builtins.attrNames home.programs.opencode.skills)
      == learningSkillNames
    && lib.all (
      name: home.programs.opencode.skills.${name} == "${inputs.compound-engineering}/skills/${name}"
    ) learningSkillNames;
  openspecSkillNames = [
    "openspec-propose"
    "openspec-explore"
    "openspec-apply-change"
    "openspec-update-change"
    "openspec-sync-specs"
    "openspec-archive-change"
  ];
  openspecFiles =
    files: lib.filterAttrs (name: _: lib.hasPrefix ".config/opencode/skills/openspec-" name) files;
  retiredAgentPackages = [
    "codex"
    "codex-cli"
    "codex-desktop"
    "gemini-cli"
    "antigravity"
    "antigravity-cli"
    "code-cursor"
    "cursor"
    "cursor-cli"
    "claude-code"
    "aider-chat"
    "goose-cli"
    "amp"
    "amp-cli"
    "crush"
    "windsurf"
    "cline"
    "ai-kitten"
  ];
  hasOnlyOpencode =
    packages: lib.all (package: !(builtins.elem (lib.getName package) retiredAgentPackages)) packages;
  retiredAgentFileRoots = [
    ".codex/"
    ".claude/"
    ".gemini/"
    ".cursor/"
    ".agents/skills/"
  ];
  frameworkSystemDocker = packagesNamed "docker" frameworkSystem.environment.systemPackages;
  frameworkSystemSteam = packagesNamed "steam" frameworkSystem.environment.systemPackages;
  frameworkHomeDocker = packagesNamed "docker" frameworkHome.home.packages;
  frameworkHomeSteam = packagesNamed "steam" frameworkHome.home.packages;
  frameworkHeadroom = packagesNamed "headroom-ai" frameworkHome.home.packages;
  razerHeadroom = packagesNamed "headroom-ai" razerHome.home.packages;
  headroomPackage = if frameworkHeadroom == [ ] then null else builtins.head frameworkHeadroom;
  razerHeadroomPackage = if razerHeadroom == [ ] then null else builtins.head razerHeadroom;
  retainedOpencode = razerHome.programs.opencode.package;
  legacyWorkHome =
    (frameworkHomeOutput.extendModules {
      modules = [
        ./modules/home-manager/opencode-work.nix
        {
          local.pi.enable = lib.mkForce false;
          local.opencode.enable = lib.mkForce true;
          local.opencode.llmPlatform.enable = true;
        }
      ];
    }).config;
  # Exercise the exact packaged provider selected by the work configuration.
  llmPlatformPlugin = lib.removePrefix "file://" legacyWorkHome.local.opencode.llmPlatform.plugin;
  headroomFixedPortModule = lib.evalModules {
    specialArgs = { inherit pkgs; };
    modules = [
      ./modules/home-manager/headroom.nix
      (
        { lib, ... }:
        {
          options.home.packages = lib.mkOption {
            type = lib.types.listOf lib.types.package;
            default = [ ];
          };
          config.local.headroom = {
            enable = true;
            wrapDefaults = {
              memory = true;
              codeGraph = true;
              port = 48789;
            };
          };
        }
      )
    ];
  };
  headroomFixedPortPackage = builtins.head headroomFixedPortModule.config.home.packages;
  headroomManagedOpencodeConfig = pkgs.writeText "headroom-managed-opencode.json" (
    builtins.toJSON {
      sentinel = "home-manager";
      mcp.servers.serena = {
        type = "local";
        command = [
          "uvx"
          "serena"
        ];
        disabled = false;
      };
    }
  );
  headroomFakeOpencode = pkgs.writeShellScriptBin "opencode" ''
    set -eu

    test "$HEADROOM_OPENCODE_WRAPPED" = 1
    test "$HEADROOM_PROXY_URL" = "http://127.0.0.1:$HEADROOM_TEST_PORT"
    test "$1" = --standalone
    test "$(command -v opencode)" = "$HEADROOM_OPENCODE_REAL_BIN"
    test -n "''${OPENCODE_CONFIG:-}"
    test "$OPENCODE_CONFIG" != "$HOME/.config/opencode/opencode.json"
    test -w "$OPENCODE_CONFIG"
    case "$OPENCODE_CONFIG" in
      "$XDG_RUNTIME_DIR"/headroom-opencode.*/opencode.json) ;;
      *) exit 1 ;;
    esac
    test "$(${pkgs.coreutils}/bin/stat -c '%a' "$OPENCODE_CONFIG")" = 600
    ${pkgs.python3.interpreter} -c \
      'import fastapi, h2, httpx, magika, mcp, onnxruntime, openai, orjson, sqlite_vec, transformers, uvicorn, watchdog, websockets, zstandard'
    if [ "''${HEADROOM_TEST_EXPECT_PROXY_FEATURES:-0}" = 1 ]; then
      ${pkgs.python3.interpreter} -c 'import json, os, urllib.request; payload = json.load(urllib.request.urlopen("http://127.0.0.1:%s/health" % os.environ["HEADROOM_TEST_PORT"], timeout=2)); assert payload["config"]["memory"] is True, payload; assert payload["config"]["code_graph"] is True, payload'
    fi
    ${pkgs.jq}/bin/jq -e --arg baseURL "http://127.0.0.1:$HEADROOM_TEST_PORT/v1" '
      .sentinel == "home-manager"
      and .mcp.servers.headroom.type == "local"
      and .providers.headroom.settings.baseURL == $baseURL
      and (has("provider") | not)
    ' "$OPENCODE_CONFIG"
    if [ "''${HEADROOM_TEST_EXPECT_SERENA:-0}" = 1 ]; then
      command -v uvx >/dev/null
      ${pkgs.jq}/bin/jq -e '
        .mcp.servers.serena.command[0] == "uvx"
        and .mcp.servers.serena.environment.PYTHONPATH == ""
        and .mcp.servers.serena.environment.PYTHONHOME == ""
      ' "$OPENCODE_CONFIG"
    else
      ${pkgs.jq}/bin/jq -e '.mcp.servers.serena.disabled == true' "$OPENCODE_CONFIG"
    fi
    ${pkgs.jq}/bin/jq -e --arg baseURL "http://127.0.0.1:$HEADROOM_TEST_PORT/v1" '
      .mcp.servers.headroom.type == "local"
      and .providers.headroom.settings.baseURL == $baseURL
      and (has("plugin") | not)
      and (has("provider") | not)
    ' <<EOF
    $OPENCODE_CONFIG_CONTENT
    EOF
    ${pkgs.coreutils}/bin/printf '%s\n' "$OPENCODE_CONFIG" > "$HEADROOM_TEST_CONFIG_CAPTURE"
  '';
  razerLlama = packagesNamed "llama-cpp" razerHome.home.packages;
  cudaArchitectureFlags =
    package:
    builtins.filter (flag: lib.hasPrefix "-DCMAKE_CUDA_ARCHITECTURES" flag) (package.cmakeFlags or [ ]);
  includesSm120 =
    package:
    let
      flags = cudaArchitectureFlags package;
    in
    builtins.length flags == 1
    && builtins.elem "120" (
      lib.splitString ";" (lib.removePrefix "-DCMAKE_CUDA_ARCHITECTURES:STRING=" (builtins.head flags))
    );
  waybarAudio = razerHome.programs.waybar.settings.mainBar.pulseaudio;

  frameworkServices = frameworkSystem.systemd.services;
  frameworkTimers = frameworkSystem.systemd.timers;
  frameworkGcService = frameworkServices.nix-gc or { };
  frameworkOptimiseService = frameworkServices.nix-optimise or { };
  frameworkGcTimer = frameworkTimers.nix-gc or { };
  frameworkOptimiseTimer = frameworkTimers.nix-optimise or { };
  isIdleMaintenanceService =
    service:
    lib.attrByPath [ "serviceConfig" "Type" ] null service == "oneshot"
    && lib.attrByPath [ "serviceConfig" "Nice" ] null service == 19
    && lib.attrByPath [ "serviceConfig" "CPUSchedulingPolicy" ] null service == "idle"
    && lib.attrByPath [ "serviceConfig" "IOSchedulingClass" ] null service == "idle";
  frameworkAssertions = frameworkSystem.system-manager.preActivationAssertions;
  falconDropIn =
    frameworkSystem.environment.etc."systemd/system/falcon-sensor.service.d/50-resource-limits.conf".text;
  orbitDropIn =
    frameworkSystem.environment.etc."systemd/system/orbit.service.d/50-resource-limits.conf".text;
  duoDropIn =
    frameworkSystem.environment.etc."systemd/system/duo-desktop.service.d/50-resource-limits.conf".text;
  greetdConfig = frameworkSystem.environment.etc."greetd/config.toml".text;
  greetdUnit = frameworkSystem.systemd.units."greetd.service".text;
  frameworkNiriServiceSource = lib.attrByPath [
    "environment"
    "etc"
    "systemd/user/niri.service"
    "source"
  ] null frameworkSystem;
  frameworkNiriShutdownSource = lib.attrByPath [
    "environment"
    "etc"
    "systemd/user/niri-shutdown.target"
    "source"
  ] null frameworkSystem;
  hasFleetInput = inputs ? nixpkgs-fleet;
  primaryLinuxPackages = inputs.nixpkgs.legacyPackages.${system};
  fleetLinuxPackages =
    if hasFleetInput then
      import inputs.nixpkgs-fleet {
        inherit system;
        config.allowUnfree = true;
      }
    else
      { };
  orbitSecretPathContract = import ./tests/orbit-secret-path-contract.nix {
    inherit lib;
    pkgs = fleetLinuxPackages;
  };
  snoocertService = frameworkServices.snoocert-trust;
  snoocertPath = frameworkSystem.systemd.paths.snoocert-trust;
  snoocertExecStart = toString snoocertService.serviceConfig.ExecStart;
  snoocertExecStartParts = lib.splitString " " snoocertExecStart;
  snoocertScript = builtins.head snoocertExecStartParts;
  snoocertConfiguredTrustExecutable =
    if builtins.length snoocertExecStartParts > 2 then builtins.elemAt snoocertExecStartParts 1 else "";
  frameworkOrbitCredential = builtins.head (
    frameworkServices.orbit.serviceConfig.LoadCredential or [ "" ]
  );
  configurationContract =
    let
      failed = map (check: check.message) (
        lib.filter (check: !check.assertion) [
          {
            assertion =
              nixosOutputNames == [
                "framework-work"
                "razer14"
              ];
            message = "NixOS must expose the Framework work and Razer hosts";
          }
          {
            assertion = homeOutputNames == [ "cachyos-framework13" ];
            message = "Home Manager must expose only the active standalone Framework configuration";
          }
          {
            assertion = systemOutputNames == [ "cachyos-framework13" ];
            message = "system-manager must expose only cachyos-framework13";
          }
          {
            assertion = !(systemConfigs ? default);
            message = "systemConfigs.default must not alias the Framework configuration";
          }
          {
            assertion =
              (razerSystem.nix.settings.download-buffer-size or null) == 536870912
              && (frameworkSystem.nix.settings.download-buffer-size or null) == 536870912;
            message = "Managed Linux hosts must use the shared 512 MiB Nix download buffer";
          }
          {
            assertion = frameworkSystem.nix.settings.trusted-users == [ "root" ];
            message = "Framework Nix trusted-users must use the root-only default";
          }
          {
            assertion = hasSharedSubstituters frameworkSystem.nix.settings;
            message = "Framework must use the shared binary-cache list";
          }
          {
            assertion = hasSharedTrustedPublicKeys frameworkSystem.nix.settings;
            message = "Framework must trust the shared binary-cache keys";
          }
          {
            assertion =
              hasSharedSubstituters razerSystem.nix.settings
              && hasSharedTrustedPublicKeys razerSystem.nix.settings;
            message = "Razer must retain the shared binary-cache policy";
          }
          {
            assertion = hasNoNiriCache frameworkSystem.nix.settings && hasNoNiriCache razerSystem.nix.settings;
            message = "No managed host may trust a Niri fork binary cache";
          }
          {
            assertion =
              razerSysctl."vm.dirty_background_bytes" == 268435456
              && razerSysctl."vm.dirty_bytes" == 1073741824
              && !(builtins.hasAttr "vm.dirty_background_ratio" razerSysctl)
              && !(builtins.hasAttr "vm.dirty_ratio" razerSysctl);
            message = "Razer dirty-page tuning must use byte thresholds without ratio writes";
          }
          {
            assertion =
              razerSysctl."fs.inotify.max_user_watches" == 524288
              && razerSysctl."fs.inotify.max_user_instances" == 524288;
            message = "Razer must retain the pinned NixOS inotify defaults";
          }
          {
            assertion = frameworkGraphics.enable32Bit;
            message = "Framework Steam must have the 32-bit system graphics tree enabled";
          }
          {
            assertion =
              toString frameworkGraphics.package == toString primaryLinuxPackages.mesa
              && toString frameworkGraphics.package32 == toString primaryLinuxPackages.pkgsi686Linux.mesa;
            message = "system-manager graphics must use the non-deprecated Mesa package paths";
          }
          {
            assertion = lib.attrByPath [ "local" "nix-maintenance" "enable" ] false frameworkSystem;
            message = "Framework must enable bounded Nix maintenance";
          }
          {
            assertion =
              (frameworkGcService.startAt or [ ]) == [ "Sun *-*-* 03:00:00" ]
              && lib.hasInfix "nix-collect-garbage --delete-older-than 14d" (frameworkGcService.script or "");
            message = "Framework GC must run weekly with 14-day generation retention";
          }
          {
            assertion =
              (frameworkOptimiseService.startAt or [ ]) == [ "Sun *-*-* 05:00:00" ]
              && lib.hasInfix "nix-store --optimise" (frameworkOptimiseService.script or "");
            message = "Framework store optimisation must run on its separate weekly schedule";
          }
          {
            assertion =
              isIdleMaintenanceService frameworkGcService && isIdleMaintenanceService frameworkOptimiseService;
            message = "Framework Nix maintenance must use idle CPU and I/O priority";
          }
          {
            assertion =
              lib.attrByPath [ "timerConfig" "Persistent" ] false frameworkGcTimer
              && lib.attrByPath [ "timerConfig" "Persistent" ] false frameworkOptimiseTimer
              && lib.attrByPath [ "timerConfig" "RandomizedDelaySec" ] null frameworkGcTimer == "1h"
              && lib.attrByPath [ "timerConfig" "RandomizedDelaySec" ] null frameworkOptimiseTimer == "1h";
            message = "Framework Nix maintenance timers must persist with randomized delay";
          }
          {
            assertion = builtins.length frameworkSystemDocker == 1 && frameworkHomeDocker == [ ];
            message = "Docker daemon and CLI must be owned only by system-manager";
          }
          {
            assertion = frameworkSystemSteam == [ ] && builtins.length frameworkHomeSteam == 1;
            message = "Steam must be owned only by Framework Home Manager";
          }
          {
            assertion = hasFleetInput && inputs.nixpkgs.outPath != inputs.nixpkgs-fleet.outPath;
            message = "primary nixpkgs and the Fleet package fork must remain separate inputs";
          }
          {
            assertion =
              hasFleetInput && (fleetLinuxPackages.fleet-orbit.version or null) == "1.61.0-unstable-2026-09-28";
            message = "nixpkgs-fleet must provide Fleet Orbit 1.61.0-unstable-2026-09-28";
          }
          {
            assertion = hasFleetInput && inputs.system-manager.inputs.nixpkgs.rev == inputs.nixpkgs.rev;
            message = "system-manager must follow primary nixpkgs";
          }
          {
            assertion =
              inputs.niri.inputs.nixpkgs.outPath == inputs.nixpkgs.outPath
              && !(inputs.niri.inputs ? rust-overlay);
            message = "Official Niri must follow primary nixpkgs without retaining rust-overlay";
          }
          {
            assertion =
              toString frameworkSystem.local.orbit.package == toString fleetLinuxPackages.fleet-orbit
              &&
                toString frameworkSystem.local.orbit.desktop.package == toString fleetLinuxPackages.fleet-desktop;
            message = "Framework Orbit packages must come only from nixpkgs-fleet";
          }
          {
            assertion = !(frameworkServices ? setup-greetd);
            message = "system-manager must not install greetd from a boot service";
          }
          {
            assertion = !(frameworkServices ? setup-bolt);
            message = "system-manager must not install bolt from a boot service";
          }
          {
            assertion = snoocertService.wantedBy == [ "multi-user.target" ];
            message = "Snoocert trust must run once when the system target starts";
          }
          {
            assertion = snoocertConfiguredTrustExecutable == "/usr/bin/trust";
            message = "Snoocert must use CachyOS's host-native trust integration";
          }
          {
            assertion =
              builtins.attrNames snoocertPath.pathConfig == [ "PathChanged" ]
              && snoocertPath.pathConfig.PathChanged == frameworkSystem.local.snoocert.certPath;
            message = "Snoocert must watch certificate changes without a persistent PathExists loop";
          }
          {
            assertion = !(frameworkServices ? remove-native-orbit);
            message = "system-manager must not remove native Orbit from a boot service";
          }
          {
            assertion = frameworkAssertions.orbitNativePackageConflict.enable or false;
            message = "Orbit must reject native Fleet package conflicts before activation";
          }
          {
            assertion =
              frameworkOrbitCredential == "enroll-secret:/run/secrets/fleet_enroll_secret"
              && !(lib.hasInfix "/nix/store/" frameworkOrbitCredential);
            message = "Framework Orbit must load its enrollment secret from the runtime SOPS path";
          }
          {
            assertion =
              lib.hasInfix "/usr/bin/pacman -Q" (frameworkAssertions.orbitNativePackageConflict.script or "")
              && lib.hasInfix "just migrate-cachyos-orbit" (
                frameworkAssertions.orbitNativePackageConflict.script or ""
              );
            message = "the Orbit conflict assertion must identify the explicit migration";
          }
          {
            assertion = frameworkAssertions.niriNativePackages.enable or false;
            message = "Niri must verify its native CachyOS prerequisites before activation";
          }
          {
            assertion = frameworkAssertions.boltNativePackage.enable or false;
            message = "Bolt must verify its native CachyOS prerequisite before activation";
          }
          {
            assertion = lib.hasInfix ''user = "greeter"'' greetdConfig;
            message = "tuigreet must run as the native greeter account";
          }
          {
            assertion = lib.hasInfix "X-RestartIfChanged=false" greetdUnit;
            message = "Framework greetd must not restart during system-manager activation";
          }
          {
            assertion =
              lib.all (niri: niri.enable or false) enabledHomeNiriProfiles && razerSystem.programs.niri.enable;
            message = "Niri must be enabled only for the Razer and Framework Linux consumers";
          }
          {
            assertion = lib.all homeNiriOwnsOnlyConfig enabledHomeNiriProfiles;
            message = "Home Manager Niri must validate KDL without overlapping systemd, portal, or Xwayland ownership";
          }
          {
            assertion =
              frameworkHome.xdg.portal.enable
              && builtins.elem (toString frameworkHomeOutput.pkgs.xdg-desktop-portal-gnome) frameworkPortalPackages
              && builtins.elem (toString frameworkHomeOutput.pkgs.xdg-desktop-portal-gtk) frameworkPortalPackages;
            message = "Framework Niri must publish the GNOME screen-cast and GTK fallback portal backends";
          }
          {
            assertion =
              !(lib.attrByPath [ "programs" "niri" "useNautilus" ] true razerSystem)
              && !(lib.attrByPath [
                "systemd"
                "user"
                "services"
                "niri"
                "restartIfChanged"
              ] true razerSystem);
            message = "NixOS Niri must retain GTK portal and session-safe restart policy";
          }
          {
            assertion =
              lib.hasInfix "MemoryHigh=256M" falconDropIn
              && lib.hasInfix "MemoryMax=512M" falconDropIn
              && lib.hasInfix "MemorySwapMax=0" falconDropIn;
            message = "Falcon must use the 256 MiB soft and 512 MiB hard memory limits";
          }
          {
            assertion =
              lib.hasInfix "CPUWeight=100" orbitDropIn
              && lib.hasInfix "CPUQuota=20%" orbitDropIn
              && lib.hasInfix "MemoryHigh=480M" orbitDropIn
              && lib.hasInfix "MemoryMax=500M" orbitDropIn;
            message = "Orbit resource controls must remain at the measured policy";
          }
          {
            assertion =
              lib.hasInfix "CPUWeight=1" duoDropIn
              && lib.hasInfix "CPUQuota=0.25%" duoDropIn
              && lib.hasInfix "MemoryHigh=80M" duoDropIn
              && lib.hasInfix "MemoryMax=96M" duoDropIn;
            message = "Duo resource controls must remain at the measured policy";
          }
          {
            assertion = razerSystem.local.apple-studio-display-brightness.enable;
            message = "the Razer host must explicitly enable Studio Display brightness support";
          }
          {
            assertion = frameworkSystem.local.apple-studio-display-brightness.enable;
            message = "the Framework host must explicitly enable Studio Display brightness support";
          }
          {
            assertion = lib.attrByPath [
              "local"
              "niri"
              "appleStudioDisplay"
              "enable"
            ] false razerHome;
            message = "the Razer Home Manager config must enable Studio Display behavior";
          }
          {
            assertion = lib.attrByPath [
              "local"
              "niri"
              "appleStudioDisplay"
              "enable"
            ] false frameworkHome;
            message = "the Framework Home Manager config must enable Studio Display behavior";
          }
          {
            assertion =
              niriUpstream != null
              && lib.all homeNiriUsesUpstream enabledHomeNiriProfiles
              && toString razerSystem.programs.niri.package == toString niriUpstream;
            message = "Every enabled Linux Niri consumer must share the official upstream derivation";
          }
          {
            assertion =
              niriUpstream != null
              && toString frameworkNiriServiceSource == "${niriUpstream}/lib/systemd/user/niri.service"
              && toString frameworkNiriShutdownSource == "${niriUpstream}/lib/systemd/user/niri-shutdown.target";
            message = "system-manager must install CachyOS Niri units from the official package";
          }
          {
            assertion =
              razerNativeNiri.settings.xwayland-satellite.path
              == lib.getExe razerSystemOutput.pkgs.xwayland-satellite
              &&
                frameworkNativeNiri.settings.xwayland-satellite.path
                == lib.getExe frameworkHomeOutput.pkgs.xwayland-satellite;
            message = "Xwayland Satellite must come from each Home Manager output's primary nixpkgs package set";
          }
          {
            assertion =
              razerNativeNiri.package.doCheck
              && frameworkNativeNiri.package.doCheck
              && razerSystem.programs.niri.package.doCheck;
            message = "Niri packages must retain their upstream check setting";
          }
          {
            assertion = lib.versionAtLeast razerSystemOutput.pkgs.rtk.version "0.44.0";
            message = "Home Manager must use upstream RTK 0.44.0 or newer";
          }
          {
            assertion = builtins.length frameworkHeadroom == 1 && builtins.length razerHeadroom == 1;
            message = "Framework and Razer Home Manager must each install the Headroom CLI exactly once";
          }
          {
            assertion =
              builtins.pathExists "${inputs.superpowers}/index.js"
              && hasPinnedOpenCodeSkills razerHome
              && frameworkHome.local.pi.workflow.enable
              && builtins.elem "${inputs.superpowers}" frameworkHome.programs.pi-coding-agent.settings.packages
              && lib.all (
                name:
                builtins.elem "${inputs.compound-engineering}/skills/${name}" frameworkHome.programs.pi-coding-agent.settings.skills
              ) learningSkillNames;
            message = "Both hosts must load native Superpowers and only the two pinned CE learning skills";
          }
          {
            assertion = lib.all (phrase: lib.hasInfix phrase frameworkHome.programs.pi-coding-agent.context) [
              "# Evidence"
              "web_search"
              "fetch_content"
              "# Working style"
              "potential user work"
              "git reset --hard"
              "authorization"
              "lead with the outcome"
              "comment density"
              "Never ask in plain text and wait"
              "Inbox"
              "keep the header short"
            ];
            message = "Pi guidance must keep the evidence-gathering and working-style sections that Pi's minimal system prompt lacks";
          }
          {
            assertion =
              let
                piHome =
                  (frameworkHomeOutput.extendModules {
                    modules = [
                      {
                        local.pi.llmPlatform.enable = lib.mkForce false;
                        local.headroom.pi.enable = lib.mkForce false;
                      }
                    ];
                  }).config;
                piOnly = piHome.local.pi;
              in
              piOnly.ui.enable
              && piOnly.lsp.enable
              && piOnly.workflow.enable
              && piOnly.openspec.enable
              && piOnly.capabilities.ast.enable
              && piOnly.capabilities.web.enable
              && !piOnly.llmPlatform.enable
              && !piOnly.modelRoles.enable
              && !piOnly.routing.enable;
            message = "A host that only enables Pi must get every standalone feature by default; roles and routing follow llmPlatform";
          }
          {
            assertion =
              frameworkHome.local.pi.modelRoles.enable
              && frameworkHome.local.pi.routing.enable
              && frameworkHome.local.pi.ui.enable
              && frameworkHome.local.pi.lsp.enable
              && frameworkHome.local.pi.capabilities.ast.enable
              && frameworkHome.local.pi.capabilities.web.enable;
            message = "Framework must keep every Pi feature enabled";
          }
          {
            assertion =
              !(inputs ? android-skills)
              && !(inputs ? ai-kitten)
              &&
                lib.all
                  (
                    files:
                    lib.all (
                      name:
                      name == ".gemini/config/hooks.json"
                      || !(lib.any (root: lib.hasPrefix root name) retiredAgentFileRoots)
                    ) (builtins.attrNames files)
                  )
                  [
                    frameworkHomeFiles
                    razerHomeFiles
                  ];
            message = "Retired agents must not receive managed config apart from the existing optional Tuios Antigravity hook";
          }
          {
            assertion =
              lib.all
                (
                  home:
                  builtins.length (packagesNamed "openspec" home.home.packages) == 1
                  && lib.all (
                    name:
                    builtins.hasAttr name home.programs.opencode.skills
                    && home.xdg.configFile."opencode/skills/${name}".recursive
                  ) openspecSkillNames
                )
                [
                  frameworkHome
                  razerHome
                ];
            message = "Retained OpenCode must install OpenSpec and its six core skills";
          }
          {
            assertion =
              lib.all
                (
                  home:
                  let
                    scout = home.programs.opencode.settings.agents.scout;
                  in
                  scout.mode == "subagent"
                  && lib.any (rule: rule.action == "edit" && rule.effect == "deny") scout.permissions
                )
                [
                  razerHome
                ]
              &&
                lib.all
                  (
                    home:
                    lib.all (name: (home.programs.opencode.settings.agents.${name}.model or null) != null) [
                      "plan"
                      "build"
                      "scout"
                      "explore"
                      "title"
                    ]
                  )
                  [
                    razerHome
                  ];
            message = "Retained OpenCode must define a read-only scout and exact role mappings; Pi roles are checked through the native parser";
          }
          {
            assertion =
              lib.all
                (
                  home:
                  let
                    settings = home.programs.opencode.settings;
                  in
                  settings.snapshots == true
                  && (settings.experimental or { }).todo or false == true
                  && lib.any (rule: rule.action == "read" && rule.resource == "*.env" && rule.effect == "deny") (
                    settings.permissions or [ ]
                  )
                  && (settings.lsp or { }) ? gopls
                  && ((settings.lsp.gopls or { }).command or [ ]) != [ ]
                  && ((settings.lsp.pyright or { }).disabled or false) == true
                  && lib.all (
                    entry:
                    (entry.command or [ ]) != [ ]
                    && (builtins.elemAt (entry.command or [ ]) (builtins.length (entry.command or [ ]) - 1)) == "$FILE"
                  ) (lib.attrValues (lib.filterAttrs (_: v: !(v.disabled or false)) (settings.formatter or { })))
                  && ((settings.formatter.gofmt or { }).disabled or false) == true
                  && lib.any (
                    plugin:
                    builtins.isAttrs plugin
                    && lib.hasInfix "/plugins/rtk" (plugin.package or "")
                    && builtins.isString (plugin.options.bin or null)
                  ) (settings.plugins or [ ])
                  && (home.programs.opencode.extraPackages or [ ]) != [ ]
                  && home.programs.opencode.validateFiles.config or false == true
                )
                [
                  razerHome
                  frameworkHome
                ];
            message = "OpenCode must enable snapshots and the todo tool, carry the Pi ported permission denies, run the configured LSP and formatter toolchain with $FILE contracts, ship the rtk plugin, and validate its settings";
          }
          {
            assertion =
              builtins.length (packagesNamed "llmp" frameworkHome.home.packages) == 1
              && packagesNamed "llmp" razerHome.home.packages == [ ];
            message = "The optional llmp CLI must be installed only on Framework";
          }
          {
            assertion =
              lib.all hasOnlyOpencode [
                frameworkHome.home.packages
                (lib.filter (package: lib.getName package != "antigravity-cli") razerHome.home.packages)
                frameworkSystem.environment.systemPackages
                razerSystem.environment.systemPackages
              ]
              &&
                lib.all
                  (
                    home:
                    builtins.length (packagesNamed "opencode" home.home.packages) == 1
                    && !home.programs.opencode.enableMcpIntegration
                    && home.programs.opencode.settings.mcp ? servers
                  )
                  [
                    frameworkHome
                    razerHome
                  ]
              && frameworkHome.local.pi.enable
              && frameworkHome.local.pi.llmPlatform.enable
              && frameworkHome.local.pi.workflow.enable
              && frameworkHome.local.pi.openspec.enable
              && frameworkHome.local.pi.routing.enable
              && frameworkHome.local.headroom.pi.enable
              && frameworkHome.programs.opencode.enable
              && (frameworkHome.local.opencode.llmPlatform.enable or false)
              && frameworkHome.local.openspec.enable
              && builtins.length (packagesNamed "opencode" frameworkHome.home.packages) == 1
              && frameworkHome.programs.zsh.shellAliases.oc == "headroom wrap opencode"
              && builtins.length (packagesNamed "pi-coding-agent" frameworkHome.home.packages) == 1
              && razerHome.local.pi.enable
              && !razerHome.local.pi.llmPlatform.enable
              && razerHome.local.pi.modelRoles.enable
              && razerHome.local.headroom.pi.enable
              && frameworkHomeFiles ? ".config/opencode/opencode.json";
            message = "Framework must retain managed Pi alongside restored native-MCP OpenCode and its oc alias; Razer must run Pi on OpenCode Go with no LLM Platform provider while retaining its existing OpenCode setup";
          }
          {
            assertion = razerHome.programs.zen-browser.env == integratedGpuEnv;
            message = "Razer Zen must receive the exact integrated-GPU launcher environment";
          }
          {
            assertion = lib.all hasZenEssentialsContract [
              frameworkHome
              frameworkWorkHome
              razerHome
            ];
            message = "All Zen profiles must declare exactly Gemini, GitHub, Google Messages, and Aster Mail as ordered Essentials and demote undeclared pins";
          }
          {
            assertion = hasNoIntegratedGpuSessionVariables razerHome;
            message = "Razer integrated-GPU variables must not leak into the global session";
          }
          {
            assertion =
              !(razerSystem.nixpkgs.config ? cudaCapabilities)
              && builtins.length razerLlama == 1
              && includesSm120 (builtins.head razerLlama);
            message = "embedded Razer Home Manager must provide CUDA llama-cpp using default cudaCapabilities (including sm_120) so cache.nixos-cuda.org hits";
          }
        ]
      );
    in
    lib.assertMsg (failed == [ ]) (
      "Configuration contract failed:\n"
      + lib.concatStringsSep "\n" (map (message: "- ${message}") failed)
    );
in
{
  # NixOS configuration check
  razer14 = nixosConfigurations.razer14.config.system.build.toplevel;
  framework-work = nixosConfigurations.framework-work.config.system.build.toplevel;
  framework-work-contract = import ./checks/framework-work.nix {
    inherit
      lib
      pkgs
      nixosConfigurations
      homeConfigurations
      ;
  };
  snoocert-lifecycle = import "${checkSources.snoocert-lifecycle}/checks/snoocert-lifecycle.nix" {
    inherit pkgs;
  };
  snoocert-bundle =
    pkgs.runCommand "snoocert-bundle-check"
      {
        nativeBuildInputs = [
          pkgs.bash
          pkgs.openssl
          pkgs.coreutils
          pkgs.gnugrep
          pkgs.nss.tools
        ];
      }
      ''
        bash ${checkSources.snoocert-bundle}/tests/snoocert-bundle.sh ${checkSources.snoocert-bundle}
        touch "$out"
      '';

  # Home Manager configuration check
  home-cachyos-framework13 = homeConfigurations.cachyos-framework13.activationPackage;

  # system-manager configuration check
  system-cachyos-framework13 = systemConfigs.cachyos-framework13;

  configuration-contract =
    assert configurationContract;
    pkgs.runCommand "configuration-contract" { } ''
      touch "$out"
    '';

  yazi-config = pkgs.runCommand "yazi-config-check" { } ''
    ${pkgs.python3.interpreter} ${./tests/yazi-config.py} \
      ${lib.getExe frameworkHome.programs.yazi.package} \
      ${frameworkHome.xdg.configFile."yazi/yazi.toml".source} \
      ${razerHome.xdg.configFile."yazi/yazi.toml".source}
    touch "$out"
  '';

  tuios-agent-summary =
    pkgs.runCommand "tuios-agent-summary-check"
      {
        nativeBuildInputs = [
          pkgs.bash
          pkgs.jq
        ];
      }
      ''
        ${pkgs.python3.interpreter} ${./tests/tuios-agent-summary.py} \
          ${./modules/home-manager/tuios-agent-summary.jq} \
          ${toString frameworkHome.local.tuios.settings.dock.custom.agents.max-width} \
          ${toString razerHome.local.tuios.settings.dock.custom.agents.max-width}
        ${pkgs.python3.interpreter} ${./tests/tuios-agent-summary-watch.py} \
          ${./modules/home-manager/tuios-agent-summary.sh} \
          ${./modules/home-manager/tuios-agent-summary.jq}
        touch "$out"
      '';

  ssh-host-isolation =
    pkgs.runCommand "ssh-host-isolation-check"
      {
        nativeBuildInputs = [ pkgs.openssh ];
      }
      ''
        export HOME="$TMPDIR"
        for host in sshca sshca.orch.ue1.snooguts.net ca; do
          ssh -G -F ${frameworkHomeFiles.".ssh/config".source} "$host" > effective-config
          grep -Fx 'hostname sshca.orch.ue1.snooguts.net' effective-config
          grep -Fx 'forwardagent yes' effective-config
          grep -Fx 'stricthostkeychecking false' effective-config
          grep -Fx 'userknownhostsfile /dev/null' effective-config

          ssh -G -F ${razerHomeFiles.".ssh/config".source} "$host" > effective-config
          grep -Fx 'forwardagent no' effective-config
          grep -Fx 'stricthostkeychecking ask' effective-config
        done
        ssh -G -F ${frameworkHomeFiles.".ssh/config".source} unrelated.example > effective-config
        grep -Fx 'forwardagent no' effective-config
        grep -Fx 'stricthostkeychecking ask' effective-config
        touch "$out"
      '';

  opencode-llmp-oauth =
    pkgs.runCommand "opencode-llmp-oauth-check"
      {
        nativeBuildInputs = [ pkgs.nodejs_24 ];
      }
      ''
        node ${./packages/tests/opencode-llmp-oauth.mjs} ${llmPlatformPlugin}
        touch "$out"
      '';

  opencode-headroom-v2 =
    pkgs.runCommand "opencode-headroom-v2-check"
      {
        nativeBuildInputs = [ pkgs.python3 ];
      }
      ''
        export SSL_CERT_FILE='${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt'
        ${pkgs.python3.interpreter} ${./packages/tests/opencode-headroom-v2.py} \
          --opencode ${lib.getExe retainedOpencode.unwrapped} \
          --headroom ${lib.getExe headroomPackage} \
          --plugin ${./dotfiles/opencode/plugins/headroom} \
          --catalog-plugin ${llmPlatformPlugin} \
          --superpowers ${inputs.superpowers} \
          --learning-skills ${learningSkills}
        touch "$out"
      '';

  opencode-rtk =
    pkgs.runCommand "opencode-rtk-check"
      {
        nativeBuildInputs = [ pkgs.nodejs_24 ];
      }
      ''
        ${lib.getExe pkgs.nodejs_24} ${./tests/opencode/rtk-plugin.test.mjs} \
          ${./dotfiles/opencode/plugins/rtk} \
          ${lib.getExe pkgs.rtk}
        touch "$out"
      '';

  opencode-toolchain =
    pkgs.runCommand "opencode-toolchain-check"
      {
        nativeBuildInputs = razerHome.programs.opencode.extraPackages ++ [ pkgs.python3 ];
      }
      ''
        export HOME="$TMPDIR"
        ${pkgs.python3.interpreter} ${./tests/opencode/toolchain.py} \
          ${pkgs.writeText "opencode-settings.json" (builtins.toJSON razerHome.programs.opencode.settings)} \
          "$TMPDIR/opencode-fixtures"
        touch "$out"
      '';

  openspec-agent-files = pkgs.runCommand "openspec-agent-files-check" { } ''
    ${pkgs.python3.interpreter} ${./packages/tests/openspec-agent-files.py} \
      ${pkgs.writeText "openspec-agent-sources.json" (
        builtins.toJSON (
          map (files: lib.mapAttrs (_: file: toString file.source) (openspecFiles files)) [
            razerHomeFiles
          ]
        )
      )}
    ${lib.getExe pkgs.openspec} --version
    touch "$out"
  '';

  headroom-cli =
    assert builtins.length frameworkHeadroom == 1 && builtins.length razerHeadroom == 1;
    assert lib.hasInfix "127.0.0.1:8790" (builtins.toJSON razerHome.local.opencode.extraSettings);
    # Wrappers may carry host-specific gateway allowlists; only the underlying
    # application/dependency closure must be identical across these hosts.
    assert toString headroomPackage.unwrapped == toString razerHeadroomPackage.unwrapped;
    pkgs.runCommand "headroom-cli-check"
      {
        nativeBuildInputs = [
          headroomPackage
          headroomFakeOpencode
          pkgs.gnugrep
        ];
      }
      ''
              ${pkgs.python3.interpreter} ${./packages/tests/headroom-opencode-launcher.py} \
                ${./packages/headroom-opencode-v2.py} -v
              ${pkgs.python3.interpreter} ${./packages/tests/headroom-output-shaping-proxy.py} \
                --headroom ${lib.getExe headroomPackage}
              headroom --version | grep -Fq -- '${headroomPackage.version}'
              ${lib.getExe razerHeadroomPackage} --version | grep -Fq -- '${razerHeadroomPackage.version}'
              headroom sg --version
              headroom diff --version
              headroom loc --version

              export HOME="$TMPDIR/home"
              export XDG_CONFIG_HOME="$HOME/.config"
              export XDG_RUNTIME_DIR="$TMPDIR/runtime"
              export HEADROOM_TEST_CONFIG_CAPTURE="$TMPDIR/opencode-config-path"
              export HEADROOM_TEST_PORT=48787
              export HEADROOM_TEST_EXPECT_SERENA=1
              mkdir -p "$XDG_CONFIG_HOME/opencode" "$XDG_RUNTIME_DIR"
              ln -s '${headroomManagedOpencodeConfig}' "$XDG_CONFIG_HOME/opencode/opencode.json"

              headroom wrap opencode \
                --port 48787 \
                --no-proxy

              test -s "$HEADROOM_TEST_CONFIG_CAPTURE"
              session_config="$(${pkgs.coreutils}/bin/cat "$HEADROOM_TEST_CONFIG_CAPTURE")"
              test ! -e "$session_config"
              test -L "$XDG_CONFIG_HOME/opencode/opencode.json"
              ${pkgs.diffutils}/bin/cmp \
                '${headroomManagedOpencodeConfig}' \
                "$XDG_CONFIG_HOME/opencode/opencode.json"

              rm "$HEADROOM_TEST_CONFIG_CAPTURE"
          export HEADROOM_TEST_PORT=48788
          export HEADROOM_TEST_EXPECT_SERENA=0
          export HEADROOM_TEST_EXPECT_PROXY_FEATURES=1
          export HEADROOM_OFFLINE=1
              export HEADROOM_TELEMETRY=off
              export SSL_CERT_FILE='${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt'
              headroom wrap opencode \
                --port "$HEADROOM_TEST_PORT" \
                --no-serena

              test -s "$HEADROOM_TEST_CONFIG_CAPTURE"
              proxy_session_config="$(${pkgs.coreutils}/bin/cat "$HEADROOM_TEST_CONFIG_CAPTURE")"
              test ! -e "$proxy_session_config"
              test -L "$XDG_CONFIG_HOME/opencode/opencode.json"
              ${pkgs.diffutils}/bin/cmp \
                '${headroomManagedOpencodeConfig}' \
                "$XDG_CONFIG_HOME/opencode/opencode.json"
              export HEADROOM_TEST_PORT=8790
        export HEADROOM_TEST_EXPECT_PROXY_FEATURES=0
        headroom wrap opencode --no-proxy --no-serena

        export HEADROOM_TEST_PORT=48789
        ${headroomFixedPortPackage}/bin/headroom wrap opencode --no-proxy --no-serena
        test ! -e "$(${pkgs.coreutils}/bin/cat "$HEADROOM_TEST_CONFIG_CAPTURE")"
        touch "$out"
      '';

  check-source-invalidation =
    assert import ./tests/check-sources.nix {
      inherit lib pkgs;
      sourcesForRoot = root: import ./checks/sources.nix { inherit lib root; };
    };
    pkgs.runCommand "check-source-invalidation" { } ''
      touch "$out"
    '';

  nix-format =
    pkgs.runCommand "nix-format-check"
      {
        nativeBuildInputs = [
          pkgs.findutils
          pkgs.nixfmt
        ];
      }
      ''
        find "${checkSources.nix-format}" -type f -name '*.nix' -print0 \
          | xargs -0 -r nixfmt --check
        touch "$out"
      '';

  lua-format =
    pkgs.runCommand "lua-format-check"
      {
        nativeBuildInputs = [
          pkgs.findutils
          pkgs.stylua
        ];
      }
      ''
        find "${checkSources.lua-format}" -type f -name '*.lua' -print0 \
          | xargs -0 -r stylua --check \
              --config-path "${checkSources.lua-format}/dotfiles/nvim/.stylua.toml"
        touch "$out"
      '';

  nvim-regressions =
    pkgs.runCommand "nvim-regressions"
      {
        nativeBuildInputs = [
          pkgs.neovim
          pkgs.fzf
          pkgs.ripgrep
        ];
      }
      ''
        export HOME="$TMPDIR"
        cd "${checkSources.nvim-regressions}"
        nvim --headless -u NONE -i NONE --noplugin -l tests/nvim/conform-json.lua
        nvim --headless -u NONE -i NONE --noplugin -l tests/nvim/snacks-dashboard.lua
        nvim --headless -u NONE -i NONE --noplugin -l tests/nvim/no-agent.lua
        nvim --headless -u NONE -i NONE --noplugin \
          --cmd 'set rtp^=${pkgs.vimPlugins.baleia-nvim},${pkgs.vimPlugins.fzf-lua}' -l tests/nvim/scrollback.lua
        touch "$out"
      '';

  shell-syntax =
    pkgs.runCommand "shell-syntax-check"
      {
        nativeBuildInputs = [
          pkgs.bash
          pkgs.findutils
        ];
      }
      ''
        while IFS= read -r -d "" script; do
          bash -n "$script"
        done < <(find "${checkSources.shell-syntax}" -type f -name '*.sh' -print0)
        touch "$out"
      '';

  justfile-contract =
    pkgs.runCommand "justfile-contract"
      {
        nativeBuildInputs = [
          pkgs.bash
          pkgs.just
        ];
      }
      ''
        bash "${checkSources.justfile-contract}/tests/justfile-contract.sh" "${checkSources.justfile-contract}"
        touch "$out"
      '';
}
// import ./checks {
  inherit
    lib
    pkgs
    homeConfigurations
    razerHome
    inputs
    checkSources
    ;
}
// lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
  orbit-secret-path-contract =
    assert orbitSecretPathContract;
    pkgs.runCommand "orbit-secret-path-contract" { } ''
      touch "$out"
    '';

  snoocert-trust =
    let
      recordingTrust = pkgs.writeShellScript "record-snoocert-trust-call" ''
        printf '%s\n' "$@" > "$SNOOCERT_TRUST_CALL"
        printf '%s\n' "$PATH" > "$SNOOCERT_TRUST_PATH"
      '';
      failingTrust = pkgs.writeShellScript "fail-snoocert-trust-call" ''
        exit 23
      '';
    in
    pkgs.runCommand "snoocert-trust-check" { } ''
      printf '%s\n' 'certificate fixture' > "$TMPDIR/certificate.pem"

      SNOOCERT_TRUST_CALL="$TMPDIR/trust-call" \
        SNOOCERT_TRUST_PATH="$TMPDIR/trust-path" \
        ${lib.escapeShellArg snoocertScript} \
        ${lib.escapeShellArg recordingTrust} \
        "$TMPDIR/certificate.pem"

      printf 'anchor\n%s\n' "$TMPDIR/certificate.pem" > "$TMPDIR/expected-trust-call"
      if ! cmp -s "$TMPDIR/expected-trust-call" "$TMPDIR/trust-call"; then
        echo "Snoocert did not pass the certificate to the configured trust command" >&2
        exit 1
      fi

      case "$(cat "$TMPDIR/trust-path")" in
        /usr/bin:/bin:*) ;;
        *)
          echo "Snoocert did not expose CachyOS trust utilities through PATH" >&2
          exit 1
          ;;
      esac

      if ${lib.escapeShellArg snoocertScript} \
        ${lib.escapeShellArg failingTrust} \
        "$TMPDIR/certificate.pem"
      then
        echo "Snoocert did not propagate a trust-command failure" >&2
        exit 1
      fi

      touch "$out"
    '';

  waybar-audio-actions =
    let
      audioClick = lib.escapeShellArg waybarAudio.on-click;
      muteClick = lib.escapeShellArg waybarAudio.on-click-right;
    in
    pkgs.runCommand "waybar-audio-actions-check"
      {
        nativeBuildInputs = [ pkgs.gnugrep ];
      }
      ''
        grep -Fq -- ${lib.escapeShellArg (lib.getExe pkgs.mixxc)} ${audioClick}
        grep -Fq -- ${lib.escapeShellArg "${pkgs.mixxc}/bin/.mixxc-wrapped"} ${audioClick}
        grep -Fq -- 'waybar-mixxc.pid' ${audioClick}
        grep -Fq -- 'kill "$running_pid"' ${audioClick}

        for argument in \
          '--width 360' \
          '--anchor top' \
          '--anchor right' \
          '--margin 48' \
          '--margin 8' \
          '--master' \
          '--icon' \
          '--per-process' \
          '--max-volume 150' \
          '--close 250'
        do
          grep -Fq -- "$argument" ${audioClick}
        done

        grep -Fq -- \
          ${lib.escapeShellArg "${lib.getExe' pkgs.wireplumber "wpctl"} set-mute @DEFAULT_AUDIO_SINK@ toggle"} \
          ${muteClick}
        test ${lib.escapeShellArg (toString waybarAudio."scroll-step")} -eq 5
        touch "$out"
      '';
}

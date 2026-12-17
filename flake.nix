{
  description = "Nixos config flake";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nix-upstream.url = "github:NixOS/nix/master";

    # Reviewed migration fork: /reddit and required inference-only Headroom routing.
    pi-reddit-provider = {
      url = "git+ssh://git@github.snooguts.net/adriel-velazquez/pi-reddit-llmplatform-provider.git?ref=main";
      flake = false;
    };

    # Fleet Orbit/Desktop NixOS-supporting snapshot, scoped to the Framework system-manager
    # configuration through a two-package overlay. See TODO.md.
    nixpkgs-fleet.url = "github:AdrielVelazquez/nixpkgs/fleet_orbit_1-55_1-59";

    # nixpkgs-nvidia.url = "github:NixOS/nixpkgs/master";

    tuios.url = "github:Gaurav-Gosain/tuios";

    # Ghostty Lantern cursor shader, pinned by flake.lock. Not a flake.
    ghostty-lantern-cursor = {
      url = "github:AlexArrufat/ghostty-lantern-cursor";
      flake = false;
    };

    # Lantern cursor shader for kitty. Local path until the repo is pushed: see TODO.md.
    kitty-lantern-cursor = {
      url = "path:/home/adriel/src/kitty-lantern-cursor";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    lig = {
      url = "github:KevenGoncalves/lig";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    superpowers = {
      url = "github:obra/superpowers";
      flake = false;
    };

    compound-engineering = {
      url = "git+https://github.com/EveryInc/compound-engineering-plugin.git";
      flake = false;
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    reddit = {
      url = "git+ssh://git@github.snooguts.net/reddit/reddit-nix.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    system-manager = {
      url = "github:numtide/system-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-system-graphics = {
      url = "github:soupglasses/nix-system-graphics";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    zen-group-tabs = {
      url = "git+ssh://git@github.com/AdrielVelazquez/zen-group-tabs.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    niri = {
      url = "github:niri-wm/niri";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    noctalia = {
      url = "github:noctalia-dev/noctalia";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # ZMK firmware builders for keyboards/corne (Nix-built, flashed via UF2).
    zmk-nix = {
      url = "github:lilyinstarlight/zmk-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{
      nixpkgs,
      home-manager,
      system-manager,
      ...
    }:
    let
      system = "x86_64-linux";
      lib = nixpkgs.lib;
      pkgs = nixpkgs.legacyPackages.${system};
      specialArgs = { inherit inputs; };
      niriPackage = inputs.niri.packages.${system}.niri;

      homeManagerIntegration = {
        home-manager = {
          useGlobalPkgs = true;
          useUserPackages = true;
          extraSpecialArgs = specialArgs;
          sharedModules = [ inputs.sops-nix.homeManagerModules.sops ];
          backupFileExtension = "hm-backup";
        };
      };

      redditOverlayModule = {
        nixpkgs.overlays = [
          inputs.reddit.overlay
          (import ./overlays/reddit-private-go-modules.nix { reddit = inputs.reddit; })
        ];
      };

      fleetPackages = import inputs.nixpkgs-fleet {
        inherit system;
        config.allowUnfree = true;
      };
      fleetOverlay = _final: _prev: {
        inherit (fleetPackages) fleet-desktop fleet-orbit;
      };

      corneFirmware = pkgs.callPackage ./keyboards/corne {
        inherit (inputs.zmk-nix.legacyPackages.${system}) buildSplitKeyboard;
      };

      nixosConfigurations = {
        razer14 = nixpkgs.lib.nixosSystem {
          inherit system specialArgs;
          modules = [
            ./modules/profiles/laptop.nix
            inputs.sops-nix.nixosModules.sops
            inputs.home-manager.nixosModules.home-manager
            homeManagerIntegration
            ./hosts/razer14/configuration.nix
            { home-manager.users.adriel = import ./users/adriel; }
          ];
        };
        framework-work = nixpkgs.lib.nixosSystem {
          inherit system specialArgs;
          modules = [
            ./modules/profiles/laptop.nix
            inputs.sops-nix.nixosModules.sops
            inputs.home-manager.nixosModules.home-manager
            homeManagerIntegration
            redditOverlayModule
            ./hosts/framework-work/configuration.nix
            { home-manager.users.adriel = import ./users/adriel-work; }
          ];
        };
      };

      homeConfigurations = {
        cachyos-framework13 = home-manager.lib.homeManagerConfiguration {
          pkgs = import nixpkgs {
            inherit system;
            config.allowUnfree = true;
          };
          extraSpecialArgs = specialArgs;
          modules = [
            inputs.sops-nix.homeManagerModules.sops
            redditOverlayModule
            ./users/adriel-cachyos
            inputs.lig.homeModules.default
            {
              programs.lig = {
                enable = true;
                enableZshIntegration = true;
                settings.behavior.history = false; # leave Ctrl+R to fzf
              };
            }
          ];
        };
      };

      frameworkBaseModules = [
        inputs.nix-system-graphics.systemModules.default
        inputs.sops-nix.nixosModules.sops
        ./modules/shared/nix-cache-settings.nix
        (
          { pkgs, ... }:
          {
            config = {
              _module.args = { inherit niriPackage; };
              nixpkgs.hostPlatform = system;
              nix.package = inputs.nix-upstream.packages.${system}.nix;
              system-manager.allowAnyDistro = true;
              system-graphics = {
                enable = true;
                package = pkgs.mesa;
                package32 = pkgs.pkgsi686Linux.mesa;
              };
            };
          }
        )
      ];

      systemConfigs = {
        cachyos-framework13 = system-manager.lib.makeSystemConfig {
          overlays = [ fleetOverlay ];
          modules = frameworkBaseModules ++ [
            ./hosts/cachyos-framework13-system-manager/configuration.nix
          ];
        };
      };
    in
    {
      inherit nixosConfigurations homeConfigurations systemConfigs;

      apps.${system}.system-manager = {
        type = "app";
        program = "${system-manager.packages.${system}.default}/bin/system-manager";
        meta.description = "Manage the host system with system-manager";
      };

      formatter.${system} = pkgs.nixfmt-tree;

      packages.${system} = {
        nix-upstream = inputs.nix-upstream.packages.${system}.nix;
        corne-firmware = corneFirmware;
        corne-flash = inputs.zmk-nix.packages.${system}.flash.override { firmware = corneFirmware; };
      };

      checks.${system} = import ./checks.nix {
        inherit
          inputs
          lib
          pkgs
          system
          nixosConfigurations
          homeConfigurations
          systemConfigs
          ;
        src = ./.;
      };
    };
}

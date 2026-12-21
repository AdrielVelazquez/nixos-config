# ~/.nixos/justfile
# Common commands for managing NixOS configuration
# Run `just --list` to see all available commands

# Block sleep/suspend/idle while long-running rebuild & maintenance tasks run.
# Prefix any recipe body that does a rebuild, GC, update, or activation with
# `{{inhibit}}` so closing the lid mid-`just switch` doesn't kill the build.
inhibit := 'systemd-inhibit --why="Running just task for nixos" --who=just --mode=block'

# Hold the `performance` power profile during builds/switches when
# power-profiles-daemon allows it; fall back transparently otherwise.
perf := "sh -c 'if command -v powerprofilesctl >/dev/null 2>&1 && powerprofilesctl launch -p performance -r \"Building NixOS configuration\" -- true >/dev/null 2>&1; then exec powerprofilesctl launch -p performance -r \"Building NixOS configuration\" -- \"$@\"; else exec \"$@\"; fi' _"

# Default recipe - show help
default:
    @just --list

# ============================================================================
# Formatting & Linting
# ============================================================================

# Format Nix and Lua files (keeps nixfmt fast; runs stylua from nixpkgs)
fmt:
    find . -name "*.nix" -not -path "./result/*" -print0 | xargs -0 nixfmt
    find . -name "*.lua" -not -path "./result/*" -print0 | xargs -0 nix run nixpkgs#stylua --

# Evaluate all current-system flake checks without building them
check:
    nix flake check --no-build

# Build the inexpensive Linux checks used during Framework config iteration
check-fast:
    {{inhibit}} nix build --no-link \
      .#checks.x86_64-linux.configuration-contract \
      .#checks.x86_64-linux.nix-format \
      .#checks.x86_64-linux.shell-syntax \
      .#checks.x86_64-linux.justfile-contract \
      .#checks.x86_64-linux.orbit-secret-path-contract \
      .#checks.x86_64-linux.snoocert-trust \
      .#checks.x86_64-linux.waybar-audio-actions

# Build the Pi checks (real Pi against scripted providers): all of them, or the named ones (`just check-pi ui-opencode lsp`)
check-pi *names:
    #!/usr/bin/env bash
    set -euo pipefail
    names={{quote(names)}}
    if [ -n "$names" ]; then
      targets=""
      for name in $names; do targets="$targets .#checks.x86_64-linux.pi-$name"; done
    else
      targets=$(nix eval --raw .#checks.x86_64-linux --apply 'checks: builtins.concatStringsSep " " (map (name: ".#checks.x86_64-linux." + name) (builtins.filter (name: builtins.substring 0 3 name == "pi-") (builtins.attrNames checks)))')
    fi
    {{inhibit}} nix build --keep-going --max-jobs 3 --no-link --print-build-logs $targets

# Render Pi's real interface for a scripted session; the text, ANSI and PNG captures are linked at OUT
pi-preview out="/tmp/pi-ui":
    nix build .#checks.x86_64-linux.pi-ui-opencode --out-link {{quote(out)}}
    @echo "captures in {{out}}"

# Measure Pi: what each extension costs to start (CPU, memory) and what a long transcript costs per frame; extra args go to startup.py (`just pi-perf --runs 3 --only pi-lsp`)
pi-perf *args:
    #!/usr/bin/env bash
    set -euo pipefail
    pi=$(nix eval --raw .#homeConfigurations.cachyos-framework13.pkgs.pi-coding-agent.outPath)
    export PI_TEST_PACKAGE_DIR="$pi/lib/node_modules/pi-monorepo"
    nix shell nixpkgs#nodejs_24 -c node tests/pi/perf/render.mjs
    python3 tests/pi/perf/startup.py {{args}}

# Build all current-system flake checks
check-build:
    {{inhibit}} nix flake check --print-build-logs

# Show flake info
info:
    nix flake show

# ============================================================================
# Bootstrap (Fresh Install)
# ============================================================================

# Bootstrap NixOS from a fresh install (enables flakes automatically)
# Usage: just bootstrap razer14
# Available host: razer14
bootstrap hostname:
    {{inhibit}} sudo nix --extra-experimental-features 'nix-command flakes' run nixpkgs#nixos-rebuild -- switch --flake .#{{hostname}}

# Bootstrap and show what would be built (dry-run)
bootstrap-dry hostname:
    {{inhibit}} nix --extra-experimental-features 'nix-command flakes' run nixpkgs#nixos-rebuild -- dry-build --flake .#{{hostname}}

# Bootstrap Home Manager on non-NixOS systems (e.g., CachyOS, Ubuntu)
# Usage: just bootstrap-home cachyos-framework13
bootstrap-home config:
    {{inhibit}} nix --extra-experimental-features 'nix-command flakes' run .#homeConfigurations.{{config}}.activationPackage

# List available NixOS hosts
list-hosts:
    @echo "Available NixOS hosts:"
    @nix --extra-experimental-features 'nix-command flakes' flake show --json 2>/dev/null | jq -r '.nixosConfigurations | keys[]' 2>/dev/null || echo "  razer14"

# List available Home Manager configs
list-homes:
    @echo "Available Home Manager configurations:"
    @nix --extra-experimental-features 'nix-command flakes' flake show --json 2>/dev/null | jq -r '.homeConfigurations | keys[]' 2>/dev/null || echo "  cachyos-framework13"

# ============================================================================
# NixOS System Commands
# ============================================================================

# Note: no `--show-trace` in the hot path -- it measurably slows eval and
# balloons daemon memory. Use `just switch-trace <host>` when a build is
# actually failing and you need the full trace.

# Rebuild and switch to the Razer NixOS configuration
switch hostname:
    {{perf}} {{inhibit}} sudo nixos-rebuild switch --flake .#{{hostname}}

# Same as `just switch` but with `--show-trace` for debugging eval errors.
switch-trace hostname:
    {{perf}} {{inhibit}} sudo nixos-rebuild switch --flake .#{{hostname}} --show-trace

# Build NixOS configuration without switching
# See `just switch` for available hosts
build hostname:
    {{perf}} {{inhibit}} nixos-rebuild build --flake .#{{hostname}}

# Test NixOS configuration (switch temporarily, reverts on reboot)
# See `just switch` for available hosts
test hostname:
    {{perf}} {{inhibit}} sudo nixos-rebuild test --flake .#{{hostname}}

# Dry-run build to see what would change
# See `just switch` for available hosts
dry-run hostname:
    {{inhibit}} nixos-rebuild dry-build --flake .#{{hostname}}

# Rollback to previous NixOS generation (no internet required)
rollback:
    sudo nixos-rebuild switch --rollback

# Switch to a specific generation number
switch-generation gen:
    sudo nix-env --switch-generation {{gen}} --profile /nix/var/nix/profiles/system
    sudo /nix/var/nix/profiles/system/bin/switch-to-configuration switch

# ============================================================================
# Home Manager Commands
# ============================================================================

# Use `home-activate-cachyos` when an inhibit wrapper is desirable.
# Switch Home Manager configuration (requires home-manager installed)
home-switch config:
    {{perf}} home-manager switch --flake .#{{config}}

# Build Home Manager configuration (requires home-manager installed)
home-build config:
    {{perf}} home-manager build --flake .#{{config}}

# Activate Home Manager via nix run (for non-NixOS systems without home-manager CLI)
home-activate config:
    {{perf}} {{inhibit}} nix run .#homeConfigurations.{{config}}.activationPackage

# Activate cachyos-framework13 home config (convenience alias)
home-activate-cachyos:
    {{perf}} {{inhibit}} nix --extra-experimental-features 'nix-command flakes' run .#homeConfigurations.cachyos-framework13.activationPackage --show-trace

# ============================================================================
# System Manager Commands (Non-NixOS Linux)
# ============================================================================

# Install native PAM/D-Bus prerequisites for Framework (explicit host mutation)
bootstrap-cachyos-prereqs:
    sudo /usr/bin/pacman -S --needed greetd greetd-tuigreet hyprlock bolt
    sudo /usr/bin/systemctl disable --now sddm.service || true
    sudo /usr/bin/systemctl set-default graphical.target

# Remove the native Fleet package before the first Nix-managed Orbit activation.
migrate-cachyos-orbit:
    #!/usr/bin/env bash
    set -euo pipefail

    package=fleet-osquery
    if ! /usr/bin/pacman -Q "$package" >/dev/null 2>&1; then
        echo "Native Fleet package '$package' is already absent; no migration is needed."
        exit 0
    fi

    sudo /usr/bin/systemctl stop orbit.service 2>/dev/null || true
    sudo /usr/bin/pacman -R "$package"
    sudo /usr/bin/systemctl daemon-reload

# Evaluate a system-manager configuration without building or activating it
system-manager-eval config:
    nix eval '.#systemConfigs.{{config}}.drvPath'

# Build a system-manager configuration without activating it
system-manager-build config:
    {{perf}} {{inhibit}} nix build '.#systemConfigs.{{config}}' --no-link

# Activate system-manager configuration
# Available config: cachyos-framework13
system-manager-switch config:
    {{perf}} {{inhibit}} sudo /nix/var/nix/profiles/default/bin/nix --extra-experimental-features 'nix-command flakes' run '.#system-manager' -- switch --flake '.#{{config}}' --nix-option show-trace true

# Bootstrap CachyOS Framework 13 from scratch (system-manager + home-manager)
bootstrap-cachyos: bootstrap-cachyos-prereqs
    {{inhibit}} sudo /nix/var/nix/profiles/default/bin/nix --extra-experimental-features 'nix-command flakes' run '.#system-manager' -- switch --flake '.#cachyos-framework13' --nix-option show-trace true
    {{inhibit}} nix --extra-experimental-features 'nix-command flakes' run .#homeConfigurations.cachyos-framework13.activationPackage

# ============================================================================
# Maintenance
# ============================================================================

# Update all flake inputs
[script("bash")]
update:
    set +x
    set -euo pipefail
    if [[ -n ${GITHUB_TOKEN_CMD:-} ]]; then
      if ! token=$(sh -c "$GITHUB_TOKEN_CMD" 2>/dev/null) || [[ ! $token =~ ^[a-zA-Z0-9_]+$ ]]; then
        printf 'just update: GITHUB_TOKEN_CMD did not supply a valid GitHub token. Check the SOPS secret.\n' >&2
        exit 1
      fi
      export NIX_CONFIG="${NIX_CONFIG:+$NIX_CONFIG$'\n'}extra-access-tokens = github.com=$token"
      unset token
    fi
    exec {{inhibit}} nix flake update

# Update a specific input
update-input input:
    {{inhibit}} nix flake update {{input}}

# Garbage collect old generations (both user and system profiles)
gc:
    {{inhibit}} nix-collect-garbage -d
    {{inhibit}} sudo /nix/var/nix/profiles/default/bin/nix-collect-garbage -d

# Garbage collect generations older than N days (both user and system)
gc-older days="7":
    {{inhibit}} nix-collect-garbage --delete-older-than {{days}}d
    {{inhibit}} sudo /nix/var/nix/profiles/default/bin/nix-collect-garbage --delete-older-than {{days}}d

# Optimize nix store (deduplicates identical files)
optimize:
    {{inhibit}} sudo /nix/var/nix/profiles/default/bin/nix-store --optimise

# Full cleanup: gc + optimize
clean: gc optimize

# List all system generations
generations:
    sudo nix-env --list-generations --profile /nix/var/nix/profiles/system

# ============================================================================
# Corne Keyboard (ZMK firmware via zmk-nix)
# ============================================================================

# Build Corne firmware for both halves without flashing
corne-build:
    {{inhibit}} nix build .#corne-firmware --print-build-logs --no-link --print-out-paths

# Flash Corne halves: `just corne-flash` (both, right then left), or `just corne-flash left` for one half
corne-flash *parts='right left':
    nix run .#corne-flash -- {{parts}}

# Build then flash both halves: `just corne-update`, or `just corne-update left` for one half
corne-update *parts='right left': corne-build
    just corne-flash {{parts}}


# ============================================================================
# Diff & Debug
# ============================================================================

# Show diff between current and new configuration
diff hostname:
    {{perf}} {{inhibit}} nixos-rebuild build --flake .#{{hostname}} && nvd diff /run/current-system result

# Show flake inputs
inputs:
    nix flake metadata --json | jq '.locks.nodes | keys[]' -r

# Evaluate a specific attribute (for debugging)
eval attr:
    nix eval .#{{attr}}

# REPL with flake loaded
repl:
    nix repl .

# Stop the shared Headroom proxy for Pi; the next Pi session starts a fresh one.
# Refuses while Pi sessions use it. Pass `--force` to stop anyway, `--dry-run` to preview.
headroom-pi-restart *args:
    python3 scripts/headroom-pi-restart.py {{args}}

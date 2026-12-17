# users/adriel/default.nix
#
# Personal `adriel` user, razer14 flavor. Adds niri config tied to the
# razer14 hybrid GPU layout. The reusable bits live in ./common.nix.
{ pkgs, lib, ... }:

let
  # sops-nix fails to install every secret when a declared key is missing from the file, so Pi's
  # OpenCode key is wired only once it exists there.
  hasOpencodeKey = lib.any (line: lib.hasPrefix "opencodego_api_key:" line) (
    lib.splitString "\n" (builtins.readFile ../../secrets/secrets-enc.yaml)
  );

  llamaCpp = pkgs.llama-cpp.override { cudaSupport = true; };

  # Serves the model that dotfiles/opencode/opencode.json's `llama-cpp` provider
  # expects on 127.0.0.1:8080. GPU layer and MoE expert placement are left unset
  # so llama-server's default --fit sizes them to the free VRAM; set
  # LLAMA_N_CPU_MOE (or pass --n-gpu-layers) to take over. Extra arguments pass
  # through to llama-server.
  llamaServe = pkgs.writeShellApplication {
    name = "llama-serve";
    runtimeInputs = [ llamaCpp ];
    text = ''
      model="''${LLAMA_MODEL:-HauhauCS/Qwen3.6-35B-A3B-Uncensored-HauhauCS-Aggressive:Q4_K_M}"
      placement=()
      if [ -n "''${LLAMA_N_CPU_MOE:-}" ]; then
        placement=(--n-gpu-layers 99 --n-cpu-moe "$LLAMA_N_CPU_MOE")
      fi
      exec llama-server \
        --hf-repo "$model" \
        --alias "$model" \
        --host 127.0.0.1 \
        --port "''${LLAMA_PORT:-8080}" \
        --ctx-size "''${LLAMA_CTX:-124000}" \
        --jinja \
        --chat-template-file ${../../llama-templates/qwen3-opencode.jinja} \
        --flash-attn on \
        "''${placement[@]}" \
        "$@"
    '';
  };
in
{
  imports = [
    ./common.nix
    ../../modules/home-manager/opencode-go.nix
    ../../modules/home-manager/opencode-work.nix
  ];

  local.niri = {
    enable = true;
    appleStudioDisplay.enable = true;
    renderDevice = "/dev/dri/by-path/pci-0000:c5:00.0-render";
    ignoreDrmDevice = "/dev/dri/by-path/pci-0000:c4:00.0-card";
    brightnessDevice = "amdgpu_bl1";
    dgpuPciPath = "/sys/bus/pci/devices/0000:c4:00.0";
    services.internalDisplayAutoOff = {
      enable = true;
      output = "eDP-1";
      ignoredOutputDescriptions = [ "Unknown Unknown Unknown" ];
    };
  };
  home.packages = [
    llamaCpp
    llamaServe
  ];
  wayland.windowManager.niri.settings._children = [
    {
      output = {
        _args = [ "Apple Computer Inc StudioDisplay 0x92E55162" ];
        scale = 1.5;
        transform = "normal";
      };
    }
    {
      output = {
        _args = [ "DP-8" ];
        off = { };
        transform = "normal";
      };
    }
    {
      output = {
        _args = [ "LG Electronics LG HDR 4K 0x00017E3D" ];
        scale = 1.0;
        transform = "normal";
      };
    }
    {
      output = {
        _args = [ "LG Electronics LG HDR 4K 0x0002C15B" ];
        scale = 1.0;
        transform = "normal";
      };
    }
    {
      output = {
        _args = [ "Unknown Unknown Unknown" ];
        off = { };
        transform = "normal";
      };
    }
    {
      output = {
        _args = [ "eDP-1" ];
        scale = 1.1;
        transform = "normal";
      };
    }
  ];
  local.zoom.enable = true;
  local.noctalia.enable = false;
  local.sops.ageKeyFile = "/home/adriel/.config/sops/age/keys.txt";

  local.opencode = {
    go = {
      enable = true;
      # Cheap default session model; the per-agent routing below keeps the
      # stronger build and plan models.
      defaultModel = "opencode-go/glm-5.3-flash";
    };
    routing.agents = {
      # Compaction stays unrouted so it can reuse the session's warm prompt cache.
      plan = "opencode-go/mimo-v2.6-pro";
      build = "opencode-go/claude-haiku-5-5#high";
      scout = "opencode-go/glm-5.3-flash#low";
      explore = "opencode/deepseek-v4.1-flash-free#low";
      title = "opencode/deepseek-v4.1-flash-free#low";
    };
  };

  # Pi uses OpenCode Go only. Its sign-in comes from the SOPS secret `opencodego_api_key` (see local.pi.apiKeys
  # below); `/login` still works as a fallback. OpenCode Zen is not configured: its free models are refused for
  # any client but OpenCode ("free tier can only be used from within opencode"). Go's own free models are a
  # separate case: subq-savant-1.4-free answers from Pi (verified live 2026-12-16), while beam-contributor and
  # iceman-contributor-free are refused by the workspace privacy setting (training endpoints off). Kimi K2.7
  # Code, GLM-5.2 and Beam Free left the Go plan in December 2026 and return 400; their replacements below were
  # each verified live. GLM-5.3-Flash and Kimi K3.1 Pro accept low/high/max; MiMo V2.6 has no variants.
  # The `pi-razer` check verifies every selector against Pi's catalog.
  local.pi.modelRoles = {
    enable = true;
    roles = {
      default = "opencode-go/kimi-k3.1-pro:low";
      # Kimi K3.1 Pro for the strong roles: Qwen4 Max burned through its $15 Go cap in one
      # planning session, and plan/slow no longer need a second family. Kimi takes :max.
      plan = "opencode-go/kimi-k3.1-pro:high";
      slow = "opencode-go/kimi-k3.1-pro:max";
      smol = "opencode-go/glm-5.3-flash:low";
      commit = "@smol";
      widget = "@smol";
      # Free for a limited time (see TODO.md); the flash fallback covers its retirement.
      tiny = "opencode-go/subq-savant-1.4-free:low";
      memory = "@tiny";
      task = "opencode-go/kimi-k3.1-pro:low";
      # A second model family from the default gives /advisor an independent review.
      advisor = "opencode-go/glm-5.3:high";
      # Kimi accepts images.
      vision = "opencode-go/kimi-k3.1-pro:low";
    };
    taskAgents = {
      build = "opencode-go/kimi-k3.1-pro:low";
      scout = "opencode-go/glm-5.3-flash:low";
      explore = "opencode-go/mimo-v2.6-flash:off";
      reviewer = "opencode-go/glm-5.3:high";
    };
    # Go limits are a dollar cap per model, so each role has a model with its own cap to move to.
    # Pi falls back on rate limits, quota, overload and context overflow, never on authentication
    # errors, and agents (build, scout, explore, title) are fixed and never fall back.
    modelFallback = true;
    fallbackChains =
      let
        mimoPro = "opencode-go/mimo-v2.6-pro";
        flash = [ "opencode-go/glm-5.3-flash:low" ];
        mimo = [ "opencode-go/mimo-v2.6-flash:off" ];
      in
      {
        default = [ mimoPro ];
        plan = [ mimoPro ];
        slow = [ mimoPro ];
        advisor = [ mimoPro ];
        smol = mimo;
        commit = mimo;
        widget = mimo;
        tiny = flash;
        memory = flash;
        # GLM-5.3-Flash takes images; MiMo V2.6 Pro does too, but flash is the cheaper hop.
        vision = flash;
      };
  };
  # Headroom routes this built-in provider through the session's proxy.
  local.headroom.pi.providers.opencode-go.enable = true;
  local.pi.apiKeys = lib.optionalAttrs hasOpencodeKey {
    opencode-go = "opencodego_api_key";
  };

  local.zen-browser = {
    aggressiveGpuAcceleration = true;
    forceIntegratedGpu = true;
  };
}

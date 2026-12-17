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
  # any client but OpenCode ("free tier can only be used from within opencode"). Go's own `-free` and
  # `-contributor` models are also left out: `beam-contributor` and `iceman-contributor-free` are refused by
  # the workspace privacy setting (training endpoints off), and `subq-savant-1.4-free` is limited-time and
  # non-ZDR (retained for misuse review). Every selector below is a paid, ZDR Go model (`openai-completions`);
  # note DeepSeek V4.1 Flash's Go ZDR renews monthly (valid through 2026-12-31, see TODO.md) and carries a 2x
  # peak multiplier Mon-Fri 01:00-04:00 & 06:00-10:00 UTC (Sun-Thu 8-11 PM EST, Mon-Fri 1-5 AM EST).
  # Accepted thinking levels: DeepSeek V4.1 Flash, Kimi K3.1 Pro, GLM-5.3 and GLM-5.3-Flash take
  # low/high/max; Hy4-Flash takes off/high; MiMo V2.6 Flash has no variants. Step 5 is omitted because its
  # $60 Go divisor is a limited-time promo (normally $15). The `pi-razer` check verifies every selector
  # against Pi's catalog.
  local.pi.modelRoles = {
    enable = true;
    roles = {
      default = "opencode-go/deepseek-v4.1-flash:low";
      # Kimi K3.1 Pro stays reserved for the strong roles (best Terminal-Bench 4.1 on Go; high
      # shared-pool burn per turn, so everyday traffic runs on DeepSeek V4.1 Flash instead).
      plan = "opencode-go/kimi-k3.1-pro:high";
      slow = "opencode-go/kimi-k3.1-pro:max";
      smol = "opencode-go/deepseek-v4.1-flash:low";
      commit = "@smol";
      widget = "@smol";
      tiny = "opencode-go/hy4-flash:off";
      memory = "@tiny";
      task = "opencode-go/deepseek-v4.1-flash:low";
      # A third model family independent of both DeepSeek (default/build) and Kimi (plan/slow).
      advisor = "opencode-go/glm-5.3:high";
      # DeepSeek V4.1 Flash accepts images and keeps image turns off Kimi's allowance share.
      vision = "opencode-go/deepseek-v4.1-flash:high";
    };
    taskAgents = {
      build = "opencode-go/deepseek-v4.1-flash:high";
      scout = "opencode-go/deepseek-v4.1-flash:low";
      explore = "opencode-go/mimo-v2.6-flash:off";
      reviewer = "opencode-go/glm-5.3:high";
    };
    # Paid OpenCode Go models share one allowance pool (5-hour = 20%, weekly = 50% of monthly); each model's
    # console dollar figure is the divisor that weights its share (list cost / figure). These paid->paid
    # fallback chains handle upstream 5xx, per-model overload, rate limits and context overflow rather than
    # bypassing the shared Go quota (never auth errors). Agents (build, scout, explore, reviewer, title) are
    # fixed at build time and never fall back.
    modelFallback = true;
    fallbackChains =
      let
        glmFlash = [ "opencode-go/glm-5.3-flash:low" ];
        mimo = [ "opencode-go/mimo-v2.6-flash:off" ];
      in
      {
        default = [
          "opencode-go/glm-5.3:low"
          "opencode-go/kimi-k3.1-pro:low"
        ];
        plan = [
          "opencode-go/glm-5.3:high"
          "opencode-go/deepseek-v4.1-flash:high"
        ];
        slow = [
          "opencode-go/glm-5.3:max"
          "opencode-go/deepseek-v4.1-flash:max"
        ];
        advisor = [
          "opencode-go/kimi-k3.1-pro:high"
          "opencode-go/deepseek-v4.1-flash:high"
        ];
        smol = glmFlash;
        commit = glmFlash;
        widget = glmFlash;
        tiny = mimo;
        memory = mimo;
        # Both Kimi K3.1 Pro and GLM-5.3-Flash accept images (GLM-5.3 is text-only).
        vision = [
          "opencode-go/kimi-k3.1-pro:low"
          "opencode-go/glm-5.3-flash:low"
        ];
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

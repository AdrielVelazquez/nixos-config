# Pi model roles

Target config: `homeConfigurations.cachyos-framework13`. Validation host: Framework 13 / CachyOS x86_64-linux. Verification: `rtk nix eval .#homeConfigurations.cachyos-framework13.activationPackage.drvPath`, then `rtk nix build --no-link .#checks.x86_64-linux.pi-model-roles`. Razer: target `nixosConfigurations.razer14`, verified by `rtk nix build --no-link .#checks.x86_64-linux.pi-razer` (see the Razer section).

`local.pi.modelRoles.enable` installs a dependency-free router using Pi 1.3.0's public virtual-model API. Home Manager forces the initial model to `roles/auto`; it does not change the configured default thinking level. The previous primary `routing.ts` is removed. `local.pi.routing` now owns only the pinned subagent package, required-child integration policy and approved MCP tool lists.

## Defaults and consumers

Provider IDs are Pi's `llm-platform`, **not** omp's `llmplatform`.

Effective Framework 13 selectors for `homeConfigurations.cachyos-framework13`:

| Role | Framework selector | Note |
|---|---|---|
| default | `llm-platform/claude-haiku-5-5:medium` | Conversation, `/build` |
| plan | `llm-platform/claude-sonnet-5-5:high` | `/plan` |
| slow | `llm-platform/claude-sonnet-5-5:xhigh` | `/slow`, `ultrathink` |
| smol | `llm-platform/vllm-llmp-qwen38-27b-v0:off` | Lightweight conversation |
| commit, widget | `@smol` | Follow `smol` |
| tiny | `llm-platform/vllm-llmp-qwen38-27b-v0:off` | Automatic titles; managed `title` agent follows it |
| memory | `@tiny` | `/memory` |
| task | `llm-platform/gpt-6.2-sol:medium` | Exported task definitions only |
| advisor | `llm-platform/gpt-6.2-sol:high` | Different model family from the Sonnet conversation roles |
| vision | `llm-platform/gpt-6.2-sol:high` | Image-capable |

The managed `build` subagent uses Haiku 5.5 at `medium`, `plan` follows the `plan` role,
`scout` and `explore` use the same Qwen model as `tiny`, and `reviewer` uses `llm-platform/gpt-6.2-sol:high`.
Selector thinking suffixes win over the global `defaultThinkingLevel`.

## Razer

Razer has no LLM Platform, so `users/adriel/default.nix` sets every role and the `build`, `scout`, `explore` and
`reviewer` agents on Pi's built-in `opencode-go` provider using paid, ZDR models only (`-free` and `-contributor`
models are excluded). Provider IDs are Pi's, not OpenCode's `#variant` syntax. Pi's catalog marks `null` for thinking
levels a model does not accept, so selectors use only accepted levels: `low`, `high` and `max` for DeepSeek V4.1
Flash, Kimi K3.1 Pro, GLM-5.3 and GLM-5.3-Flash; `low`/`medium`/`high`/`xhigh`/`max` for Step 5; `off`/`high` for
Hy4-Flash; and `:off` for MiMo V2.6 Flash, which has no variants. Paid Go models share one allowance pool (5-hour =
20%, weekly = 50% of monthly), weighted by `list cost / monthly divisor`, so everyday turns use `deepseek-v4.1-flash`
(serving the Dec 14 `1214` checkpoint; 2× peak Mon–Fri 01:00–04:00 & 06:00–10:00 UTC) while `kimi-k3.1-pro` stays
reserved for `plan` and `slow`.

| Role | Razer selector | Note |
|---|---|---|
| default | `opencode-go/deepseek-v4.1-flash:low` | Conversation, `/build`; fast, vision-capable |
| plan | `opencode-go/kimi-k3.1-pro:high` | `/plan` |
| slow | `opencode-go/kimi-k3.1-pro:max` | `/slow`, `ultrathink`; Kimi's max effort |
| smol | `opencode-go/deepseek-v4.1-flash:low` | commit and widget follow it |
| tiny | `opencode-go/hy4-flash:off` | Titles and `/memory`; paid, ZDR, no thinking latency |
| task | `opencode-go/deepseek-v4.1-flash:low` | Exported task definitions |
| advisor | `opencode-go/step-5:high` | Third family independent of both DeepSeek and Kimi |
| vision | `opencode-go/deepseek-v4.1-flash:high` | Image-capable; keeps image turns off Kimi |

Agents: `build` = `opencode-go/deepseek-v4.1-flash:high`, `plan` = `@plan`, `scout` = `opencode-go/deepseek-v4.1-flash:low`,
`explore` = `opencode-go/mimo-v2.6-flash:off`, `reviewer` = `opencode-go/step-5:high`, `title` = `@tiny`.

Razer enables `modelFallback` for upstream 5xx, per-model overload, rate limits and context overflow (not to bypass
the shared Go allowance pool). A chain is looked up by the failed model, then `provider/*`, then the active role,
then `default`; these are keyed by role. Agents never fall back.

| Role | Fallback |
|---|---|
| default (also task) | `opencode-go/step-5:low`, `opencode-go/glm-5.3:low` |
| plan | `opencode-go/step-5:high`, `opencode-go/deepseek-v4.1-flash:high` |
| slow | `opencode-go/step-5:max`, `opencode-go/deepseek-v4.1-flash:max` |
| advisor | `opencode-go/kimi-k3.1-pro:high`, `opencode-go/glm-5.3:high` |
| smol, commit, widget | `opencode-go/glm-5.3-flash:low` |
| tiny, memory | `opencode-go/mimo-v2.6-flash:off` |
| vision | `opencode-go/step-5:low`, `opencode-go/kimi-k3.1-pro:low` (both image-capable) |

| Role | Default selector | Actual consumer |
|---|---|---|
| default | `llm-platform/gpt-6.1-sol:high` | Conversation, `/build` |
| plan | `llm-platform/claude-sonnet-5-5:xhigh` | `/plan` model and planning prompt |
| slow | `llm-platform/claude-sonnet-5-5:xhigh` | `/slow`, or `ultrathink` in the latest user message |
| smol | `llm-platform/gpt-6-luna:low` | Explicit conversation role/cycling |
| commit | `llm-platform/gpt-6-luna:low` | `/commit` drafts a message; never commits |
| memory | `llm-platform/gpt-6-luna:low` | `/memory` generates explicit notes in `model-roles.memory.json` |
| widget | `llm-platform/gpt-6-luna:low` | `/widget` generates an on-demand status line |
| tiny | `llm-platform/gpt-6-luna:off` | Automatic session title (unless child/already named). Retitled once from the whole conversation when context reaches `autoTitleRefreshPercent` (default 50; `null` disables); `/retitle` regenerates on demand, even after a `/name` rename. A failed title call is not retried in the same session until `/retitle` |
| task | `llm-platform/gpt-6.1-sol:high` | Default for exported task definitions |
| advisor | `llm-platform/claude-sonnet-5-5:xhigh` | `/advisor` independent on-demand review |
| vision | `null` | Image-bearing requests inherit default; non-image-capable targets fail visibly |

Cleared roles inherit: smol/slow/task/vision → default; plan/advisor → slow; commit/tiny/widget → smol; memory → tiny. Cleared custom roles inherit default. A null default uses the first available physical model at runtime; immutable task frontmatter instead requires an exact resolvable default selector.

Image routing is per turn: only the latest user message and anything after it (including tool results such as `read` of an image) selects `vision`. Older images are replaced in the request with a text note giving the cached file path (`$XDG_CACHE_HOME/pi/images`, default `~/.cache/pi/images`); the transcript keeps the original bytes. Ask the model to look again and it can `read` that path, which routes that turn to `vision`.

Compaction and other generic `direct` calls stay on the previous physical model and effort. Set `compactionRole = "smol"` to opt in to a separate role. Continuations retain the successful physical dispatch. Physical `/model` selection intentionally **bypasses** the virtual router; `/build`, `/plan`, `/slow`, `/use-role` restore `roles/auto`.

## Commands and editing

- `/models`: chat-consumer/custom-role screen, all-model/provider counts; Up/Down selects, Enter assigns model then thinking, `f` adds an explicit retry fallback and enables it, `d` clears assignment, `+ New role…` creates a usable custom conversation role, Escape closes. No inert judge/speech tabs.
- `/role research provider/model:high`, `/role research @slow`, `/role research -`: assign/alias/clear persistently.
- `/use-role research`: select any role for subsequent conversation turns.
- `/plan [prompt]`, `/slow [prompt]`, `/build [prompt]`: choose mode, optionally submit a prompt.
- Shift+Tab (and Ctrl+Shift+U) cycles `cycleOrder` (default build/plan; `default` is shown as Build). Thinking level is on Ctrl+T and the thinking-block toggle on Alt+T (`keybindings.json`, generated from `local.pi.keybindings`). Native Ctrl+P remains native model cycling.
- `/commit`, `/advisor`, `/memory`, `/widget` consume their actual model using explicit input or the last 24,000 characters of session transcript. This sends that bounded context to the configured role provider.
- `/role-agents` exports to the **separate** `model-roles-agents/` directory. It never rewrites Home Manager's `agents/*.md` files or follows their symlinks. Managed task changes require Nix regeneration; exports are not silently activated.

Selectors are exact `provider/model[:thinking]`, comma-separated availability alternatives, and recursive `@role[:thinking]` aliases. Thinking accepts off/minimal/low/medium/high/xhigh/max/inherit; `:auto` is rejected. The referring suffix wins over an alias target. Comma alternatives choose availability, not retry policy. Unavailable explicit assignments and alias cycles fail rather than silently substituting a provider. Pi clamps effort to physical-model capabilities.

`--smol`, `--slow`, `--plan` take a selector, not a boolean. `PI_<ROLE>_MODEL` overrides any declared role (hyphens become underscores). Flags/environment are process-only. `--roles-config` or `PI_MODEL_ROLES_CONFIG` supplies extra immutable JSON defaults (inline JSON or a path); generated Nix options remain the base.

Persistent changes overlay defaults in `<agent-dir>/model-roles.user.json`, written via same-directory atomic rename with mode 0600. Do not manage this file with Home Manager. Objects merge, explicit null clears an assignment, and fallback arrays replace their declared chain (including `[]`). Malformed overlay content is ignored with one warning per extension lifetime; immutable defaults remain intact. Simultaneous processes have **no merge/locking protocol**: last writer wins. Read-only/failed writes report errors instead of rewriting managed settings.

## Declarative configuration

Roles are on by default when `local.pi.llmPlatform.enable` is set, because the built-in role
selectors name LLM Platform models; `local.pi.routing.enable` follows `modelRoles.enable`.
Set `enable = false` to opt out, or set the role selectors to your own models.

```nix
local.pi.modelRoles = {
  enable = true;
  roles.vision = "llm-platform/your-image-model:high";
  # Soft planning is the default. This opt-in applies an exact tool ceiling:
  planMode.readOnly = true;
  # planMode.tools = [ "read" "grep" "question" "ast_grep_run" "fetch_content" ];
  # Empty/off by default. Enabling can disclose context to another provider:
  modelFallback = true;
  fallbackChains.default = [ "other-provider/model:low" ];
  cooldownMs = 60000;
};
local.pi.routing.enable = true;
```

Fallback precedence: exact provider/model, provider/*, active role, default; `[]` stops inheritance. A provider/* entry preserves the failed model ID. Bare fallback selectors inherit failed effort. Rate limits/429, overload, quota, context overflow and supported 5xx failures can fall back; authentication/authorization errors never do, even when their text also mentions quota/rate limits. Visited models prevent ping-pong. Successful fallback is used until fixed cooldown expiry, then primary is restored. Fallbacks are empty and disabled unless configured.

`modelRoles.taskAgents` maps build → `@default`, plan → `@plan`, scout → sol:low, explore → luna:low, title → `@tiny`. Nix resolves aliases and suffixes to `model:`/`thinking:` frontmatter. Because evaluation has no authenticated runtime catalog, **the first comma alternative** is rendered for a task agent; use exact available selectors there. Existing read-only scout/explore ceilings, required child extensions, MCP policy and context/skill inheritance remain unchanged. The task `plan` agent retains existing write/bash delegation tools; primary plan read-only is an independent opt-in.

## Planning instructions

`local.pi.modelRoles.planMode.instructions` is a multiline string appended to the
system prompt only while the primary conversation is in `/plan` mode. It defaults
to `""`, retaining the original short planning reminder. `/build` stops injecting
it; session reload restores it when the saved mode is `plan`. It does not alter
models, tool permissions, or the separately managed `plan` task agent.

Framework sets this option in `users/adriel-cachyos/default.nix` with
`builtins.readFile ../../dotfiles/pi/planning-instructions.md`. Edit that prompt
file, or replace the option with inline text in Nix:

```nix
local.pi.modelRoles.planMode.instructions = ''
  Ground every claim in inspected code. Resolve implementation decisions and
  include concrete behavioral verification before requesting plan approval.
'';
```

The managed prompt adapts OMP 18.12.6's
[`plan-mode-active.md`](https://github.com/can1357/oh-my-pi/blob/45c35e40c46166dc726ccc52f5d27f40f2449f99/packages/coding-agent/src/prompts/system/plan-mode-active.md):
repository-grounded discovery, decision-complete steps, explicit interfaces,
behavioral verification, contingencies, and a completeness check. Pi uses the
existing Superpowers workflow, repository-approved planning paths, the blocking
`question` tool, and an explicit `/build` handoff, not OMP's `local://` or
`xd://propose` protocol. This is prompt guidance, not OMP's permission engine;
`planMode.readOnly` remains a separate opt-in and custom text cannot expand its
tool ceiling. The runtime read-only reminder is retained even with custom text.

## Honest omp parity boundary

Not reproduced: background advisor watchdog/steering; automatic memory consolidation/retrieval; background-job widget engine; judge/classifier-driven auto-thinking; image/web/speech/dictation model-kind runners/tabs; path-scoped enabledModels; omp presets/fuzzy priority catalogs; account/credential round-robin and usage-aware routing; Retry-After/quota-reset parsing, fallbackOn variants, never-revert policy or context promotion. Arbitrary extensions choosing physical models cannot be intercepted. Task overlay edits do not live-rewrite immutable frontmatter. Command-mode restoration follows session start, not arbitrary `/tree` branch navigation. The role screen is intentionally a smaller real-consumer UI, not a claim of every omp feature.

The check exercises real Pi with three loopback-only models, request logs, 120/80-column screens, overlay edit and two reloads, CLI override, default/plan/build routing, 429 fallback/cooldown restoration, image routing, and headless JSON output. Unit tests cover deterministic resolution and command/persistence policy. No real credentials, model endpoints, activation or runtime downloads are involved.

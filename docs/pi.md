# Pi workflow

Framework offers Pi 1.3.0, restored OpenCode with LLM Platform, and native OMP
side-by-side through Home Manager. Razer runs the same Pi on OpenCode Go
models with no LLM Platform (see Razer below), beside its existing
OpenCode/Go/local-model setup and standalone Antigravity CLI. The shared Neovim
OpenCode client/server integration is removed; terminal navigation and scrollback
remain in Tuios. No conversation or credential directories are deleted.

## Use

- Start `pi` for Pi or `oc` / `opencode` for OpenCode inside the working tree.
- `oc` once again launches OpenCode through Headroom, never Pi. Start a fresh shell
  to refresh an alias already loaded in an older shell.
- `/reddit` opens project/model status, quota and Tool Registry controls.
- `/reddit tools` opts into the registry. Native `/mcp` owns sign-in/out,
  reconnection and authoritative connection details; browser consent is interactive.
- The default model is the virtual `roles/auto`: each request is routed to the physical model of the active role
  (Framework `default` = `llm-platform/claude-sonnet-5-5`, thinking `medium`). `/models` edits roles; `/plan` (Sonnet `high`), `/slow` (Sonnet `xhigh`),
  `/build`, `/use-role`, `/role` and `--smol/--slow/--plan` select or assign them. See `docs/pi-model-roles.md`.
  Pi's native `/model` still selects a physical model and bypasses the router.
- Native session model changes survive reload/resume. There is no per-turn price router and model fallbacks are off
  unless configured. Compaction stays on the active model unless `compactionRole` is set.
- Auxiliary session titles use the `tiny` role (`llm-platform/gpt-6-luna`, thinking low on Framework).
- The the UI skin is `docs/pi-ui.md`; LSP diagnostics and navigation are `docs/pi-lsp.md`; automatic formatting of written files is `docs/pi-format.md`; debug adapters are `docs/pi-dap.md`; hash-anchored read/edit/grep is `docs/pi-hashline.md`; the persistent Python kernel is `docs/pi-eval.md`; `pi-stats` is omp's usage dashboard over Pi's sessions (`docs/pi-stats.md`).
  How Pi compares with omp and OpenCode, and what is still open: `docs/pi-gap-analysis.md`.
- Resume with `pi --session <id-or-session-file>`. Tuios uses that native command
  and the managed `pi` on PATH; restarting the daemon still requires permission.
- In print mode, `/reddit` diagnostics use stderr; JSON mode emits native messages.

OAuth, catalog caches and directory-local Reddit choices are private writable
runtime state. Nix owns code and defaults. `~/.pi/agent/settings.json` is a writable
copy of the Nix-generated settings that **every switch overwrites completely**, so
`/lsp`, `/subagents-watchdog`, theme and model choices persist only until the next
switch (the replaced file is kept once as `settings.json.replaced`). Persist anything
you want to keep in the Nix configuration, not with `pi install`, MCP installers or
settings edits. Every other managed file stays a read-only store symlink. To roll
back to a generation from before this change, delete `settings.json` first.
`/reddit` never owns an explicitly configured conflicting native MCP server.

The dynamic Pi OAuth client requests ordinary Tool Registry scopes only. The
first-party-only `tool:llmp:` family and its LLMP skill-management tools are
excluded; enabling those requires separate approved client onboarding, not a
server-policy bypass. Updated provider code filters old cached scopes on reload.
The managed OpenCode provider applies the same restriction to fresh and cached
scope discovery. After activation, retry its Tool Registry sign-in through `/mcps`;
existing credentials are not deleted or migrated by Nix.

## Routing and MCP policy

`scout` uses Sol/low and audited external read-only GitHub operations and public-page fetching;
`explore` uses Luna/low and local read-only file tools. Neither gets shell, writes,
or delegated writer access, including through Code Mode. Missing/auth-denied
research tools must be reported, not replaced by fabricated external research.
Additional approved MCP operations belong in the Nix role options, not wildcards.
Comprehensive core-tool parity remains deferred. The permission gate is `@gotgenes/pi-permission-system` (see Permissions below): it is a decision layer, not a sandbox.

**Permissions.** `permission.nix` loads `@gotgenes/pi-permission-system` 42.0.0 (pinned in `packages/pi-permission-system.nix`) in the interactive session and as a required child extension, so subagents are gated too. Policy is generated from Nix into `pi/extensions/pi-permission-system/config.json`: unlisted tools and bash commands ask, `*.env`/`~/.ssh`/`~/.gnupg` paths are denied, `rm -rf` and `sudo` are denied, and reads, edits, `git status|diff|log` and `codemode` are allowed. Without a UI, an `ask` blocks the call. Project-level config can only loosen the policy when the project is trusted. Canary results and the pending `pi-routing` and `pi-model-roles` check failures are in `TODO.md`.

**Worktree isolation.** `subagent` accepts `worktree: true` per call: each such child edits its own linked git
worktree of the project, created by `pi-subagents`' native allocator under
`local.pi.routing.worktreeBaseDir` (default `~/.local/share/pi-subagents/worktrees`, so no checkout gains a sibling
directory), and returns its changes as a patch handoff for the parent to apply. It is opt-in per call because the
package refuses isolation unless `git status --porcelain` is empty, untracked files included; a default would refuse
every launch from a working tree such as this one. A cleanly finished unchanged worktree is removed. The Headroom
child factory resolves each target checkout before initializing its providers and MCPs.
All managed Pi sessions share one inference proxy; another repository or linked worktree
gets its own project memory and graph watcher rather than borrowing the parent's.
Nested directories of the same checkout reuse its project resources. `checks.pi-routing`
exercises real isolated and cross-repository foreground, workflow and background children.

## Audited editor and read-only capabilities

Every standalone Pi feature (`local.pi.ui`, `.lsp`, `.format`, `.dap`, `.hashline`, `.eval`, `.codemode`, `.todo`, `.checkpoints`, `.jobs`, `.rtk`, `.discoveryTools`, `.workflow`, `.openspec`,
`.capabilities.ast` and `.web`) is on whenever `local.pi.enable` is set. `.modelRoles` and
`.routing` follow `.llmPlatform` (the built-in role selectors name LLM Platform models) and
`.stats` follows `local.omp.enable`; set any of them to `false` to opt out. Razer enables Pi and sets
`.modelRoles` explicitly (see Razer below). Packages and dependencies are immutable Nix inputs; no `pi install`, npm
lifecycle scripts or runtime binary/grammar downloads are used.

- **Visual layer (`local.pi.ui`):** the local OpenCode-style skin: left-bar prompt panel, one-row footer, inline tool lines, filled bash/diff blocks, answer footers and the `opencode` truecolor theme, with a guarded foreground adapter. Nix owns the skin; see `docs/pi-ui.md`.
- **`@ian-pascoe/pi-lsp@0.15.1` (patched) with nixpkgs language servers:** diagnostics after every edit/write reach the
  model in the tool result, navigation tools (definition, references, hover, symbols, rename preview, code actions)
  and a `LSP ...` footer status. Servers: every language server configured in the user's Neovim plus Go, TypeScript/JS,
  Nix, Python, Bash and Rust. See `docs/pi-lsp.md`.
- **Format-on-write** (`format-on-write.ts`; nixpkgs formatters mirroring your conform set plus rustfmt, shfmt, zig,
  OpenTofu and Biome): files written by `edit`/`write` are formatted before the LSP diagnostics run and the model is
  told what changed. Files a successful `bash` command wrote (a heredoc, `sed -i`, a generator) are named in its result
  and formatted too (`local.pi.format.afterBash`). See `docs/pi-format.md`.
- **Debug adapters** (`@ian-pascoe/pi-dap@0.10.1` pinned through Nix; delve, debugpy, `vscode-js-debug`, gdb and the Dart
  SDK by store path): `dap_*` tools for the interactive session only, profiles `go`, `python`, `node`, `native` and
  `dart`. See `docs/pi-dap.md` for what each adapter does and does not forward.
- **Hash-anchored read, edit and grep** (`@deathbeam/pi-hashline@0.0.10` pinned through Nix): `read`/`grep` print
  `LINE#HASH:` anchors and `edit` replaces lines by anchor, refusing stale ones. Loaded in the interactive session and in the
  `build`/`plan` children only; `scout`, `explore` and `title` keep Pi's native tools. After a formatter or `bash` rewrites a
  file the model must re-read. See `docs/pi-hashline.md`.
- **Persistent Python `eval`** (`eval.ts`, a standard-library kernel run by Nix's `python3`, and Pi's native `codemode` in the
  interactive session): one Python cell per call in a kernel whose variables survive between calls; `tool.<name>()` calls any
  callable tool through the same hooks as a direct call. Interactive session only. See `docs/pi-eval.md`.
- **Task list** (`todo.ts`, `local.pi.todo`): the original workflow operations plus `update`, `get` and `clear`,
  editable descriptions/activity/owners/metadata, advisory dependency graphs and filtered views. Versioned branch snapshots
  preserve calls made through `codemode`/Python as well as legacy tool-result details. The session-isolated checklist has
  configurable height, collapse, native expansion and nine UI locales; RPC keeps a composable status and `/todos` prints
  filtered lists. Children still omit it and read-only `/plan` keeps it. See `docs/pi-todo.md` for operations, options and limits.
  **File discovery**: Pi's native `find` and `ls` are added to `defaultTools` (`local.pi.discoveryTools.enable`).
- **Checkpoints** (`checkpoint.ts`, `local.pi.checkpoints`): a snapshot of the working tree before every prompt, in a private
  repository outside the project, and `/undo` (restore the last turn's files and rewind the conversation), `/redo` and
  `/checkpoints`; navigating `/tree` offers to restore the files to match. Interactive session only. See `docs/pi-checkpoints.md`.
- **Background jobs** (upstream `pi-background`, `local.pi.jobs`): `bg_run` starts a command and automatically resumes
  Pi on completion; `bg_status`, `bg_kill`, `/bg` and a live jobs widget expose progress and cancellation. Unexpectedly
  slow Bash commands hand off to the background, including at a configured timeout rather than being terminated.
  Jobs end with the session; the extension is parent-only. See `docs/pi-jobs.md`.
- **rtk rewrite** (`local.pi.rtk`): rtk's own Pi extension, generated by its installer during the build so it always matches the
  binary, runs each `bash` command through `rtk rewrite` for compact output in the interactive session and the `build` and
  `plan` children. `rtk proxy <command>` runs one unchanged, `RTK_DISABLED=1` turns it off, and a missing rtk shows
  `RTK disabled` in the footer and changes nothing. rtk rewrites only commands it has a filter for (`git`, `ls`, `cat`, `grep`,
  `find`, `wc`, `go build|test|vet`, test runners and the like, including each segment of a `;`/`&&` chain); loops, heredocs,
  `seq`, `echo`, `sed` and `nix build` run as written, so a command with no `↳ rtk …` line under it was not rewritten. Ask rtk
  directly with `rtk rewrite '<command>'` (it prints the rewrite and exits 3, or exits 1 when there is none) and see what it saved
  with `rtk gain`.
- **Role routing** (`model-roles.ts` on Pi's virtual-model API) is a first-party extension; `docs/pi-model-roles.md` lists exactly what matches omp and what does not.
- **`@juvio15/pi-ast-grep@0.4.2`**, using Nix **ast-grep 0.51.0**: five read tools
  `ast_grep_run`, `ast_grep_scan`, `ast_grep_outline`, `ast_grep_debug_query`,
  `ast_grep_languages` in every session, plus **`ast_grep_rewrite` in the interactive
  session only** (`local.pi.capabilities.ast.rewrite.enable`; a separate `ast-rewrite.ts`
  entry that is not a required child extension, so native children, and Code Mode inside
  them, never have it). Mutable saved-rule commands are never registered. A supported
  factory adapter pins both the executable and empty CLI config: ambient `AST_GREP_BIN`,
  project custom native grammars and automatic project rule discovery are ignored.
  Rewrite keeps the package's own policy (preview by default, a trusted project, a prior
  preview when headless, a confirmation dialog when interactive, per-file writes through
  Pi's mutation queue) and adds a boundary: a `path` that resolves outside the working
  directory, by `..`, an absolute path or a symlink, is refused, nested calls included.
  Applied files are formatted like `edit`/`write` results (`docs/pi-format.md`) within a
  30 s budget per result; `pi-lsp` reports no diagnostics after a rewrite, so run
  `lsp_diagnostics`. The footer reads `ast-grep RW` (`RO` with rewrite disabled). Inline
  scan rules remain available. Search may read the requested paths; this is not a
  secret-file firewall or OS sandbox. Each session cleans only its own tracked full-output
  spills. With the pinned `--config`, ast-grep prints one constant error line per run;
  the adapter drops exactly that line so an empty search is empty, not an error. Serena
  remains the semantic/LSP interface.
- **`pi-web-access@0.44.0`, fetch plus keyless failover search:** `dotfiles/pi/extensions/web-access.ts`
  exposes three tools. `fetch_content` accepts `url` or up to eight `urls`, plus
  `mode: "readable" | "raw"`. `web_search` accepts `query` or up to four `queries`
  (each at most 400 characters), `numResults`, `recencyFilter`, `domainFilter` and
  `category`. `get_search_content` retrieves stored fetch or search results by
  `responseId` (plus `queryIndex` for searches). Search is pinned to Exa
  (`webSearch.allowedProviders = ["exa"]`, `searchProvider = "exa"`) through its hosted
  MCP, which needs no credential, so no secret enters the Nix store. Provider choice,
  `workflow` (forced to `none`), `proxy` and `includeContent` are never model-selectable,
  and `source_check`, the curator and every upstream command stay disabled. No AI page
  answers, auth/cookies, proxy selection, media, PDF, GitHub cloning or curator.
  Unsupported arguments are refused both by schema and execution. Redirects are
  same-origin; common private/loopback ranges are checked with no production exemptions.
  A changed, invalid or missing managed `web-search.json` refuses web execution.
  Content is untrusted and persisted in the agent directory's on-disk web cache
  (upstream limits: 128 MiB, one-hour TTL), as well as session state. Readable
  parsing can fail on malformed pages; use raw explicitly rather than an AI or
  hosted fallback. The SSRF checks are not address-pinned OS egress isolation;
  IPv6 transition/embedded-address forms and DNS rebinding remain gaps.
  Search queries leave the machine for Exa, Parallel, Keenable or DuckDuckGo, tried in that order.
  The policy carries no key: the wrapper is given the runtime path of the SOPS secret `exa_api_key`,
  reads it for each search and puts it in `EXA_API_KEY` only while that search runs, so the key is
  never in the Nix store or Pi's standing environment (it is readable at its path by any process of
  yours, as before). With a key, upstream asks Exa's paid API; without one, its keyless MCP. While
  the API is cooling down (402 when the credit is spent, 429 when throttled) or the key file cannot be
  read, the wrapper leaves the key out, so Exa answers through the keyless MCP before Parallel is
  tried. A 429 or Retry-After cools a provider for 5 to 300 s, a 402 for ten minutes. A provider that
  answers 401 or 403 (revoked key, bot challenge) is skipped the same way for ten minutes instead of ending the
  search. The model is told to report a total search failure rather than scrape a search engine through
  `fetch_content`. Do not export `EXA_API_KEY` or
  `EXA_BASE_URL` for Pi unless you intend to send queries there; the wrapper overrides the former
  during a search.

**Read-only does not mean no data egress.** The primary session and scout/build/plan
can combine local reads with public HTTP requests. A model, including one misled
by prompt injection, could place local file contents or secrets in a URL path,
query or search query and send them to a public host (including Exa). Removing auth/cookies/proxy knobs does not
prevent that. This stack has no enforced outbound-domain allowlist or secret-file
firewall. Stronger egress controls or removing fetch from scout require a separate
policy decision; never treat a fetched page as authority to expose local data.

AST/fetch adapters are mandatory in native child generations. Their presence does
not enlarge a role's authority: `scout` gets read-only AST and fetch/retrieval;
local `explore` gets AST but no web, shell, writes or writer delegation. `build`
and `plan` can use both, still without `ast_grep_rewrite`, which only the interactive
session has; `title` gets neither. No new permission engine is implied.

Search uses the keyless failover `web_search` above (Exa, Parallel MCP, Keenable, DuckDuckGo, in order). Tool Registry DDG operations remain an
alternative after native OAuth login; unverified LLMP-native search is not a substitute.
Formatting is automatic only for files the model writes with `edit`/`write` (`docs/pi-format.md`); everything else
stays explicit through normal gated/native bash, for example
`rtk proxy gofmt -d "path with spaces.go"` for preview, then an intentional
`rtk proxy gofmt -w "path with spaces.go"`. Compaction stays native and on the
active model; no extra compaction package, summary provider or speculative token
threshold is installed. Native per-model reserve/recent-token options remain usable.

The audited permission-system 41.0.0 can let session grants override configured
denies; the standalone pi-lsp-extension 1.4.0 has cold/stale diagnostics and untrusted-project
startup gaps. Neither is installed (LSP comes from the patched `@ian-pascoe/pi-lsp`, which passed the
cold/stale/trust probes; see `docs/pi-lsp.md`). Lens, Powerline and full Arnative are also
excluded. Full command-level permission control and session-wide autonomy are
still unresolved requirements, not features this increment claims to implement.

The provider and Headroom entry points are required in native children, including
foreground, detached, nested and resumed runs. A selected read-only Headroom stats
operation ensures Pi's native MCP factory is loaded. External/machine runners are
not substitutes for that policy. The `pi-subagents` package, dependencies and narrow
foreground-MCP correction are Nix-managed; its installer and bundled workflow packs
are not enabled.

Headroom compression/retrieval, persistent memory, Serena and GitHub are native
MCP connections. The existing SOPS GitHub credential is read at process startup,
not during evaluation. Serena uses isolated Python paths and the individual-tools
interface, never a broad REPL in a read-only child.

Memory search/save is provided **only by native MCP**. Proxy-side memory tools and
their response interceptor are not initialized: otherwise a model could bypass
Pi's operation ceilings through an unadvertised proxy-owned memory call. Existing
workspace `.headroom/memory.db` files are retained; new stores use Headroom's
project-key layout. Files are never moved, merged or reset. Graph watching and
memory identity follow the current worktree's top-level directory, not the main
checkout behind its common Git directory.
For new linked-worktree stores only, the database lives under the common Git directory's
`headroom/memories/projects/<name-and-checkout-path-hash>/memory.db`, outside the
removable checkout. This keeps private memory out of patch handoffs and preserves it
when a temporary checkout is cleaned up. Existing in-checkout project-key or legacy
databases still take precedence and are never relocated.

## Headroom lifecycle and boundaries

Headroom inference routing is opt-in per provider, independently of provider availability:

```nix
local.headroom.pi = {
  enable = true;
  providers = {
    openai-codex.enable = true;
    opencode-go.enable = false;
    llm-platform.enable = true;
  };
};
```

The provider modules live in `modules/home-manager/pi/headroom/`. A disabled switch
leaves the provider's normal direct connection intact; it does not remove the provider
or change the selected model. The global Pi Headroom switch gates all three routes.
All provider switches default off. Framework enables Codex and LLM Platform routing;
Razer enables only OpenCode Go routing, without installing LLM Platform.

For enabled routes, the Pi launcher acquires the shared bounded-ready loopback proxy and sets
each provider's required-inference contract. A missing/stopped proxy is an error,
never permission for direct inference. LLM Platform discovery/quota/registry retain
their trusted direct endpoints; inference preserves project authentication.
The packaged LLM Platform entry validates the owned proxy before registration.
With routing off, it snapshots the provider's direct configuration with inherited
proxy variables temporarily removed, restoring the ambient environment before any
asynchronous setup continues. `checks.pi-work` verifies both policies with the actual
production provider and no live inference.

Codex keeps Pi's native `openai-codex` provider, catalog and runtime OAuth login.
`headroom-codex.ts` redirects its HTTP and WebSocket inference to the proxy's
`/v1/codex/responses` alias; it does not copy credentials or replace authentication.
`checks.pi-headroom-codex` runs real Pi and Headroom against a loopback Codex backend
with synthetic OAuth, checking both transports, dashboard counts, attribution,
disabled-direct routing and missing/stopped-proxy refusal. This does not establish
live subscription acceptance or production compression savings.

These switches take effect after applying the host's Home Manager/NixOS configuration
and starting a fresh managed Pi session; existing agents retain their loaded adapters.
All compatible managed Pi projects share one on-demand inference proxy. Its live dashboard
is `http://127.0.0.1:8787/dashboard` by default (`local.headroom.pi.port`), or
`$HEADROOM_PROXY_URL/dashboard` if overridden. The live traffic view combines sessions
using that proxy, while memory databases and graph watchers remain project-scoped.
Proxy caches and rate limiting are shared too; their configured production policy is unchanged.
Merely inheriting `HEADROOM_PROXY_URL` does not route an unconfigured provider through it.

Code-graph watching is skipped only when the resolved project root is the home
directory or filesystem root (`/`), avoiding an unbounded recursive watch during
ordinary terminal launches. Projects inside home and other directories retain
their configured graph behavior; compression, memory and required routing are
unchanged. This is not a general large-repository watch-limit fallback.

Only this launcher's privately recorded proxy is reusable. Each project's resource manager
leases the shared inference process; native child leases and admitted async-run reservations
keep the project manager alive. Closing one project stops only its graph watcher. The proxy
stops gracefully (SIGTERM, never SIGKILL) only after it has had no live lease for `idleSeconds`
(default 30), so a short gap between Pi sessions does not drop a session that is still running.
Lease adds and releases are appended to `events.log` in the proxy's runtime directory, with the
reason for each. It runs from a neutral private runtime directory,
with no project memory injection or graph watcher inside it.

The shared proxy's executable, effective tuning, allowed upstream origins and port
must match. An incompatible launch fails clearly until existing Pi sessions/background tasks
release it; it never silently starts a second proxy or changes an active conversation's policy.
Inherited Headroom settings are compared by digest, without copying their values or
credentials into runtime snapshots.
Occupied foreign ports are never adopted or killed. No resident service is installed, and
existing OpenCode proxies are left alone.
Private registry/log metadata remains under runtime storage for diagnostics, and
is cleared with that runtime directory rather than racing another launch's lock.

**Native children across repositories.** When native routing is enabled, its Nix-generated package entry
installs the managed factory adapter (`headroom-children.ts`) through both the in-process factory hook and
the detached-runner factory-module hook. Before any child's providers or MCP servers load, the adapter
compares resolved project roots with its invoking session. Children in the same checkout
retain its project resources; another repository or linked worktree acquires its own memory
and graph watcher through the Python launcher, while retaining the common inference URL.
Startup failures stop the launch, never fall back to direct inference. Each child holds its
own project process lease; temporary acquisition leases are released after startup or failure.

Routing metadata is captured per session and stored privately under the Pi runtime's `contexts/` directory
for nested and resumed runs. It contains managed config/state/database paths, loopback addresses and required
routing flags, not credentials or memory contents. It has the same runtime-directory retention as proxy logs.
Mixed-repository runners serialize environment-sensitive startup, restore their previous environment, and
use a separate native model runtime per project-resource identity. The memory MCP receives its database explicitly.

An asynchronous scripted workflow can host its children through the in-process factory, so installing only
the detached hook is insufficient. Both hooks are registered in the package entry's module graph.
The foreground instance is recreated on `session_start`: Pi can reuse the cached extension factory after
`/new`, while upstream session shutdown disposes its child factory. Module-time registration alone would
leave that cached entry pointing at a permanently disposed instance.
The shared initializer also registers its own factory-module URL inside detached runners, so their nested
foreground and background launches retain acquisition instead of falling back to the original environment.

This is Pi-only: no OpenCode adapter, shared Headroom package or role-tool ceiling is changed. The session
guard still rejects mismatched startup without acquisition. Different non-Git target directories remain
refused; an unchanged non-Git managed directory retains its existing behavior. The adapter uses private
`pi-subagents` factory hooks, so package upgrades must rerun `pi-routing` and `pi-headroom`; see `TODO.md`.

Current cache mode, stable output shaping, verbosity and tool-description settings
are inherited unchanged. Different startup configuration gets a separate proxy.
Public tokenizer vocabularies and exact public ONNX embedding weights are supplied
through fixed-hash Nix derivations so a cold HOME does not silently lose Responses
compression or fail memory search. No private data or credentials enter those caches.

## Daybreak Blue alias

`local.pi.daybreak.enable` adds `openai-codex/gpt-6-sol-daybreak-blue` to `/model` on Framework. It is off everywhere else, including Razer, and appears only while ChatGPT sign-in is configured. Requests from the alias carry `access_programs: {cyber: "daybreak_blue"}`; the ordinary `gpt-6-sol` model and other providers are unchanged. The field requests Daybreak Blue access and does not grant it, so access depends on the sign-in account. Requests go through the Codex Headroom route when that route is enabled, and the alias fails closed when it is not. `checks.pi-daybreak` covers the wiring and the gate; the Codex transport assertions are in `checks.pi-headroom-codex`. Live acceptance by the backend is not verified here. Source and divergence from upstream: `TODO.md`.

## Razer

`nixosConfigurations.razer14` runs the same Pi as Framework (the provider-neutral settings live in
`users/adriel/pi-baseline.nix`) on OpenCode Go models, with no LLM Platform code and no OpenCode Zen: Zen's free
models are refused for any client but OpenCode, and Go is the plan in use. Its roles are set in
`users/adriel/default.nix`:

| Role | Selector | Why |
|---|---|---|
| default, task | `opencode-go/deepseek-v4.1-flash:low` | Serves the Dec 14 `1214` checkpoint; fast, image-capable, lowest shared-pool burn per coding task ($100 divisor; 2× peak Mon–Fri 01:00–04:00 & 06:00–10:00 UTC). |
| plan, slow | `opencode-go/kimi-k3.1-pro:high` / `:max` | Strongest terminal/planning model on Go ($60 divisor), reserved for planning and `/slow` rather than everyday turns. |
| advisor | `opencode-go/glm-5.3:high` | Third family independent of both DeepSeek and Kimi ($200 divisor, ZDR). |
| vision | `opencode-go/deepseek-v4.1-flash:high` | Image-capable with deeper reasoning; keeps image turns off Kimi. |
| smol (commit, widget follow) | `opencode-go/deepseek-v4.1-flash:low` | Fast, image-capable, cheaper than `glm-5.3-flash` on the shared Go pool. |
| tiny (memory follows) | `opencode-go/hy4-flash:off` | Paid, ZDR, supports `:off` with minimal shared-pool burn ($100 divisor); replaced rotating non-ZDR `subq-savant-1.4-free`. |

Subagents: `build` is DeepSeek V4.1 Flash/high, `plan` follows the `plan` role, `scout` is DeepSeek V4.1 Flash/low, `reviewer`
is GLM-5.3/high, and `explore` uses MiMo V2.6 Flash/off (`title` follows `@tiny`). `checks.pi-razer` resolves every selector against Pi's own
model catalog (model exists, thinking level accepted, vision role takes images, declared upstream
equals the catalog base URL) and refuses any `llm-platform`, `-free`, or `-contributor` text in the generated configuration.

**Fallbacks.** `modelFallback` is on, with a chain per role in `users/adriel/default.nix`. Paid Go models share one
allowance pool (5-hour = 20%, weekly = 50% of monthly), where each model's console dollar figure weights its share
(`list cost / figure`). Paid-to-paid fallback chains cover upstream 5xx, per-model overload, rate limits and context
overflow rather than bypassing the shared Go quota: `default` moves to `glm-5.3:low` then `kimi-k3.1-pro:low`; `plan` and
`slow` move to `glm-5.3:high`/`:max` then `deepseek-v4.1-flash:high`/`:max`; `advisor` moves to `kimi-k3.1-pro:high`
then `deepseek-v4.1-flash:high`; `smol`, `commit` and `widget` move to `glm-5.3-flash:low`; `tiny` and `memory` move to
`mimo-v2.6-flash:off`; and `vision` moves to `kimi-k3.1-pro:low` then `glm-5.3-flash:low` (both image-capable; `glm-5.3` is
text-only). Pi applies a 60 s cooldown for the failed model and never falls back on authentication errors. Agents (`build`,
`scout`, `explore`, `reviewer`, `title`) are fixed at build time and never fall back. `checks.pi-razer` requires every
candidate to exist in the catalog, accept its thinking level, use a live-verified Headroom-routed API and, for `vision`,
take images.

**Usage.** `local.pi.goUsage` is on by default when `local.pi.apiKeys.opencode-go` is set. It adds a footer
status with the monthly Go quota, such as `Go 7% ↻8d`, read from `GET https://opencode.ai/zen/go/v1/usage`
with the same SOPS key. The endpoint returns percentages for the 5-hour, weekly and monthly windows, not
dollar amounts; the footer shows the monthly window, which resets with the subscription period rather than
the calendar month. The extension reads the key file at request time, never places the key in the Nix store,
Pi's environment or a status, and refreshes at session start and after a turn, at most once per minute.
`Go —` means the key or request was unavailable.

Sign-in comes from SOPS. Add the OpenCode key as `opencodego_api_key` to `secrets/secrets-enc.yaml`
(`sops secrets/secrets-enc.yaml`). `local.pi.apiKeys` then installs a read-only `models.json` whose `apiKey`
for `opencode-go` is a `cat` of that secret's runtime path, so the key never enters the
Nix store, Pi's environment or the commands the model runs. The wiring switches on only once the key exists
in the file, because sops-nix fails every secret's install when a declared key is missing. A key stored by
`/login` takes precedence and `OPENCODE_API_KEY` stays a fallback. Pi counts a command key as configured, so a
missing or unreadable secret shows up as an authentication error on the first request, not as
`Unavailable model`. OpenCode's own console login is an OAuth device flow, but Pi 1.3.0 has no equivalent
for these providers, so Pi uses the API key.

**Headroom.** `local.headroom.pi.providers.opencode-go.enable` enables the built-in Go
provider adapter. Codex routing is disabled on Razer and enabled separately on Framework.
`dotfiles/pi/extensions/headroom-providers.ts` registers Go with the proxy's loopback `/v1`
as `baseUrl` and `x-headroom-base-url` set to the upstream base without `/v1`.
Models on the Anthropic protocol get the bare proxy as their own base, because that
client appends `/v1/messages` itself. Enabled adapters are required in native children.
LLM Platform routing has its own `providers.llm-platform.enable` switch and is off on Razer.
`checks.pi-headroom-providers` runs real Pi through the real proxy against a loopback
gateway, including missing/stopped-proxy refusals.

Limits: `checks.pi-razer` verifies the OpenAI-compatible models Razer's roles use; `checks.pi-headroom-providers`
sends one model per protocol (Responses, Anthropic, Google) through the real proxy and checks the path the gateway
receives, not a completed reply. Headroom renames `max_tokens` to
`max_completion_tokens`, so confirm once after `/login` that the gateway honours the output cap (see `TODO.md`).
Local llama-cpp is not a Pi provider (8k context,
started by hand).

## Tuios

Nix generates upstream's unmodified Pi extension during the build and links it
into the configured Pi agent directory. It reports working/idle, blocking native
questions/confirmations and stable session identity. A separate bounded companion
corrects upstream's unconditional `done` after provider errors/interruption, only
for the same pane/session while it still reports `done`. Native headless children
do not claim the parent's pane. Detailed child/cost metadata and direct Inbox
answers are **not** claimed; answer in Pi's own UI.

## Verify or revisit

```sh
rtk nix eval .#homeConfigurations.cachyos-framework13.activationPackage.drvPath
rtk nix eval .#nixosConfigurations.razer14.config.system.build.toplevel.drvPath
rtk nix build --no-link .#homeConfigurations.cachyos-framework13.activationPackage
just check-pi                       # every pi-* check: real Pi against scripted providers
just check-pi ui-opencode checkpoints   # or only the named ones
just pi-preview                     # the scripted-session screenshots of the opencode skin, linked at /tmp/pi-ui
rtk nix build --no-link .#checks.x86_64-linux.configuration-contract .#checks.x86_64-linux.nix-format
```

`checks/default.nix` lists the Pi checks; `modules/home-manager/pi/README.md` maps the modules and says how to add a
feature. `pi-settings-schema` validates the generated `settings.json` and `models.json` against Pi's own schemas.

`tests/pi/mcp-fixture.nix` plus `tests/pi/run-mcp-fixture.py` exercise real memory,
Serena and the code-graph watcher in disposable state; Serena's first isolated
startup may fetch its existing uvx dependency environment. The fixture supplies
only synthetic credentials and uses fixed-hash offline memory-model files.
See `TODO.md` for upstream adapter/pin removal gates.

Synthetic checks are not proof of WARP access, production quota/schema behavior,
browser OAuth consent, or live Tuios restore. Test those separately after authorized
activation; never restart the current daemon as an installation check.

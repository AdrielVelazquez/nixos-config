  ## Keep AI-generated plans out of Git
  - Never stage, commit, or push AI-generated planning documents, regardless of location. This includes implementation plans and planning-stage design/specification documents.
  - Treat `docs/superpowers/` and `docs/plans/` as local-only planning directories. Never add their contents to Git or force-add ignored planning files.
  - This rule takes precedence over any skill or workflow instruction to commit a plan, design, or other planning artifact.
  - Implementation documentation and verified project learnings remain allowed; do not confuse them with planning artifacts.
  - Do not delete existing tracked planning documents or rewrite Git history unless separately requested.

  ## Commit completed units of work
  - When an isolated unit of work is finished and verified, commit it before handoff.
  - On a git worktree or a new (non-`main`) branch: commit automatically.
  - On `main`: ask before committing (use the `question` tool) and do not commit without approval.
  - Stage only the files belonging to that unit; never stage unrelated dirty work.

  ## Verify the target first
  - Before making changes, identify the exact target config and the machine/OS required to validate it.
  - Do not assume the edited path name matches the flake output or the machine that must run the verification command.
  - State this explicitly before editing: `Target config: <name>. Validation host: <machine/OS>. Planned verification: <command>.`
  ## Prefer upstream fixes
  - If an issue appears to come from upstream, first check whether it is already fixed upstream.
  - If the repo uses flakes, update the relevant flake input or `flake.lock` first. If the repo does not use flakes, update the channel first.
  - If the fix is not in the pinned version, prefer an upstream PR commit or a commit already merged upstream before writing a local patch.
  - If the repo has its own nixpkgs fork, ask whether the change should be made there and consumed by commit hash instead of patching locally.
  - Only write a local patch when those options fail. Keep it minimal and put it in a separate file named `{package}-path-{fix-reason}.nix`.
  ## Keep flake updates targeted
  - Prefer targeted lock updates such as `nix flake lock --update-input <input>` or the current equivalent command.
  - Do not broad-update `flake.lock` unless explicitly asked.
  - If unrelated lock-file churn appears, call it out before continuing.
  ## Handle new Nix files during eval
  - New files imported by flakes must be added to the Git index before `nix eval`, because flakes ignore untracked files.
  - Stage only the exact new files required for eval. Do not stage unrelated dirty work.
  ## Always validate with eval
  - After every Nix change, run a matching `nix eval` against the exact target output before claiming success.
  - Preferred eval targets:
    NixOS: `nix eval .#nixosConfigurations.<host>.config.system.build.toplevel.drvPath`
    Darwin: `nix eval .#darwinConfigurations.<host>.config.system.build.toplevel.drvPath`
    Home Manager: `nix eval .#homeConfigurations.<config>.activationPackage.drvPath`
    system-manager: eval the matching `systemConfigs.<config>` output before running `system-manager switch`
  - When practical, follow eval with the matching dry-run/build/test command. Eval is the minimum bar, not the whole test plan. This might not be pratical for hosts that have cuda or other components that take too long to build
  - For CUDA-heavy or otherwise expensive hosts, exact `nix eval` is acceptable as the minimum validation unless the user asks for a full build.

  ## Use scoped check sources
  - Define check inputs with `lib.fileset.toSource` in `checks/sources.nix`; do not pass the whole repository to a check or use `cd ${../.}` when the check needs only a subset.
  - Include every transitive local import, helper, fixture, and configuration file. Preserve relative directory layouts; keep a whole directory only when sibling imports, dynamic discovery, or forbidden-file checks require it.
  - Audit template-generated imports and working-directory-relative file reads as well as static imports; runtime fixtures can depend on files that a static import scan misses.
  - Keep repository-wide formatting and syntax checks filtered by the relevant file types, including newly added matching files.
  - Verify that unrelated edits preserve the check derivation while relevant code, test, fixture, and configuration edits invalidate it. Do not gain cache hits by dropping dependencies or disabling tests.

  ## Avoid Destructive Changes
  - `nix run` or `nixos-switch` are destructive and you should always confirm with user before running it. 
  - Always confirm before commands that change the running system, including `nixos-rebuild switch`, `nixos-rebuild boot`, `home-manager switch`, `darwin-rebuild switch`, `system-manager switch`, and `just switch*`.
  - `nix eval`, targeted `nix flake lock`, and read-only diagnostics are okay without confirmation.
  
  ## Prefer lightweight desktop architecture
  - For Niri and desktop shell changes, prefer small single-purpose services over large resident shells unless explicitly testing an alternative.
  - Before replacing Waybar, Mako, Swaybg, Fuzzel, or similar desktop components, capture current `ps`, `systemd-cgtop`, and GPU/VRAM evidence.
  - New desktop alternatives such as Noctalia should be available as modules but disabled per user/host unless explicitly requested.
  - Do not remove the existing Niri stack when adding an experimental alternative.
  
  ## Keep host-specific config in the right place
  - Keep Razer-specific GPU paths, render-device choices, brightness devices, dGPU behavior, and hardware workarounds in `users/adriel/default.nix` or `hosts/razer14`.
  - Put reusable app, service, and module behavior in `modules/home-manager/*`, `modules/system/*`, or `modules/system-manager/*`.
  
  ## Manage anything that changes behavior through Nix
  - Anything that changes how things work (app and service settings, keybindings, completions, generated config files, plugin or integration files) must be defined in this repo and applied through NixOS, Home Manager, or system-manager. Prefer Nix over every manual or imperative route.
  - Do not fix things by editing files under `~/.config`, or by running a tool's own set/install/setup commands that write to the user's home (for example `tuios set-config`, `tuios integration install`, `opencode mcp add`).
  - If a tool only offers such a command, find the matching Nix option, or generate the file in a derivation and link it with Home Manager (as `modules/home-manager/tuios.nix` does for its OpenCode plugin and zsh completion).
  - If something cannot be expressed in Nix, say so and ask before using a manual workaround. Record any exception that is kept in TODO.md.
  - Read-only diagnostics and throwaway test configs under `/tmp` are fine. Never write to the user's real config to test a change.
  
  ## Doing things outside the norm should generate a list of todos to return
  - Sometimes we will make changes that uses a specific commit instead of following unstable (or whatever my default for the flake is). A good example is this commit hash which installed 
    antigravity because it wasn't merged upstream. 3132681a66549d5b7becf24ac3717fa5483666ec 
  - Whenever we make exceptions like above, add it to TODO.md with the reason, upstream link or commit, how to check if it is obsolete, and the target config affected.
  - Review this TODO.md list whenever we make changes. Mostly to see if we can resolve these issues. Let's have this launch as a new subagent 
    to do the research. 
  - When resolving any of the todos, make sure to create a detailed changed. (Detail the original issue, Detail how you resolved it)
  - When resolving TODOs, always try to resolve by getting closer to the default flake input, usually `nixos-unstable`. If a broad exception carries multiple fixes and `nixos-unstable` now has one of them, move that resolved part back to the main input and keep only the still-missing fix as a smaller exception. For example, if something is fixed on a feature branch and later merged into master, use the upstream master commit instead of the feature branch; once it reaches `nixos-unstable`, use the main `nixpkgs` input.
  
  ## Measure performance changes
  - For performance work, capture the current top CPU/RAM/cgroup/GPU state before tuning.
  - After changes, compare the same commands rather than relying on intuition.
  ## Secrets and SOPS
  - When dealing with secrets, always confirm that it won't accidentally end up in the nix store
  - When dealing with anything that might be sensitive information, always prefer to use sops and write to the secrets_enc.yaml file 


<!-- rtk-instructions -->
# RTK (Rust Token Killer) - Token-Optimized Commands

When running shell commands, **always prefix with `rtk`**. This reduces context
usage by 60-90% with zero behavior change. If rtk has no filter for a command,
it passes through unchanged — so it is always safe to use.

## Key Commands
```bash
# Git (59-80% savings)
rtk git status          rtk git diff            rtk git log

# Files & Search (60-75% savings)
rtk ls <path>           rtk read <file>         rtk grep <pattern>
rtk find <pattern>      rtk diff <file>

# Test (90-99% savings) — shows failures only
rtk pytest tests/       rtk cargo test          rtk test <cmd>

# Build & Lint (80-90% savings) — shows errors only
rtk tsc                 rtk lint                rtk cargo build
rtk prettier --check    rtk mypy                rtk ruff check

# Analysis (70-90% savings)
rtk err <cmd>           rtk log <file>          rtk json <file>
rtk summary <cmd>       rtk deps                rtk env

# GitHub (26-87% savings)
rtk gh pr view <n>      rtk gh run list         rtk gh issue list

# Infrastructure (85% savings)
rtk docker ps           rtk kubectl get         rtk docker logs <c>

# Package managers (70-90% savings)
rtk pip list            rtk pnpm install        rtk npm run <script>
```

## Rules
- In command chains, prefix each segment: `rtk git add . && rtk git commit -m "msg"`
- For debugging, use raw command without rtk prefix
- `rtk proxy <cmd>` runs command without filtering but tracks usage
<!-- /rtk-instructions -->


<!-- headroom:memory-instructions -->
## Memory

Use the `headroom_memory` MCP server for persistent cross-session knowledge.

**Before** answering questions about prior decisions, conventions, project context,
architecture, user preferences, org info, codenames, debugging history, or anything
from past sessions — call `memory_search` first.

**After** making durable decisions, discovering conventions, or learning important
facts — call `memory_save` to persist them for future sessions.

Memory is your first source of truth for anything not visible in the current conversation.

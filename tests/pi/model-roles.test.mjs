import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, writeFileSync, readFileSync, statSync, symlinkSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
const host = process.env.PI_TEST_PACKAGE_DIR;
assert.ok(host, 'PI_TEST_PACKAGE_DIR must identify real Pi');
const { createJiti } = await import(pathToFileURL(`${host}/node_modules/jiti/lib/jiti.mjs`));
const jiti = createJiti(import.meta.url, { alias: {
  '@earendil-works/pi-coding-agent': `${host}/dist/index.js`,
  '@earendil-works/pi-tui': `${host}/node_modules/@earendil-works/pi-tui/dist/index.js`,
} });
const { createModelRoles, parseConfig } = await jiti.import(resolve('dotfiles/pi/extensions/model-roles.ts'));
const dirs = [];
function fixture(options = {}, flags = {}) {
  const dir = mkdtempSync(join(tmpdir(), 'pi-model-roles-')); dirs.push(dir);
  process.env.PI_CODING_AGENT_DIR = dir;
  const handlers = new Map(), commands = new Map(), shortcuts = new Map(), virtual = new Map(), warnings = [], entries = [], calls = [], statuses = new Map();
  let tools = ['read', 'write', 'bash', 'question', 'ast_grep_run', 'fetch_content'];
  let thinking = 'high';
  let name;
  const usage = { percent: 0 };
  const models = ['primary', 'small', 'strong'].map(id => ({ provider: 'fixture', id, input: ['text'], reasoning: true }));
  const ctx = { mode: 'tui', hasUI: true, ui: { notify: (...args) => warnings.push(args), setStatus: (key, value) => value === undefined ? statuses.delete(key) : statuses.set(key, value), setWidget() {} },
    model: { provider: 'roles', id: 'auto' }, getContextUsage: () => ({ tokens: usage.percent * 2000, contextWindow: 200000, percent: usage.percent }),
    sessionManager: { getBranch: () => entries, getSessionId: () => 'parent', getSessionName: () => name },
    modelRegistry: { getAvailable: () => models, find: (p, id) => p === 'roles' ? { provider: p, id } : models.find(m => m.provider === p && m.id === id),
      streamSimple: (model, context, options) => { calls.push({ model, context, options }); return { result: async () => ({ stopReason: 'stop', content: [{ type: 'text', text: 'Useful result' }] }) }; } } };
  const pi = { on: (name, fn) => handlers.set(name, fn), registerCommand: (name, command) => commands.set(name, command), registerFlag() {}, getFlag: name => flags[name],
    registerVirtualModel: value => virtual.set(value.id, value), registerShortcut: (name, value) => shortcuts.set(name, value),
    getThinkingLevel: () => thinking, setThinkingLevel: level => { const previousLevel = thinking; thinking = level; handlers.get('thinking_level_select')?.({ level, previousLevel }, ctx); }, getActiveTools: () => [...tools], setActiveTools: value => { tools = value; }, setModel: async model => { ctx.model = model; return true; },
    appendEntry: (customType, data) => entries.push({ type: 'custom', customType, data }), sendUserMessage() {}, sendMessage() {}, setSessionName: value => { name = value; } };
  createModelRoles(pi, { modelRoles: { default: 'fixture/primary:high', smol: 'fixture/small:low', slow: 'fixture/strong:high', plan: '@slow', tiny: '@smol' }, autoTitle: false, ...options });
  return { dir, ctx, pi, handlers, commands, shortcuts, virtual, warnings, entries, calls, statuses, usage, get tools() { return tools; } };
}
test('factory wires every real consumer, flags and non-conflicting shortcut', () => {
  const f = fixture();
  for (const name of ['models', 'role', 'use-role', 'plan', 'slow', 'build', 'commit', 'advisor', 'memory', 'widget', 'role-agents']) assert.ok(f.commands.has(name), name);
  assert.ok(f.shortcuts.has('shift+tab')); assert.ok(f.shortcuts.has('ctrl+shift+u')); assert.ok(f.virtual.has('auto'));
});
test('plan defaults soft; build returns default role', async () => {
  const f = fixture(); await f.handlers.get('session_start')({}, f.ctx);
  const before = f.tools;
  await f.commands.get('plan').handler('', f.ctx); assert.deepEqual(f.tools, before);
  assert.equal(f.handlers.get('tool_call')({ toolName: 'write' }, f.ctx), undefined);
  assert.match(f.handlers.get('before_agent_start')({ systemPrompt: 'BASE' }, f.ctx).systemPrompt, /planning/i);
  assert.equal(f.virtual.get('auto').route({ reason: 'user' }, f.ctx).model.id, 'strong');
  await f.commands.get('build').handler('', f.ctx);
  assert.equal(f.virtual.get('auto').route({ reason: 'user' }, f.ctx).model.id, 'primary');
});
test('Shift+Tab cycles Build and Plan, with the thinking defaults of each role', async () => {
  const f = fixture({ modelRoles: { default: 'fixture/primary:medium', plan: 'fixture/strong:xhigh' } });
  await f.handlers.get('session_start')({}, f.ctx);
  assert.equal(f.pi.getThinkingLevel(), 'medium');
  await f.shortcuts.get('shift+tab').handler(f.ctx);
  assert.equal(f.virtual.get('auto').route({ reason: 'user' }, f.ctx).model.id, 'strong');
  assert.equal(f.pi.getThinkingLevel(), 'xhigh');
  await f.shortcuts.get('shift+tab').handler(f.ctx);
  assert.equal(f.virtual.get('auto').route({ reason: 'user' }, f.ctx).model.id, 'primary');
  assert.equal(f.pi.getThinkingLevel(), 'medium');
});
test('native thinking selection overrides a role default for actual requests and survives reload, but mode changes reset it', async () => {
  const f = fixture({ modelRoles: { default: 'fixture/primary:medium', plan: 'fixture/strong:xhigh' } });
  await f.handlers.get('session_start')({}, f.ctx);
  f.pi.setThinkingLevel('low');
  const route = f.virtual.get('auto').route({ reason: 'user', thinkingLevel: f.pi.getThinkingLevel() }, f.ctx);
  assert.equal(route.thinkingLevel, 'low', 'the outgoing request honours the native selection');
  const continued = f.virtual.get('auto').route({ reason: 'continuation', previous: route }, f.ctx);
  assert.equal(continued.thinkingLevel, 'low', 'continuations retain the selected thinking level');
  await f.handlers.get('session_start')({ reason: 'reload' }, f.ctx);
  assert.equal(f.virtual.get('auto').route({ reason: 'user' }, f.ctx).thinkingLevel, 'low');
  await f.commands.get('plan').handler('', f.ctx);
  assert.equal(f.virtual.get('auto').route({ reason: 'user' }, f.ctx).thinkingLevel, 'xhigh');
  await f.commands.get('build').handler('', f.ctx);
  assert.equal(f.virtual.get('auto').route({ reason: 'user' }, f.ctx).thinkingLevel, 'medium');
  f.ctx.model = { provider: 'fixture', id: 'primary' };
  f.pi.setThinkingLevel('off');
  assert.equal(f.virtual.get('auto').route({ reason: 'user' }, f.ctx).thinkingLevel, 'medium', 'physical-model changes do not override role thinking');
});
test('direct consumers retain their configured thinking and do not replace the interactive role status', async () => {
  const f = fixture(); await f.handlers.get('session_start')({}, f.ctx);
  assert.equal(f.statuses.get('model-roles'), 'default → fixture/primary • high', 'startup publishes the active role and resolved model');
  f.pi.setThinkingLevel('low');
  assert.equal(f.statuses.get('model-roles'), 'default → fixture/primary • low', 'thinking selection updates the published status');
  await f.commands.get('advisor').handler('Review this change', f.ctx);
  assert.equal(f.calls.at(-1).options.reasoning, 'high', 'the advisor keeps its suffix thinking');
  assert.equal(f.statuses.get('model-roles'), 'default → fixture/primary • low', 'consumer routing must not change the Build label');
});
test('role status tracks mode switches, direct role models, explicit physical models and /role edits', async () => {
  const f = fixture({ modelRoles: { default: 'fixture/primary:medium', plan: 'fixture/strong:xhigh', slow: 'fixture/strong:high', smol: 'fixture/small:off' } });
  await f.handlers.get('session_start')({}, f.ctx);
  assert.equal(f.statuses.get('model-roles'), 'default → fixture/primary • medium');
  await f.shortcuts.get('shift+tab').handler(f.ctx);
  assert.equal(f.statuses.get('model-roles'), 'plan → fixture/strong • xhigh');
  await f.commands.get('build').handler('', f.ctx);
  assert.equal(f.statuses.get('model-roles'), 'default → fixture/primary • medium');
  f.ctx.model = { provider: 'roles', id: 'slow' };
  f.handlers.get('model_select')({ model: f.ctx.model, previousModel: { provider: 'roles', id: 'auto' }, source: 'set' }, f.ctx);
  assert.equal(f.statuses.get('model-roles'), 'slow → fixture/strong • high', 'direct virtual role selection publishes its target');
  f.ctx.model = { provider: 'fixture', id: 'small' };
  f.handlers.get('model_select')({ model: f.ctx.model, previousModel: { provider: 'roles', id: 'slow' }, source: 'set' }, f.ctx);
  assert.equal(f.statuses.get('model-roles'), 'role: default', 'explicit physical model clears routed model from status');
  f.ctx.model = { provider: 'roles', id: 'auto' };
  f.handlers.get('model_select')({ model: f.ctx.model, previousModel: { provider: 'fixture', id: 'small' }, source: 'set' }, f.ctx);
  assert.equal(f.statuses.get('model-roles'), 'default → fixture/primary • medium', 'returning to roles/auto restores routed status');
  await f.commands.get('role').handler('default fixture/small:off', f.ctx);
  assert.equal(f.statuses.get('model-roles'), 'default → fixture/small • off', '/role updates the published status immediately');
  assert.equal(f.pi.getThinkingLevel(), 'off', '/role syncs thinking when no manual override is active');
});
test('a user thinking override does not replace a configured retry fallback level', async () => {
  const f = fixture({ retry: { modelFallback: true, cooldownMs: 60000, fallbackChains: { default: ['fixture/small:off'] } } });
  await f.handlers.get('session_start')({}, f.ctx);
  f.pi.setThinkingLevel('low');
  const first = f.virtual.get('auto').route({ reason: 'user' }, f.ctx);
  assert.equal(first.thinkingLevel, 'low');
  const fallback = f.virtual.get('auto').route({ reason: 'retry', state: first.state, failed: { ...first, message: { errorMessage: '503 unavailable' } } }, f.ctx);
  assert.equal(fallback.model.id, 'small');
  assert.equal(fallback.thinkingLevel, 'off');
  assert.equal(f.virtual.get('auto').route({ reason: 'user', state: fallback.state }, f.ctx).thinkingLevel, 'off', 'a cooldown fallback keeps its explicit thinking');
});
test('custom planning instructions are scoped to plan mode without changing tool permissions', async () => {
  const instructions = 'Ground every claim in inspected code.\nResolve decisions and specify verification.';
  const f = fixture({ planMode: { instructions } });
  await f.handlers.get('session_start')({}, f.ctx);
  const before = f.tools;
  assert.equal(f.handlers.get('before_agent_start')({ systemPrompt: 'BASE' }, f.ctx), undefined);
  await f.commands.get('plan').handler('', f.ctx);
  const prompt = f.handlers.get('before_agent_start')({ systemPrompt: 'BASE' }, f.ctx).systemPrompt;
  assert.ok(prompt.startsWith('BASE\n\nPlanning mode:'));
  assert.ok(prompt.endsWith(`\n\n${instructions}`));
  assert.deepEqual(f.tools, before);
  assert.equal(f.handlers.get('tool_call')({ toolName: 'write' }, f.ctx), undefined);
  await f.commands.get('build').handler('', f.ctx);
  assert.equal(f.handlers.get('before_agent_start')({ systemPrompt: 'BASE' }, f.ctx), undefined);
});
test('custom planning instructions retain the explicit read-only guard', async () => {
  const f = fixture({ planMode: { readOnly: true, instructions: 'Require a decision-complete plan.' } });
  await f.handlers.get('session_start')({}, f.ctx);
  await f.commands.get('plan').handler('', f.ctx);
  const prompt = f.handlers.get('before_agent_start')({ systemPrompt: 'BASE' }, f.ctx).systemPrompt;
  assert.match(prompt, /Read-only planning mode: investigate and design; do not modify files or execute commands\./);
  assert.ok(prompt.endsWith('\n\nRequire a decision-complete plan.'));
  assert.equal(f.handlers.get('tool_call')({ toolName: 'write' }, f.ctx).block, true);
});
test('planning instruction parsing preserves text, accepts empty defaults and rejects non-strings', () => {
  for (const instructions of ['', 'Investigate first.\nThen specify verification.']) {
    assert.equal(parseConfig(JSON.stringify({ planMode: { instructions } })).planMode.instructions, instructions);
  }
  for (const instructions of [null, 3, false, [], {}]) {
    assert.throws(() => parseConfig(JSON.stringify({ planMode: { instructions } })), /planMode.instructions/);
  }
});
test('planning instructions survive overlay merge and session reload', async () => {
  const f = fixture({ planMode: { instructions: 'Use the managed planning rubric.' } });
  writeFileSync(join(f.dir, 'model-roles.user.json'), JSON.stringify({ planMode: { readOnly: true } }));
  await f.handlers.get('session_start')({}, f.ctx);
  await f.commands.get('plan').handler('', f.ctx);
  await f.handlers.get('session_start')({}, f.ctx);
  const prompt = f.handlers.get('before_agent_start')({ systemPrompt: 'BASE' }, f.ctx).systemPrompt;
  assert.match(prompt, /Read-only planning mode/);
  assert.ok(prompt.endsWith('\n\nUse the managed planning rubric.'));
});
test('explicit read-only plan allows question, ast and fetch reads and restores tools on shutdown', async () => {
  const f = fixture({ planMode: { readOnly: true } }); await f.handlers.get('session_start')({}, f.ctx);
  const before = f.tools; await f.commands.get('plan').handler('', f.ctx);
  assert.deepEqual(f.tools, ['read', 'question', 'ast_grep_run', 'fetch_content']);
  assert.equal(f.handlers.get('tool_call')({ toolName: 'write' }, f.ctx).block, true);
  await f.handlers.get('session_shutdown')({}, f.ctx); assert.deepEqual(f.tools, before);
});
test('CLI flag is process-only; validated role edit writes private overlay, not defaults', async () => {
  const f = fixture({}, { smol: 'fixture/strong:off' }); await f.handlers.get('session_start')({}, f.ctx);
  assert.equal(f.virtual.get('smol').route({ reason: 'user' }, f.ctx).model.id, 'strong');
  await f.commands.get('role').handler('research fixture/small:low', f.ctx);
  const path = join(f.dir, 'model-roles.user.json');
  assert.equal(statSync(path).mode & 0o777, 0o600);
  assert.deepEqual(JSON.parse(readFileSync(path)), { modelRoles: { research: 'fixture/small:low' } });
  await assert.rejects(f.commands.get('role').handler('research @research', f.ctx), /cycle/);
});
test('invalid overlay is ignored once without losing immutable defaults across reload', async () => {
  const f = fixture(); writeFileSync(join(f.dir, 'model-roles.user.json'), JSON.stringify({ modelRoles: { default: 'bad:auto' } }));
  await f.handlers.get('session_start')({}, f.ctx); await f.handlers.get('session_start')({}, f.ctx);
  assert.equal(f.warnings.length, 1);
  assert.match(f.warnings[0][0], /overlay.*ignored/i);
  assert.equal(f.virtual.get('auto').route({ reason: 'user' }, f.ctx).model.id, 'primary');
});
test('overlay parser rejects malformed selectors and unsupported settings', () => {
  for (const value of [{ modelRoles: { a: 'fixture/nope:auto' } }, { retry: { fallbackChains: { default: [7] } } }, { cycleOrder: ['bad role'] }, { autoTitle: 'yes' }, { compactionRole: 3 }, { autoTitleRefreshPercent: 101 }, { autoTitleRefreshPercent: 'high' }]) assert.throws(() => parseConfig(JSON.stringify(value)));
});
test('task export never writes through managed agent symlinks', async () => {
  const f = fixture({ agents: { build: { description: 'Build', prompt: 'Build.' } } });
  const { mkdirSync } = await import('node:fs'); mkdirSync(join(f.dir, 'agents'));
  const managed = join(f.dir, 'immutable.md'); writeFileSync(managed, 'MANAGED'); symlinkSync(managed, join(f.dir, 'agents/build.md'));
  await f.handlers.get('session_start')({}, f.ctx); await f.commands.get('role-agents').handler('', f.ctx);
  assert.equal(readFileSync(managed, 'utf8'), 'MANAGED');
  assert.match(readFileSync(join(f.dir, 'model-roles-agents/build.md'), 'utf8'), /model: "fixture\/primary"/);
});
test.after(() => { for (const dir of dirs) rmSync(dir, { recursive: true, force: true }); });
test('cyclic overlay is ignored atomically with one warning', async () => {
  const f = fixture(); writeFileSync(join(f.dir, 'model-roles.user.json'), JSON.stringify({ modelRoles: { default: '@loop', loop: '@default' } }));
  await f.handlers.get('session_start')({}, f.ctx);
  assert.equal(f.warnings.length, 1);
  assert.equal(f.virtual.get('auto').route({ reason: 'user' }, f.ctx).model.id, 'primary');
});
test('models command is harmless in headless mode', async () => {
  const f = fixture(); f.ctx.hasUI = false;
  await f.handlers.get('session_start')({}, f.ctx);
  await f.commands.get('models').handler('', f.ctx);
  assert.match(f.warnings.at(-1)[0], /interactive|TUI/i);
});
test('auxiliary commands consume their assigned models without changing conversation mode', async () => {
  const f = fixture({ modelRoles: { default: 'fixture/primary:high', smol: 'fixture/small:low', advisor: 'fixture/strong:high' } });
  await f.handlers.get('session_start')({}, f.ctx);
  for (const role of ['commit', 'advisor', 'memory', 'widget']) await f.commands.get(role).handler('Explicit task', f.ctx);
  assert.deepEqual(f.calls.map(call => call.model.id), ['small', 'strong', 'small', 'small']);
  assert.equal(f.virtual.get('auto').route({ reason: 'user' }, f.ctx).model.id, 'primary');
  assert.equal(JSON.parse(readFileSync(join(f.dir, 'model-roles.memory.json'))).notes, 'Useful result');
  assert.equal(statSync(join(f.dir, 'model-roles.memory.json')).mode & 0o777, 0o600);
});
test('automatic title consumes tiny without changing the native selected model', async () => {
  const f = fixture({ autoTitle: true });
  f.entries.push({ type: 'message', message: { role: 'user', content: 'Task' } });
  await f.handlers.get('session_start')({}, f.ctx);
  await f.handlers.get('agent_end')({ messages: [{ role: 'assistant', stopReason: 'stop' }] }, f.ctx);
  assert.equal(f.calls.length, 1); assert.equal(f.calls[0].model.id, 'small');
  assert.equal(f.calls[0].options.reasoning, 'low');
});
test('automatic title refreshes once from the whole conversation at the threshold', async () => {
  const f = fixture({ autoTitle: true, autoTitleRefreshPercent: 50 });
  const run = () => f.handlers.get('agent_end')({ messages: [{ role: 'assistant', stopReason: 'stop' }] }, f.ctx);
  f.entries.push({ type: 'message', message: { role: 'user', content: 'Fix login' } });
  await f.handlers.get('session_start')({}, f.ctx);
  f.usage.percent = 10; await run(); assert.equal(f.calls.length, 1);
  f.entries.push({ type: 'message', message: { role: 'user', content: 'Move billing to Stripe' } });
  f.usage.percent = 30; await run(); assert.equal(f.calls.length, 1);
  f.usage.percent = 55; await run(); assert.equal(f.calls.length, 2);
  assert.match(f.calls[1].context.messages[0].content, /Fix login[\s\S]*Stripe/);
  f.usage.percent = 80; await run(); assert.equal(f.calls.length, 2);
  assert.deepEqual(f.entries.filter(e => e.customType === 'model-roles-title').map(e => e.data.stage), ['initial', 'refresh']);
});
test('a /name rename or a null threshold keeps the automatic title', async () => {
  const renamed = fixture({ autoTitle: true, autoTitleRefreshPercent: 50 });
  renamed.entries.push({ type: 'message', message: { role: 'user', content: 'Fix login' } });
  await renamed.handlers.get('session_start')({}, renamed.ctx);
  renamed.usage.percent = 10; await renamed.handlers.get('agent_end')({ messages: [{ role: 'assistant', stopReason: 'stop' }] }, renamed.ctx);
  renamed.pi.setSessionName('My name');
  renamed.usage.percent = 60; await renamed.handlers.get('agent_end')({ messages: [{ role: 'assistant', stopReason: 'stop' }] }, renamed.ctx);
  assert.equal(renamed.calls.length, 1);
  const disabled = fixture({ autoTitle: true, autoTitleRefreshPercent: null });
  disabled.entries.push({ type: 'message', message: { role: 'user', content: 'Fix login' } });
  await disabled.handlers.get('session_start')({}, disabled.ctx);
  disabled.usage.percent = 10; await disabled.handlers.get('agent_end')({ messages: [{ role: 'assistant', stopReason: 'stop' }] }, disabled.ctx);
  disabled.usage.percent = 90; await disabled.handlers.get('agent_end')({ messages: [{ role: 'assistant', stopReason: 'stop' }] }, disabled.ctx);
  assert.equal(disabled.calls.length, 1);
});
test('/retitle regenerates from the whole conversation even after a /name rename', async () => {
  const f = fixture({ autoTitle: true, autoTitleRefreshPercent: 50 });
  f.entries.push({ type: 'message', message: { role: 'user', content: 'Fix login' } });
  await f.handlers.get('session_start')({}, f.ctx);
  f.entries.push({ type: 'message', message: { role: 'user', content: 'Move billing to Stripe' } });
  f.pi.setSessionName('My name');
  await f.commands.get('retitle').handler('', f.ctx);
  assert.equal(f.calls.length, 1);
  assert.match(f.calls[0].context.messages[0].content, /Fix login[\s\S]*Stripe/);
  assert.deepEqual(f.entries.filter(e => e.customType === 'model-roles-title').map(e => e.data.stage), ['manual']);
});
test('/retitle forwards the session ID for OpenCode session headers', async () => {
  const f = fixture({ autoTitle: true });
  f.entries.push({ type: 'message', message: { role: 'user', content: 'Fix login' } });
  await f.handlers.get('session_start')({}, f.ctx);
  await f.commands.get('retitle').handler('', f.ctx);
  assert.equal(f.calls.length, 1);
  assert.equal(f.calls[0].options.sessionId, 'parent');
});

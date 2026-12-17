import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';

const [fixturePath, catalogDir] = process.argv.slice(2);
const f = JSON.parse(readFileSync(fixturePath, 'utf8'));

assert.equal(f.llmPlatform, false, 'Razer must not enable the LLM Platform provider');
assert.equal(f.headroom, true, 'Razer Pi must run through Headroom');
assert.equal(f.routing, true, 'Razer Pi must use native subagent routing');
assert.equal(f.settings.defaultProvider, 'roles');
assert.equal(f.settings.defaultModel, 'auto');
// OpenCode Zen is not usable from Pi: its free models are refused for any client but OpenCode, and Go is the plan in use.
assert.deepEqual(f.providers, { 'opencode-go': 'https://opencode.ai/inference/go/v1' });
assert.deepEqual(f.providerRouting, { 'openai-codex': false, 'opencode-go': true, 'llm-platform': false });
assert.deepEqual(f.apiKeys, { 'opencode-go': 'opencodego_api_key' }, 'Razer must read the OpenCode key from its SOPS secret');
const keyFile = JSON.parse(readFileSync(f.modelsFile, 'utf8'));
assert.deepEqual(Object.keys(keyFile.providers).sort(), ['opencode-go']);
for (const provider of Object.values(keyFile.providers)) assert.match(provider.apiKey, /^!\S*\/bin\/cat \S*\/opencodego_api_key$/);
assert.ok(f.settings.extensions.some(path => path.endsWith('pi-headroom-providers.ts')), 'provider routing entry is not loaded');
assert.ok(['headroom', 'headroom-providers'].every(id => f.required.includes(id)), `required child extensions: ${f.required}`);
assert.ok(!f.required.includes('headroom-codex'), 'Razer must not install the Codex routing adapter');

const expectedRoles = {
  default: 'opencode-go/deepseek-v4.1-flash:low', plan: 'opencode-go/kimi-k3.1-pro:high', slow: 'opencode-go/kimi-k3.1-pro:max',
  smol: 'opencode-go/deepseek-v4.1-flash:low', commit: '@smol', widget: '@smol',
  tiny: 'opencode-go/hy4-flash:off', memory: '@tiny',
  task: 'opencode-go/deepseek-v4.1-flash:low', advisor: 'opencode-go/glm-5.3:high', vision: 'opencode-go/deepseek-v4.1-flash:high',
};
const expectedAgents = {
  build: 'opencode-go/deepseek-v4.1-flash:high', plan: '@plan', scout: 'opencode-go/deepseek-v4.1-flash:low',
  explore: 'opencode-go/mimo-v2.6-flash:off', title: '@tiny', reviewer: 'opencode-go/glm-5.3:high',
};
assert.deepEqual(f.roles, expectedRoles);
assert.deepEqual(f.taskAgents, expectedAgents);

const catalogs = new Map();
function catalog(provider) {
  if (!catalogs.has(provider)) {
    const data = JSON.parse(readFileSync(join(catalogDir, `${provider}.json`), 'utf8'));
    const models = {};
    for (const group of Object.values(data)) for (const [key, model] of Object.entries(group)) if (key.startsWith('chat:')) models[key.slice(5)] = model;
    catalogs.set(provider, models);
  }
  return catalogs.get(provider);
}
function resolve(selector, seen = []) {
  const [reference, level] = selector.split(',')[0].trim().split(':');
  if (reference.startsWith('@')) {
    const role = reference.slice(1);
    assert.ok(!seen.includes(role), `alias cycle through ${role}`);
    assert.ok(f.roles[role], `alias @${role} names an unset role`);
    const target = resolve(f.roles[role], [...seen, role]);
    return level ? { ...target, thinking: level } : target;
  }
  const slash = reference.indexOf('/');
  return { provider: reference.slice(0, slash), id: reference.slice(slash + 1), thinking: level };
}
// Live-verified routes through Headroom (proxy log 2026-12-16): openai-completions and openai-responses chat
// under the openai base, and anthropic-messages under its own base (the extension re-registers those models
// with the bare proxy). The declared route is the Go origin; the catalog base is a package subpath under it.
const routedApis = {
  'openai-completions': 'https://opencode.ai/inference/go/openai/v1',
  'openai-responses': 'https://opencode.ai/inference/go/openai/v1',
  'anthropic-messages': 'https://opencode.ai/inference/go/anthropic',
};
const goOrigin = f.providers['opencode-go'].replace(/\/v1$/, '');
function verify(label, selector) {
  const { provider, id, thinking } = resolve(selector);
  assert.ok(f.providers[provider], `${label}: provider ${provider} is not routed through Headroom`);
  const model = catalog(provider)[id];
  assert.ok(model, `${label}: ${provider}/${id} is not in Pi's catalog`);
  assert.ok(routedApis[model.api], `${label}: ${model.api} models are not verified through Headroom`);
  assert.equal(model.baseUrl, routedApis[model.api], `${label}: catalog base URL differs from the declared upstream`);
  assert.ok(model.baseUrl.startsWith(`${goOrigin}/`), `${label}: catalog base URL ${model.baseUrl} is not under the declared Go origin ${goOrigin}`);
  const map = model.thinkingLevelMap;
  if (thinking) assert.ok(!map || map[thinking] !== null, `${label}: ${provider}/${id} does not accept thinking level ${thinking}`);
  else assert.ok(!map, `${label}: ${provider}/${id} has thinking variants; give ${selector} an explicit level`);
  return model;
}
for (const [role, selector] of Object.entries(f.roles)) verify(`role ${role}`, selector);
for (const [agent, selector] of Object.entries(f.taskAgents)) verify(`agent ${agent}`, selector);
assert.ok(verify('vision', f.roles.vision).input.includes('image'), 'the vision role needs an image-capable model');

const glmFlash = ['opencode-go/glm-5.3-flash:low'], mimo = ['opencode-go/mimo-v2.6-flash:off'];
assert.equal(f.modelFallback, true, 'Razer must fall back when a model is rate limited, exhausted or overloaded');
assert.deepEqual(f.fallbackChains, {
  default: ['opencode-go/glm-5.3:low', 'opencode-go/kimi-k3.1-pro:low'],
  plan: ['opencode-go/glm-5.3:high', 'opencode-go/deepseek-v4.1-flash:high'],
  slow: ['opencode-go/glm-5.3:max', 'opencode-go/deepseek-v4.1-flash:max'],
  advisor: ['opencode-go/kimi-k3.1-pro:high', 'opencode-go/deepseek-v4.1-flash:high'],
  smol: glmFlash, commit: glmFlash, widget: glmFlash, tiny: mimo, memory: mimo,
  vision: ['opencode-go/kimi-k3.1-pro:low', 'opencode-go/glm-5.3-flash:low'],
});
for (const [key, chain] of Object.entries(f.fallbackChains)) {
  assert.ok(key === 'default' || key in f.roles, `fallback chain ${key} is not a role`);
  const primary = resolve(f.roles[key] ?? f.roles.default);
  for (const selector of chain) {
    const candidate = verify(`fallback ${key}`, selector), target = resolve(selector);
    assert.notEqual(`${target.provider}/${target.id}`, `${primary.provider}/${primary.id}`, `fallback ${key} is its own primary`);
    if (key === 'vision') assert.ok(candidate.input.includes('image'), 'the vision fallback must accept images');
  }
}

assert.match(f.agents.build, /model: opencode-go\/deepseek-v4\.1-flash\nthinking: high/);
assert.match(f.agents.plan, /model: opencode-go\/kimi-k3\.1-pro\nthinking: high/);
assert.match(f.agents.scout, /model: opencode-go\/deepseek-v4\.1-flash\nthinking: low/);
assert.match(f.agents.explore, /model: opencode-go\/mimo-v2\.6-flash\nthinking: off/);
assert.match(f.agents.title, /model: opencode-go\/hy4-flash\nthinking: off/);
assert.match(f.agents.reviewer, /model: opencode-go\/glm-5\.3\nthinking: high/);

// Every configured selector must be a paid Go model: no Zen (`opencode/...`), `-free`, or `-contributor` models.
const selectors = [...Object.values(f.roles), ...Object.values(f.taskAgents), ...Object.values(f.fallbackChains).flat()];
for (const selector of selectors) assert.ok(/^(@\w+|opencode-go\/[^/:]+(:\w+)?)$/.test(selector) && !selector.includes('-free') && !selector.includes('-contributor'), `${selector} is not a paid Go model`);

const everything = JSON.stringify({ settings: f.settings, agents: f.agents, mcp: readFileSync(f.mcpFile, 'utf8') });
for (const needle of ['llm-platform', 'llmplatform', 'snooguts']) assert.ok(!everything.includes(needle), `Razer's Pi configuration mentions ${needle}`);
console.log('PASS: Razer Pi roles resolve in the catalog at supported thinking levels, are routed through Headroom, and carry no LLM Platform configuration');

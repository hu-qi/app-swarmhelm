import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { stripTypeScriptTypes } from 'node:module';

function loadPureEts(relPath, exportsList) {
  const full = path.resolve(relPath);
  const src = fs.readFileSync(full, 'utf8').replace(/^import[\s\S]*?;\s*$/gm, '');
  const stripped = stripTypeScriptTypes(src, { mode: 'strip' }).replace(/\bexport\s+/g, '');
  const retObj = exportsList.map((name) => `${name}: typeof ${name} !== 'undefined' ? ${name} : null`).join(',\n');
  return new Function(`${stripped}\nreturn {\n${retObj}\n};`)();
}

const proto = loadPureEts('entry/src/main/ets/engine/protocol_adapter.ets', [
  'buildHealthRoute',
  'buildListAgentsRoute',
  'buildListSessionsRoute',
  'buildDispatchRoute',
  'buildAnswerRoute',
  'buildSwarmflowControlRoute',
  'parseClientEnvelope'
]);

const PORT = 19123;
const TOKEN = 'local-test-token-not-real';
const BASE = `http://127.0.0.1:${PORT}`;

const server = spawn('python3', ['tools/mock_gateway_server.py', '--port', String(PORT), '--token', TOKEN], {
  stdio: ['ignore', 'pipe', 'pipe']
});

async function waitForReady() {
  for (let i = 0; i < 30; i++) {
    try {
      const r = await fetch(`${BASE}/api/v1/health`);
      if (r.ok) return;
    } catch {
      // retry
    }
    await new Promise((r) => setTimeout(r, 100));
  }
  throw new Error('Mock Gateway server did not start in time');
}

try {
  await waitForReady();

  // 1. Health check (unauthenticated per upstream route)
  const healthRoute = proto.buildHealthRoute(BASE, '');
  const healthResp = await fetch(healthRoute.url, { method: healthRoute.method, headers: healthRoute.headers });
  assert.equal(healthResp.status, 200);
  const healthEnv = proto.parseClientEnvelope(await healthResp.text());
  assert.equal(healthEnv.ok, true);

  // 2. Auth enforcement
  const unauthAgents = proto.buildListAgentsRoute(BASE, 'wrong');
  const unauthResp = await fetch(unauthAgents.url, { method: unauthAgents.method, headers: unauthAgents.headers });
  assert.equal(unauthResp.status, 401);
  const unauthEnv = proto.parseClientEnvelope(await unauthResp.text());
  assert.equal(unauthEnv.ok, false);
  assert.equal(unauthEnv.errorCode, 'UNAUTHORIZED');

  // 3. Agents & Sessions
  const agentsRoute = proto.buildListAgentsRoute(BASE, TOKEN);
  const agentsResp = await fetch(agentsRoute.url, { method: agentsRoute.method, headers: agentsRoute.headers });
  assert.equal(agentsResp.status, 200);
  const agentsEnv = proto.parseClientEnvelope(await agentsResp.text());
  assert.equal(agentsEnv.ok, true);
  assert.ok(JSON.parse(agentsEnv.dataJson).agents.length >= 2);

  // 4. Dispatch task
  const dispatchRoute = proto.buildDispatchRoute(BASE, TOKEN, 'req_d1', 'sess_live_test', 'Audit REST routes', 'swarm');
  const dispatchResp = await fetch(dispatchRoute.url, {
    method: dispatchRoute.method,
    headers: dispatchRoute.headers,
    body: dispatchRoute.bodyJson
  });
  assert.equal(dispatchResp.status, 200);
  const dispatchEnv = proto.parseClientEnvelope(await dispatchResp.text());
  assert.equal(dispatchEnv.ok, true);
  assert.equal(JSON.parse(dispatchEnv.dataJson).session_id, 'sess_live_test');

  // 5. Approval answer
  const answerRoute = proto.buildAnswerRoute(BASE, TOKEN, 'req_a1', 'sess_live_test', 'int_42', 'approve_once', 'verified');
  const answerResp = await fetch(answerRoute.url, {
    method: answerRoute.method,
    headers: answerRoute.headers,
    body: answerRoute.bodyJson
  });
  assert.equal(answerResp.status, 200);
  const answerEnv = proto.parseClientEnvelope(await answerResp.text());
  assert.equal(answerEnv.ok, true);
  assert.equal(JSON.parse(answerEnv.dataJson).event_type, 'team.input.accepted');

  // 6. SwarmFlow pause/resume (requires run_id per live workswarm==0.2.11 handler)
  const pauseRoute = proto.buildSwarmflowControlRoute(BASE, TOKEN, 'sess_live_test', 'run_live_42', 'pause');
  const pauseResp = await fetch(pauseRoute.url, {
    method: pauseRoute.method,
    headers: pauseRoute.headers,
    body: pauseRoute.bodyJson
  });
  assert.equal(pauseResp.status, 200);
  const pauseEnv = proto.parseClientEnvelope(await pauseResp.text());
  assert.equal(pauseEnv.ok, true);
  assert.equal(JSON.parse(pauseEnv.dataJson).action, 'pause');

  console.log('Protocol contract verification PASSED (6/6 routes against mock_gateway_server.py)');
} finally {
  server.kill('SIGTERM');
}

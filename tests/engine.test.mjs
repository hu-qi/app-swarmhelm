import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { stripTypeScriptTypes } from 'node:module';

function loadPureEts(relPath, exportsList) {
  const full = path.resolve(relPath);
  const src = fs.readFileSync(full, 'utf8').replace(/^import[\s\S]*?;\s*$/gm, '');
  const stripped = stripTypeScriptTypes(src, { mode: 'strip' }).replace(/\bexport\s+/g, '');
  const retObj = exportsList.map((name) => `${name}: typeof ${name} !== 'undefined' ? ${name} : null`).join(',\n');
  const fn = new Function(`${stripped}\nreturn {\n${retObj}\n};`);
  return fn();
}

const proto = loadPureEts('entry/src/main/ets/engine/protocol_adapter.ets', [
  'JIUWENSWARM_UPSTREAM_TAG',
  'CONNECTION_ROLE_HEADER',
  'CONNECTION_ROLE_RPC',
  'isPrivateOrLoopbackHost',
  'validateGatewayUrl',
  'buildRestUrl',
  'buildWsUrl',
  'buildAuthHeaders',
  'isValidSkillApprovalAction',
  'buildHealthRoute',
  'buildDispatchRoute',
  'buildAnswerRoute',
  'buildSwarmflowControlRoute',
  'buildE2ARequest',
  'normalizeInteractionEvent',
  'computeReconnectDelayMs',
  'parseClientEnvelope',
  'parsePairingQr'
]);

const stateMod = loadPureEts('entry/src/main/ets/engine/swarm_state.ets', [
  'ingestInteractionEvent',
  'resolveApprovalIdempotent',
  'applyRunControl',
  'appendDispatchedRun',
  'computeSwarmStats',
  'formatDurationCompact',
  'formatTokensCompact'
]);

const mockMod = loadPureEts('entry/src/main/ets/engine/mock_gateway.ets', [
  'createDemoSnapshot',
  'createMockDispatchedRun'
]);

test('pinned upstream version and TLS-first URL validation', () => {
  assert.equal(proto.JIUWENSWARM_UPSTREAM_TAG, 'v0.2.11');
  assert.equal(proto.validateGatewayUrl('https://gw.example.com:19000/', false).normalizedUrl, 'https://gw.example.com:19000');
  assert.equal(proto.validateGatewayUrl('https://gw.example.com:19000/api/v1/', false).normalizedUrl, 'https://gw.example.com:19000');
  assert.equal(proto.validateGatewayUrl('http://gw.example.com:19000', true).errorCode, 'TLS_REQUIRED');
  assert.equal(proto.validateGatewayUrl('http://192.168.1.20:19000', false).errorCode, 'LAN_OPT_IN_REQUIRED');
  assert.equal(proto.validateGatewayUrl('http://192.168.1.20:19000', true).valid, true);
  assert.equal(proto.validateGatewayUrl('ws://localhost:19000', true).valid, true);
  assert.equal(proto.validateGatewayUrl('ftp://localhost:21', true).errorCode, 'SCHEME_UNSUPPORTED');
});

test('REST route builders and WS role headers match jiuwenswarm v0.2.11', () => {
  const health = proto.buildHealthRoute('https://gw.local:19000', 'tok123');
  assert.equal(health.method, 'GET');
  assert.equal(health.url, 'https://gw.local:19000/api/v1/health');
  assert.equal(health.headers.Authorization, 'Bearer tok123');

  const rpcHeaders = proto.buildAuthHeaders('tok123', true);
  assert.equal(rpcHeaders[proto.CONNECTION_ROLE_HEADER], proto.CONNECTION_ROLE_RPC);
  assert.equal(proto.buildWsUrl('https://gw.local:19000'), 'wss://gw.local:19000');

  const dispatch = proto.buildDispatchRoute('https://gw.local:19000', '', 'r1', 'sess_1', 'audit repo', 'swarm');
  assert.equal(dispatch.url, 'https://gw.local:19000/api/v1/chat/completions');
  const dBody = JSON.parse(dispatch.bodyJson);
  assert.equal(dBody.req_method, 'chat.send');
  assert.equal(dBody.params.mode, 'swarm');

  const answer = proto.buildAnswerRoute('https://gw.local:19000', '', 'r2', 'sess/1', 'int_9', 'approve_once', 'ok');
  assert.equal(answer.url, 'https://gw.local:19000/api/v1/chat/sess%2F1/actions/answer');
  const aBody = JSON.parse(answer.bodyJson);
  assert.equal(aBody.req_method, 'chat.user_answer');
  assert.equal(aBody.params.answers[0].action, 'approve_once');
  assert.equal(aBody.params.answers[0].note, 'ok');

  const ctrl = proto.buildSwarmflowControlRoute('https://gw.local:19000', '', 'sess_1', 'run_42', 'pause');
  assert.equal(ctrl.url, 'https://gw.local:19000/api/v1/sessions/sess_1/swarmflow/actions/pause');
  assert.equal(JSON.parse(ctrl.bodyJson).run_id, 'run_42');
});

test('interaction normalization and reconnect backoff', () => {
  const evt = proto.normalizeInteractionEvent(JSON.stringify({
    event_id: 'ev_1',
    session_id: 'sess_api_048',
    payload: {
      event_type: 'chat.client_tool_request',
      request_id: 'req_77',
      tool_name: 'shell_exec',
      command: 'git push --force origin main',
      agent_name: 'coder-02',
      title: 'Push rebased branch'
    }
  }));
  assert.equal(evt.ok, true);
  assert.equal(evt.kind, 'shell_exec');
  assert.equal(evt.risk, 'high');
  assert.equal(evt.requestId, 'req_77');

  const ignored = proto.normalizeInteractionEvent(JSON.stringify({ payload: { event_type: 'chat.delta' } }));
  assert.equal(ignored.ok, false);
  assert.equal(proto.normalizeInteractionEvent('{bad json').ok, false);

  assert.equal(proto.computeReconnectDelayMs(0), 1000);
  assert.equal(proto.computeReconnectDelayMs(2), 4000);
  assert.equal(proto.computeReconnectDelayMs(99), 30000);
});

test('state reducer enforces event dedupe, approval idempotency, and run controls', () => {
  const base = mockMod.createDemoSnapshot(1000000);
  const stats0 = stateMod.computeSwarmStats(base);
  assert.equal(stats0.waitingApprovalCount, 2);
  assert.equal(stats0.highRiskCount, 1);

  const dup = proto.normalizeInteractionEvent(JSON.stringify({
    event_id: 'chat.client_tool_request:req_901',
    session_id: 'sess_api_048',
    payload: {
      event_type: 'chat.client_tool_request',
      request_id: 'req_901',
      tool_name: 'shell_exec',
      command: 'git push --force'
    }
  }));
  const afterDup = stateMod.ingestInteractionEvent(base, dup, 1000500);
  assert.equal(afterDup.approvals.length, base.approvals.length);

  const fresh = proto.normalizeInteractionEvent(JSON.stringify({
    event_id: 'ev_new_999',
    session_id: 'sess_qa_051',
    payload: {
      event_type: 'harness.activate_interaction',
      interaction_id: 'int_999',
      tool_name: 'patch_file',
      target: 'ws_client.ts'
    }
  }));
  const afterFresh = stateMod.ingestInteractionEvent(base, fresh, 1001000);
  assert.equal(afterFresh.approvals.length, base.approvals.length + 1);
  assert.equal(afterFresh.runs.find((r) => r.sessionId === 'sess_qa_051').status, 'waiting');

  const resolved1 = stateMod.resolveApprovalIdempotent(afterFresh, 'apr_int_999', 'approved', 'approve_once', '', 1002000);
  assert.equal(resolved1.runs.find((r) => r.sessionId === 'sess_qa_051').status, 'running');
  const resolved2 = stateMod.resolveApprovalIdempotent(resolved1, 'apr_int_999', 'rejected', 'continue_without_overlay', '', 1003000);
  assert.equal(resolved2.approvals.find((a) => a.id === 'apr_int_999').status, 'approved');

  const paused = stateMod.applyRunControl(resolved1, 'run_test_flakiness', 'pause', 1004000);
  assert.equal(paused.runs.find((r) => r.id === 'run_test_flakiness').status, 'paused');
  const resumed = stateMod.applyRunControl(paused, 'run_test_flakiness', 'resume', 1005000);
  assert.equal(resumed.runs.find((r) => r.id === 'run_test_flakiness').status, 'running');

  const newRun = mockMod.createMockDispatchedRun('Verify offline mock', 'code', 'sess_new', 1006000);
  const dispatched = stateMod.appendDispatchedRun(resumed, newRun, null, 1006000);
  assert.equal(dispatched.runs[0].sessionId, 'sess_new');
  assert.equal(stateMod.formatDurationCompact(134), '02:14');
  assert.equal(stateMod.formatTokensCompact(14200), '14.2k');
});

test('parseClientEnvelope handles jiuwenswarm v0.2.11 ok, health, and error envelopes', () => {
  const health = proto.parseClientEnvelope(JSON.stringify({ ok: true }));
  assert.equal(health.ok, true);
  assert.equal(health.dataJson, '{}');

  const okEnv = proto.parseClientEnvelope(JSON.stringify({
    request_id: 'r_42',
    ok: true,
    data: { accepted: true, session_id: 'sess_1' }
  }));
  assert.equal(okEnv.ok, true);
  assert.equal(okEnv.requestId, 'r_42');
  assert.equal(JSON.parse(okEnv.dataJson).accepted, true);

  const errEnv = proto.parseClientEnvelope(JSON.stringify({
    request_id: 'r_43',
    ok: false,
    error: { code: 'INTERACTION_BAD_REQUEST', message: 'answers must not be empty', details: {} }
  }));
  assert.equal(errEnv.ok, false);
  assert.equal(errEnv.errorCode, 'INTERACTION_BAD_REQUEST');
  assert.equal(errEnv.errorMessage, 'answers must not be empty');

  const bad = proto.parseClientEnvelope('not-json');
  assert.equal(bad.ok, false);
  assert.equal(bad.errorCode, 'INVALID_JSON');
});

test('parsePairingQr parses JSON and plain TLS URLs while blocking insecure remote URLs', () => {
  const fromJson = proto.parsePairingQr(JSON.stringify({
    label: 'macmini-prod',
    url: 'https://gw.example.com:19000/',
    token: 'tok_abc',
    allowInsecureLan: false
  }));
  assert.equal(fromJson.valid, true);
  assert.equal(fromJson.label, 'macmini-prod');
  assert.equal(fromJson.url, 'https://gw.example.com:19000');
  assert.equal(fromJson.token, 'tok_abc');

  const fromUrl = proto.parsePairingQr('wss://gw.example.com:19000/api/v1');
  assert.equal(fromUrl.valid, true);
  assert.equal(fromUrl.url, 'wss://gw.example.com:19000');

  const badRemote = proto.parsePairingQr('http://public.example.com:19000');
  assert.equal(badRemote.valid, false);
  assert.equal(badRemote.errorCode, 'TLS_REQUIRED');

  const badJson = proto.parsePairingQr('{broken');
  assert.equal(badJson.valid, false);
  assert.equal(badJson.errorCode, 'INVALID_QR_JSON');
});

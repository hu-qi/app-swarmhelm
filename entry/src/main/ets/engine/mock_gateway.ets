import {
  AgentNode,
  ApprovalItem,
  ArtifactItem,
  GatewayEndpoint,
  SwarmMode,
  SwarmRun,
  SwarmStateSnapshot
} from '../model/SwarmTypes';

export function createDemoEndpoints(nowMs: number): Array<GatewayEndpoint> {
  return [
    {
      id: 'ep_demo_local',
      label: 'macmini-demo (Mock v0.2.11)',
      baseUrl: 'wss://demo.swarmhelm.local:19000',
      allowInsecureLan: false,
      isDemo: true,
      lastLatencyMs: 38,
      lastHealthyAt: nowMs
    }
  ];
}

export function createDemoSnapshot(nowMs: number): SwarmStateSnapshot {
  const runs: Array<SwarmRun> = [
    {
      id: 'run_api_migration',
      sessionId: 'sess_api_048',
      title: 'API doc migration & link audit',
      mode: 'swarm',
      status: 'waiting',
      leaderName: 'leader-01',
      workerCount: 3,
      progressPercent: 67,
      elapsedSec: 134,
      tokenCount: 14200,
      estimatedCostUsd: 0.42,
      summary: 'Two workers finished rewriting endpoint docs; coder-02 is waiting for git push approval.',
      updatedAt: nowMs - 15000
    },
    {
      id: 'run_test_flakiness',
      sessionId: 'sess_qa_051',
      title: 'Investigate flaky WS reconnect test',
      mode: 'code',
      status: 'running',
      leaderName: 'coder-01',
      workerCount: 2,
      progressPercent: 45,
      elapsedSec: 88,
      tokenCount: 8900,
      estimatedCostUsd: 0.24,
      summary: 'Replaying backoff timing under simulated 2s packet drops.',
      updatedAt: nowMs - 8000
    },
    {
      id: 'run_release_notes',
      sessionId: 'sess_work_044',
      title: 'Summarize v0.2.11 changelog',
      mode: 'work',
      status: 'completed',
      leaderName: 'writer-01',
      workerCount: 1,
      progressPercent: 100,
      elapsedSec: 52,
      tokenCount: 4100,
      estimatedCostUsd: 0.09,
      summary: 'Drafted concise release highlights covering REST routes and SSE stream behavior.',
      updatedAt: nowMs - 420000
    }
  ];

  const agents: Array<AgentNode> = [
    {
      id: 'ag_leader',
      name: 'leader-01',
      role: 'Planner',
      status: 'waiting',
      model: 'coordinator',
      currentTask: 'sess_api_048',
      sessionId: 'sess_api_048'
    },
    {
      id: 'ag_coder_1',
      name: 'coder-01',
      role: 'Engineer',
      status: 'working',
      model: 'code-worker',
      currentTask: 'sess_qa_051',
      sessionId: 'sess_qa_051'
    },
    {
      id: 'ag_coder_2',
      name: 'coder-02',
      role: 'Engineer',
      status: 'waiting',
      model: 'code-worker',
      currentTask: 'Await shell_exec approval',
      sessionId: 'sess_api_048'
    },
    {
      id: 'ag_writer',
      name: 'writer-01',
      role: 'Docs',
      status: 'idle',
      model: 'work-worker',
      currentTask: 'Completed sess_work_044',
      sessionId: 'sess_work_044'
    }
  ];

  const approvals: Array<ApprovalItem> = [
    {
      id: 'apr_req_901',
      eventId: 'chat.client_tool_request:req_901',
      requestId: 'req_901',
      sessionId: 'sess_api_048',
      runId: 'run_api_migration',
      agentName: 'coder-02',
      kind: 'shell_exec',
      risk: 'high',
      title: 'Push docs branch with force-with-lease',
      commandOrTarget: 'git push --force-with-lease origin docs/api-v2',
      reason: 'Rebased 4 commits onto main before opening review.',
      diffPreview: '+ docs/api/http_routes.md\n+ docs/api/ws_e2a.md\n- docs/api/legacy_v1.md',
      createdAt: nowMs - 20000,
      status: 'pending',
      decisionAction: '',
      decisionNote: '',
      resolvedAt: 0
    },
    {
      id: 'apr_req_902',
      eventId: 'harness.activate_interaction:req_902',
      requestId: 'req_902',
      sessionId: 'sess_api_048',
      runId: 'run_api_migration',
      agentName: 'leader-01',
      kind: 'patch_file',
      risk: 'medium',
      title: 'Update gateway timeout default',
      commandOrTarget: 'config/gateway_defaults.yaml',
      reason: 'Raise idle SSE keepalive interval to reduce mobile wakeups.',
      diffPreview: '@@ -12,2 +12,2 @@\n- sse_keepalive_sec: 10\n+ sse_keepalive_sec: 25',
      createdAt: nowMs - 180000,
      status: 'pending',
      decisionAction: '',
      decisionNote: '',
      resolvedAt: 0
    }
  ];

  const artifacts: Array<ArtifactItem> = [
    {
      id: 'art_changelog',
      runId: 'run_release_notes',
      title: 'v0.2.11 protocol summary',
      kind: 'markdown',
      summary: 'Verified REST /api/v1 endpoints and E2A envelope fields.',
      content: '# WorkSwarm v0.2.11\n\n- HTTP REST base: `/api/v1`\n- Health check: `GET /api/v1/health`\n- HITL reply: `POST /api/v1/chat/{session_id}/actions/answer`\n- SwarmFlow reply: `POST /api/v1/chat/{session_id}/actions/swarmflow-reply`\n- WS RPC role header: `X-Jiuwen-Connection-Role: rpc`',
      createdAt: nowMs - 400000
    },
    {
      id: 'art_diff_keepalive',
      runId: 'run_api_migration',
      title: 'gateway_defaults.yaml diff',
      kind: 'diff',
      summary: 'Proposed SSE keepalive adjustment for phone battery.',
      content: '--- a/config/gateway_defaults.yaml\n+++ b/config/gateway_defaults.yaml\n@@ -12,2 +12,2 @@\n- sse_keepalive_sec: 10\n+ sse_keepalive_sec: 25',
      createdAt: nowMs - 175000
    }
  ];

  return {
    endpoints: createDemoEndpoints(nowMs),
    activeEndpointId: 'ep_demo_local',
    connectionState: 'demo',
    lastError: '',
    runs: runs,
    agents: agents,
    approvals: approvals,
    artifacts: artifacts,
    seenEventIds: [
      'chat.client_tool_request:req_901',
      'harness.activate_interaction:req_902'
    ],
    completedToday: 18,
    lastSyncAt: nowMs
  };
}

export function createMockDispatchedRun(
  prompt: string,
  mode: SwarmMode,
  sessionId: string,
  nowMs: number
): SwarmRun {
  const cleanTitle: string = prompt.trim().length > 44 ? prompt.trim().substring(0, 44) + '...' : prompt.trim();
  return {
    id: 'run_' + nowMs,
    sessionId: sessionId.trim().length > 0 ? sessionId.trim() : 'sess_local_' + (nowMs % 10000),
    title: cleanTitle,
    mode: mode,
    status: 'running',
    leaderName: mode === 'code' ? 'coder-01' : 'leader-01',
    workerCount: mode === 'swarm' ? 3 : 1,
    progressPercent: 12,
    elapsedSec: 1,
    tokenCount: 320,
    estimatedCostUsd: 0.01,
    summary: 'Dispatched via local Mock Gateway (v0.2.11 payload shape).',
    updatedAt: nowMs
  };
}

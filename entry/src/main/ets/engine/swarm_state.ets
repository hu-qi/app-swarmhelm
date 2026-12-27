import {
  ApprovalItem,
  ApprovalRisk,
  ApprovalStatus,
  ArtifactItem,
  NormalizedInteractionEvent,
  RunStatus,
  SwarmRun,
  SwarmStateSnapshot,
  SwarmStats
} from '../model/SwarmTypes';

const MAX_SEEN_EVENTS: number = 200;

function riskWeight(risk: ApprovalRisk): number {
  if (risk === 'high') {
    return 0;
  }
  if (risk === 'medium') {
    return 1;
  }
  return 2;
}

export function hasSeenEvent(seenIds: Array<string>, eventId: string): boolean {
  for (let i: number = 0; i < seenIds.length; i++) {
    if (seenIds[i] === eventId) {
      return true;
    }
  }
  return false;
}

export function appendSeenEvent(seenIds: Array<string>, eventId: string): Array<string> {
  if (hasSeenEvent(seenIds, eventId)) {
    return seenIds.slice();
  }
  const next: Array<string> = seenIds.slice();
  next.push(eventId);
  if (next.length > MAX_SEEN_EVENTS) {
    return next.slice(next.length - MAX_SEEN_EVENTS);
  }
  return next;
}

export function sortApprovals(items: Array<ApprovalItem>): Array<ApprovalItem> {
  const copy: Array<ApprovalItem> = items.slice();
  copy.sort((a: ApprovalItem, b: ApprovalItem): number => {
    const aPending: number = a.status === 'pending' ? 0 : 1;
    const bPending: number = b.status === 'pending' ? 0 : 1;
    if (aPending !== bPending) {
      return aPending - bPending;
    }
    const rDiff: number = riskWeight(a.risk) - riskWeight(b.risk);
    if (rDiff !== 0) {
      return rDiff;
    }
    return b.createdAt - a.createdAt;
  });
  return copy;
}

export function ingestInteractionEvent(
  state: SwarmStateSnapshot,
  event: NormalizedInteractionEvent,
  nowMs: number
): SwarmStateSnapshot {
  if (!event.ok || event.eventId.length === 0) {
    return state;
  }
  if (hasSeenEvent(state.seenEventIds, event.eventId)) {
    return state;
  }
  const newItem: ApprovalItem = {
    id: 'apr_' + event.requestId,
    eventId: event.eventId,
    requestId: event.requestId,
    sessionId: event.sessionId,
    runId: event.sessionId,
    agentName: event.agentName,
    kind: event.kind,
    risk: event.risk,
    title: event.title,
    commandOrTarget: event.commandOrTarget,
    reason: event.reason,
    diffPreview: event.diffPreview,
    createdAt: nowMs,
    status: 'pending',
    decisionAction: '',
    decisionNote: '',
    resolvedAt: 0
  };
  const nextApprovals: Array<ApprovalItem> = state.approvals.slice();
  nextApprovals.unshift(newItem);
  const nextRuns: Array<SwarmRun> = [];
  for (let i: number = 0; i < state.runs.length; i++) {
    const run: SwarmRun = state.runs[i];
    if (run.sessionId === event.sessionId && run.status === 'running') {
      nextRuns.push({
        id: run.id,
        sessionId: run.sessionId,
        title: run.title,
        mode: run.mode,
        status: 'waiting',
        leaderName: run.leaderName,
        workerCount: run.workerCount,
        progressPercent: run.progressPercent,
        elapsedSec: run.elapsedSec,
        tokenCount: run.tokenCount,
        estimatedCostUsd: run.estimatedCostUsd,
        summary: run.summary,
        updatedAt: nowMs
      });
    } else {
      nextRuns.push(run);
    }
  }
  return {
    endpoints: state.endpoints,
    activeEndpointId: state.activeEndpointId,
    connectionState: state.connectionState,
    lastError: state.lastError,
    runs: nextRuns,
    agents: state.agents,
    approvals: sortApprovals(nextApprovals),
    artifacts: state.artifacts,
    seenEventIds: appendSeenEvent(state.seenEventIds, event.eventId),
    completedToday: state.completedToday,
    lastSyncAt: nowMs
  };
}

export function resolveApprovalIdempotent(
  state: SwarmStateSnapshot,
  approvalId: string,
  decision: ApprovalStatus,
  decisionAction: string,
  note: string,
  nowMs: number
): SwarmStateSnapshot {
  if (decision === 'pending') {
    return state;
  }
  let targetSessionId: string = '';
  let changed: boolean = false;
  const nextApprovals: Array<ApprovalItem> = [];
  for (let i: number = 0; i < state.approvals.length; i++) {
    const item: ApprovalItem = state.approvals[i];
    if (item.id === approvalId) {
      if (item.status !== 'pending') {
        return state;
      }
      targetSessionId = item.sessionId;
      changed = true;
      nextApprovals.push({
        id: item.id,
        eventId: item.eventId,
        requestId: item.requestId,
        sessionId: item.sessionId,
        runId: item.runId,
        agentName: item.agentName,
        kind: item.kind,
        risk: item.risk,
        title: item.title,
        commandOrTarget: item.commandOrTarget,
        reason: item.reason,
        diffPreview: item.diffPreview,
        createdAt: item.createdAt,
        status: decision,
        decisionAction: decisionAction,
        decisionNote: note.trim(),
        resolvedAt: nowMs
      });
    } else {
      nextApprovals.push(item);
    }
  }
  if (!changed) {
    return state;
  }
  let remainingPendingForSession: number = 0;
  for (let i: number = 0; i < nextApprovals.length; i++) {
    const item: ApprovalItem = nextApprovals[i];
    if (item.sessionId === targetSessionId && item.status === 'pending') {
      remainingPendingForSession++;
    }
  }
  const nextRuns: Array<SwarmRun> = [];
  for (let i: number = 0; i < state.runs.length; i++) {
    const run: SwarmRun = state.runs[i];
    if (run.sessionId === targetSessionId && run.status === 'waiting' && remainingPendingForSession === 0) {
      const nextStatus: RunStatus = decision === 'approved' ? 'running' : 'paused';
      nextRuns.push({
        id: run.id,
        sessionId: run.sessionId,
        title: run.title,
        mode: run.mode,
        status: nextStatus,
        leaderName: run.leaderName,
        workerCount: run.workerCount,
        progressPercent: run.progressPercent,
        elapsedSec: run.elapsedSec,
        tokenCount: run.tokenCount,
        estimatedCostUsd: run.estimatedCostUsd,
        summary: run.summary,
        updatedAt: nowMs
      });
    } else {
      nextRuns.push(run);
    }
  }
  return {
    endpoints: state.endpoints,
    activeEndpointId: state.activeEndpointId,
    connectionState: state.connectionState,
    lastError: state.lastError,
    runs: nextRuns,
    agents: state.agents,
    approvals: sortApprovals(nextApprovals),
    artifacts: state.artifacts,
    seenEventIds: state.seenEventIds,
    completedToday: state.completedToday,
    lastSyncAt: nowMs
  };
}

export function applyRunControl(
  state: SwarmStateSnapshot,
  runId: string,
  action: 'pause' | 'resume' | 'stop',
  nowMs: number
): SwarmStateSnapshot {
  const nextRuns: Array<SwarmRun> = [];
  let changed: boolean = false;
  let completedDelta: number = 0;
  for (let i: number = 0; i < state.runs.length; i++) {
    const run: SwarmRun = state.runs[i];
    if (run.id === runId && run.status !== 'completed' && run.status !== 'failed') {
      let nextStatus: RunStatus = run.status;
      if (action === 'pause' && run.status === 'running') {
        nextStatus = 'paused';
      } else if (action === 'resume' && run.status === 'paused') {
        nextStatus = 'running';
      } else if (action === 'stop') {
        nextStatus = 'failed';
        completedDelta = 0;
      }
      if (nextStatus !== run.status) {
        changed = true;
      }
      nextRuns.push({
        id: run.id,
        sessionId: run.sessionId,
        title: run.title,
        mode: run.mode,
        status: nextStatus,
        leaderName: run.leaderName,
        workerCount: run.workerCount,
        progressPercent: run.progressPercent,
        elapsedSec: run.elapsedSec,
        tokenCount: run.tokenCount,
        estimatedCostUsd: run.estimatedCostUsd,
        summary: run.summary,
        updatedAt: nowMs
      });
    } else {
      nextRuns.push(run);
    }
  }
  if (!changed) {
    return state;
  }
  return {
    endpoints: state.endpoints,
    activeEndpointId: state.activeEndpointId,
    connectionState: state.connectionState,
    lastError: state.lastError,
    runs: nextRuns,
    agents: state.agents,
    approvals: state.approvals,
    artifacts: state.artifacts,
    seenEventIds: state.seenEventIds,
    completedToday: state.completedToday + completedDelta,
    lastSyncAt: nowMs
  };
}

export function appendDispatchedRun(
  state: SwarmStateSnapshot,
  run: SwarmRun,
  artifact: ArtifactItem | null,
  nowMs: number
): SwarmStateSnapshot {
  const nextRuns: Array<SwarmRun> = state.runs.slice();
  nextRuns.unshift(run);
  const nextArtifacts: Array<ArtifactItem> = state.artifacts.slice();
  if (artifact !== null) {
    nextArtifacts.unshift(artifact);
  }
  return {
    endpoints: state.endpoints,
    activeEndpointId: state.activeEndpointId,
    connectionState: state.connectionState,
    lastError: state.lastError,
    runs: nextRuns,
    agents: state.agents,
    approvals: state.approvals,
    artifacts: nextArtifacts,
    seenEventIds: state.seenEventIds,
    completedToday: state.completedToday,
    lastSyncAt: nowMs
  };
}

export function computeSwarmStats(state: SwarmStateSnapshot): SwarmStats {
  let runningCount: number = 0;
  let waitingApprovalCount: number = 0;
  let highRiskCount: number = 0;
  let totalTokens: number = 0;
  let totalCostUsd: number = 0;
  for (let i: number = 0; i < state.runs.length; i++) {
    const run: SwarmRun = state.runs[i];
    if (run.status === 'running' || run.status === 'waiting') {
      runningCount++;
    }
    totalTokens += run.tokenCount;
    totalCostUsd += run.estimatedCostUsd;
  }
  for (let i: number = 0; i < state.approvals.length; i++) {
    const item: ApprovalItem = state.approvals[i];
    if (item.status === 'pending') {
      waitingApprovalCount++;
      if (item.risk === 'high') {
        highRiskCount++;
      }
    }
  }
  return {
    runningCount: runningCount,
    waitingApprovalCount: waitingApprovalCount,
    highRiskCount: highRiskCount,
    completedToday: state.completedToday,
    totalTokens: totalTokens,
    totalCostUsd: Math.round(totalCostUsd * 100) / 100
  };
}

export function formatDurationCompact(seconds: number): string {
  const safe: number = Math.max(0, Math.floor(seconds));
  const mins: number = Math.floor(safe / 60);
  const secs: number = safe % 60;
  const minText: string = mins < 10 ? '0' + mins : '' + mins;
  const secText: string = secs < 10 ? '0' + secs : '' + secs;
  return minText + ':' + secText;
}

export function formatTokensCompact(tokens: number): string {
  if (tokens >= 1000) {
    return (tokens / 1000).toFixed(1) + 'k';
  }
  return '' + Math.max(0, Math.round(tokens));
}

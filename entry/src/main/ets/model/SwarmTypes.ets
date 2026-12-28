export type LocaleCode = 'zh-CN' | 'en-US' | 'ja-JP' | 'de-DE' | 'es-ES' | 'fr-FR' | 'ko-KR';
export type AppearanceMode = 'system' | 'light' | 'dark';
export type SwarmTab = 'swarm' | 'approvals' | 'dispatch' | 'nodes';
export type SwarmMode = 'work' | 'code' | 'swarm' | 'single';
export type RunStatus = 'running' | 'waiting' | 'paused' | 'completed' | 'failed';
export type AgentStatus = 'online' | 'working' | 'waiting' | 'idle' | 'error';
export type ApprovalKind = 'shell_exec' | 'patch_file' | 'skill_overlay' | 'network_call' | 'question';
export type ApprovalRisk = 'high' | 'medium' | 'low';
export type ApprovalStatus = 'pending' | 'approved' | 'rejected';
export type SkillApprovalAction = 'approve_once' | 'approve_session' | 'continue_without_overlay';
export type SheetKind = 'none' | 'run_detail' | 'approval_detail' | 'add_endpoint' | 'artifact_preview' | 'about';
export type ConnectionState = 'demo' | 'disconnected' | 'connecting' | 'connected' | 'error';

export interface GatewayEndpoint {
  id: string;
  label: string;
  baseUrl: string;
  allowInsecureLan: boolean;
  isDemo: boolean;
  lastLatencyMs: number;
  lastHealthyAt: number;
}

export interface AgentNode {
  id: string;
  name: string;
  role: string;
  status: AgentStatus;
  model: string;
  currentTask: string;
  sessionId: string;
}

export interface ArtifactItem {
  id: string;
  runId: string;
  title: string;
  kind: 'markdown' | 'diff' | 'log';
  summary: string;
  content: string;
  createdAt: number;
}

export interface SwarmRun {
  id: string;
  sessionId: string;
  title: string;
  mode: SwarmMode;
  status: RunStatus;
  leaderName: string;
  workerCount: number;
  progressPercent: number;
  elapsedSec: number;
  tokenCount: number;
  estimatedCostUsd: number;
  summary: string;
  updatedAt: number;
}

export interface ApprovalItem {
  id: string;
  eventId: string;
  requestId: string;
  sessionId: string;
  runId: string;
  agentName: string;
  kind: ApprovalKind;
  risk: ApprovalRisk;
  title: string;
  commandOrTarget: string;
  reason: string;
  diffPreview: string;
  createdAt: number;
  status: ApprovalStatus;
  decisionAction: string;
  decisionNote: string;
  resolvedAt: number;
}

export interface DispatchDraft {
  prompt: string;
  mode: SwarmMode;
  sessionId: string;
}

export interface SwarmStateSnapshot {
  endpoints: Array<GatewayEndpoint>;
  activeEndpointId: string;
  connectionState: ConnectionState;
  lastError: string;
  runs: Array<SwarmRun>;
  agents: Array<AgentNode>;
  approvals: Array<ApprovalItem>;
  artifacts: Array<ArtifactItem>;
  seenEventIds: Array<string>;
  completedToday: number;
  lastSyncAt: number;
}

export interface SwarmPreferences {
  locale: LocaleCode;
  appearance: AppearanceMode;
  demoMode: boolean;
  activeEndpointId: string;
  requireConfirmHighRisk: boolean;
}

export interface UrlValidationResult {
  valid: boolean;
  normalizedUrl: string;
  isSecure: boolean;
  isLanHost: boolean;
  errorCode: string;
}

export interface E2ARequestEnvelope {
  request_id: string;
  channel_id: string;
  session_id: string;
  req_method: string;
  params: Record<string, Object>;
  is_stream: boolean;
  timestamp: number;
  user_id: string;
}

export interface NormalizedInteractionEvent {
  ok: boolean;
  eventId: string;
  eventType: string;
  requestId: string;
  sessionId: string;
  agentName: string;
  kind: ApprovalKind;
  risk: ApprovalRisk;
  title: string;
  commandOrTarget: string;
  reason: string;
  diffPreview: string;
}

export interface ApiRoutePlan {
  method: 'GET' | 'POST';
  url: string;
  headers: Record<string, string>;
  bodyJson: string;
}

export interface SwarmStats {
  runningCount: number;
  waitingApprovalCount: number;
  highRiskCount: number;
  completedToday: number;
  totalTokens: number;
  totalCostUsd: number;
}

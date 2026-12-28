import {
  ApiRoutePlan,
  ApprovalKind,
  ApprovalRisk,
  E2ARequestEnvelope,
  NormalizedInteractionEvent,
  SkillApprovalAction,
  SwarmMode,
  UrlValidationResult
} from '../model/SwarmTypes';

export const JIUWENSWARM_UPSTREAM_TAG: string = 'v0.2.11';
export const JIUWENSWARM_API_PREFIX: string = '/api/v1';
export const CONNECTION_ROLE_HEADER: string = 'X-Jiuwen-Connection-Role';
export const CONNECTION_ROLE_RPC: string = 'rpc';

export const REQ_METHOD_AGENTS_LIST: string = 'agents.list';
export const REQ_METHOD_SESSION_LIST: string = 'session.list';
export const REQ_METHOD_SESSION_CREATE: string = 'session.create';
export const REQ_METHOD_CHAT_SEND: string = 'chat.send';
export const REQ_METHOD_CHAT_RESUME: string = 'chat.resume';
export const REQ_METHOD_CHAT_INTERRUPT: string = 'chat.interrupt';
export const REQ_METHOD_CHAT_ANSWER: string = 'chat.user_answer';
export const REQ_METHOD_SWARMFLOW_REPLY: string = 'chat.swarmflow_reply';
export const REQ_METHOD_SWARMFLOW_PAUSE: string = 'swarmflow.pause';
export const REQ_METHOD_SWARMFLOW_RESUME: string = 'swarmflow.resume';
export const REQ_METHOD_SWARMFLOW_STOP: string = 'swarmflow.stop';

export const VALID_SKILL_APPROVAL_ACTIONS: Array<SkillApprovalAction> = [
  'approve_once',
  'approve_session',
  'continue_without_overlay'
];

function stripTrailingSlash(raw: string): string {
  let out: string = raw.trim();
  while (out.length > 1 && out.endsWith('/')) {
    out = out.substring(0, out.length - 1);
  }
  return out;
}

function extractHost(url: string): string {
  const schemeEnd: number = url.indexOf('://');
  if (schemeEnd < 0) {
    return '';
  }
  let rest: string = url.substring(schemeEnd + 3);
  const slashIdx: number = rest.indexOf('/');
  if (slashIdx >= 0) {
    rest = rest.substring(0, slashIdx);
  }
  if (rest.startsWith('[')) {
    const closeIdx: number = rest.indexOf(']');
    if (closeIdx > 0) {
      return rest.substring(1, closeIdx).toLowerCase();
    }
  }
  const colonIdx: number = rest.indexOf(':');
  if (colonIdx >= 0) {
    rest = rest.substring(0, colonIdx);
  }
  return rest.toLowerCase();
}

export function isPrivateOrLoopbackHost(host: string): boolean {
  const clean: string = host.trim().toLowerCase();
  if (clean.length === 0) {
    return false;
  }
  if (clean === 'localhost' || clean === '127.0.0.1' || clean === '::1') {
    return true;
  }
  if (clean.endsWith('.local') || clean.endsWith('.lan')) {
    return true;
  }
  if (clean.startsWith('10.') || clean.startsWith('192.168.')) {
    return true;
  }
  if (clean.startsWith('172.')) {
    const parts: Array<string> = clean.split('.');
    if (parts.length >= 2) {
      const second: number = Number(parts[1]);
      if (!Number.isNaN(second) && second >= 16 && second <= 31) {
        return true;
      }
    }
  }
  return false;
}

export function validateGatewayUrl(rawUrl: string, allowInsecureLan: boolean): UrlValidationResult {
  const trimmed: string = stripTrailingSlash(rawUrl);
  if (trimmed.length === 0) {
    return { valid: false, normalizedUrl: '', isSecure: false, isLanHost: false, errorCode: 'URL_EMPTY' };
  }
  const lower: string = trimmed.toLowerCase();
  const isHttps: boolean = lower.startsWith('https://');
  const isHttp: boolean = lower.startsWith('http://');
  const isWss: boolean = lower.startsWith('wss://');
  const isWs: boolean = lower.startsWith('ws://');
  if (!isHttps && !isHttp && !isWss && !isWs) {
    return { valid: false, normalizedUrl: '', isSecure: false, isLanHost: false, errorCode: 'SCHEME_UNSUPPORTED' };
  }
  const host: string = extractHost(trimmed);
  if (host.length === 0 || host.indexOf(' ') >= 0) {
    return { valid: false, normalizedUrl: '', isSecure: false, isLanHost: false, errorCode: 'HOST_INVALID' };
  }
  const isSecure: boolean = isHttps || isWss;
  const isLanHost: boolean = isPrivateOrLoopbackHost(host);
  if (!isSecure) {
    if (!isLanHost) {
      return { valid: false, normalizedUrl: trimmed, isSecure: false, isLanHost: false, errorCode: 'TLS_REQUIRED' };
    }
    if (!allowInsecureLan) {
      return { valid: false, normalizedUrl: trimmed, isSecure: false, isLanHost: true, errorCode: 'LAN_OPT_IN_REQUIRED' };
    }
  }
  let normalized: string = trimmed;
  if (normalized.endsWith(JIUWENSWARM_API_PREFIX)) {
    normalized = normalized.substring(0, normalized.length - JIUWENSWARM_API_PREFIX.length);
  }
  return {
    valid: true,
    normalizedUrl: normalized,
    isSecure: isSecure,
    isLanHost: isLanHost,
    errorCode: ''
  };
}

export function buildRestUrl(baseUrl: string, path: string): string {
  const cleanBase: string = stripTrailingSlash(baseUrl);
  const cleanPath: string = path.startsWith('/') ? path : '/' + path;
  const fullPath: string = cleanPath.startsWith(JIUWENSWARM_API_PREFIX) ? cleanPath : JIUWENSWARM_API_PREFIX + cleanPath;
  return cleanBase + fullPath;
}

export function buildWsUrl(baseUrl: string): string {
  const clean: string = stripTrailingSlash(baseUrl);
  const lower: string = clean.toLowerCase();
  if (lower.startsWith('wss://') || lower.startsWith('ws://')) {
    return clean;
  }
  if (lower.startsWith('https://')) {
    return 'wss://' + clean.substring('https://'.length);
  }
  if (lower.startsWith('http://')) {
    return 'ws://' + clean.substring('http://'.length);
  }
  return clean;
}

export function buildAuthHeaders(token: string, rpcRole: boolean): Record<string, string> {
  const headers: Record<string, string> = {};
  headers['Content-Type'] = 'application/json';
  const cleanToken: string = token.trim();
  if (cleanToken.length > 0) {
    headers['Authorization'] = 'Bearer ' + cleanToken;
  }
  if (rpcRole) {
    headers[CONNECTION_ROLE_HEADER] = CONNECTION_ROLE_RPC;
  }
  return headers;
}

export function isValidSkillApprovalAction(action: string): boolean {
  for (let i: number = 0; i < VALID_SKILL_APPROVAL_ACTIONS.length; i++) {
    if (VALID_SKILL_APPROVAL_ACTIONS[i] === action) {
      return true;
    }
  }
  return false;
}

export function buildHealthRoute(baseUrl: string, token: string): ApiRoutePlan {
  return {
    method: 'GET',
    url: buildRestUrl(baseUrl, '/health'),
    headers: buildAuthHeaders(token, false),
    bodyJson: ''
  };
}

export function buildListAgentsRoute(baseUrl: string, token: string): ApiRoutePlan {
  return {
    method: 'GET',
    url: buildRestUrl(baseUrl, '/agents'),
    headers: buildAuthHeaders(token, false),
    bodyJson: ''
  };
}

export function buildListSessionsRoute(baseUrl: string, token: string): ApiRoutePlan {
  return {
    method: 'GET',
    url: buildRestUrl(baseUrl, '/sessions'),
    headers: buildAuthHeaders(token, false),
    bodyJson: ''
  };
}

export function buildDispatchRoute(
  baseUrl: string,
  token: string,
  requestId: string,
  sessionId: string,
  prompt: string,
  mode: SwarmMode
): ApiRoutePlan {
  const payload: Record<string, Object> = {};
  payload['request_id'] = requestId;
  payload['channel_id'] = 'mobile';
  payload['session_id'] = sessionId;
  payload['req_method'] = REQ_METHOD_CHAT_SEND;
  payload['is_stream'] = false;
  const params: Record<string, Object> = {};
  params['query'] = prompt.trim();
  params['mode'] = mode;
  payload['params'] = params;
  return {
    method: 'POST',
    url: buildRestUrl(baseUrl, '/chat/completions'),
    headers: buildAuthHeaders(token, false),
    bodyJson: JSON.stringify(payload)
  };
}

export function buildAnswerRoute(
  baseUrl: string,
  token: string,
  requestId: string,
  sessionId: string,
  interactionId: string,
  decisionAction: string,
  note: string
): ApiRoutePlan {
  const answer: Record<string, Object> = {};
  answer['interaction_id'] = interactionId;
  if (isValidSkillApprovalAction(decisionAction)) {
    answer['action'] = decisionAction;
  } else {
    answer['decision'] = decisionAction;
  }
  if (note.trim().length > 0) {
    answer['note'] = note.trim();
  }
  const params: Record<string, Object> = {};
  params['answers'] = [answer];
  const payload: Record<string, Object> = {};
  payload['request_id'] = requestId;
  payload['channel_id'] = 'mobile';
  payload['session_id'] = sessionId;
  payload['req_method'] = REQ_METHOD_CHAT_ANSWER;
  payload['is_stream'] = false;
  payload['params'] = params;
  return {
    method: 'POST',
    url: buildRestUrl(baseUrl, '/chat/' + encodeURIComponent(sessionId) + '/actions/answer'),
    headers: buildAuthHeaders(token, false),
    bodyJson: JSON.stringify(payload)
  };
}

export function buildSwarmflowControlRoute(
  baseUrl: string,
  token: string,
  sessionId: string,
  runId: string,
  action: 'pause' | 'resume' | 'stop'
): ApiRoutePlan {
  const payload: Record<string, Object> = {};
  payload['session_id'] = sessionId;
  payload['run_id'] = runId;
  return {
    method: 'POST',
    url: buildRestUrl(baseUrl, '/sessions/' + encodeURIComponent(sessionId) + '/swarmflow/actions/' + action),
    headers: buildAuthHeaders(token, false),
    bodyJson: JSON.stringify(payload)
  };
}

export function buildE2ARequest(
  requestId: string,
  sessionId: string,
  reqMethod: string,
  params: Record<string, Object>,
  isStream: boolean,
  nowSec: number
): E2ARequestEnvelope {
  return {
    request_id: requestId,
    channel_id: 'mobile',
    session_id: sessionId,
    req_method: reqMethod,
    params: params,
    is_stream: isStream,
    timestamp: nowSec,
    user_id: ''
  };
}

function readStr(obj: Record<string, Object>, key: string, fallback: string): string {
  const value: Object | undefined = obj[key];
  if (typeof value === 'string') {
    const trimmed: string = value.trim();
    if (trimmed.length > 0) {
      return trimmed;
    }
  }
  return fallback;
}

function inferRisk(kind: ApprovalKind, commandText: string): ApprovalRisk {
  const lower: string = commandText.toLowerCase();
  if (kind === 'shell_exec') {
    if (lower.indexOf('rm ') >= 0 || lower.indexOf('--force') >= 0 || lower.indexOf('drop ') >= 0 ||
      lower.indexOf('git push') >= 0 || lower.indexOf('sudo ') >= 0) {
      return 'high';
    }
    return 'medium';
  }
  if (kind === 'network_call' || kind === 'patch_file') {
    return 'medium';
  }
  return 'low';
}

function inferKind(eventType: string, toolName: string): ApprovalKind {
  const lowerTool: string = toolName.toLowerCase();
  if (eventType === 'chat.ask_user_question') {
    return 'question';
  }
  if (lowerTool.indexOf('shell') >= 0 || lowerTool.indexOf('bash') >= 0 || lowerTool.indexOf('exec') >= 0) {
    return 'shell_exec';
  }
  if (lowerTool.indexOf('patch') >= 0 || lowerTool.indexOf('write') >= 0 || lowerTool.indexOf('edit') >= 0) {
    return 'patch_file';
  }
  if (lowerTool.indexOf('skill') >= 0 || lowerTool.indexOf('overlay') >= 0) {
    return 'skill_overlay';
  }
  if (lowerTool.indexOf('http') >= 0 || lowerTool.indexOf('fetch') >= 0 || lowerTool.indexOf('curl') >= 0) {
    return 'network_call';
  }
  return 'question';
}

export function normalizeInteractionEvent(rawJson: string): NormalizedInteractionEvent {
  let parsed: Object | null = null;
  try {
    parsed = JSON.parse(rawJson) as Object;
  } catch (_err) {
    return {
      ok: false,
      eventId: '',
      eventType: '',
      requestId: '',
      sessionId: '',
      agentName: '',
      kind: 'question',
      risk: 'low',
      title: '',
      commandOrTarget: '',
      reason: '',
      diffPreview: ''
    };
  }
  if (parsed === null || typeof parsed !== 'object') {
    return {
      ok: false,
      eventId: '',
      eventType: '',
      requestId: '',
      sessionId: '',
      agentName: '',
      kind: 'question',
      risk: 'low',
      title: '',
      commandOrTarget: '',
      reason: '',
      diffPreview: ''
    };
  }
  const root: Record<string, Object> = parsed as Record<string, Object>;
  const payloadObj: Object | undefined = root['payload'];
  const payload: Record<string, Object> =
    payloadObj !== undefined && payloadObj !== null && typeof payloadObj === 'object'
      ? (payloadObj as Record<string, Object>)
      : root;
  const eventType: string = readStr(payload, 'event_type', readStr(root, 'event_type', ''));
  if (eventType !== 'chat.ask_user_question' &&
    eventType !== 'chat.client_tool_request' &&
    eventType !== 'harness.activate_interaction') {
    return {
      ok: false,
      eventId: '',
      eventType: eventType,
      requestId: '',
      sessionId: '',
      agentName: '',
      kind: 'question',
      risk: 'low',
      title: '',
      commandOrTarget: '',
      reason: '',
      diffPreview: ''
    };
  }
  const idKey: string = eventType === 'harness.activate_interaction' ? 'interaction_id' : 'request_id';
  const requestId: string = readStr(payload, idKey, readStr(root, 'request_id', ''));
  if (requestId.length === 0) {
    return {
      ok: false,
      eventId: '',
      eventType: eventType,
      requestId: '',
      sessionId: '',
      agentName: '',
      kind: 'question',
      risk: 'low',
      title: '',
      commandOrTarget: '',
      reason: '',
      diffPreview: ''
    };
  }
  const sessionId: string = readStr(root, 'session_id', readStr(payload, 'session_id', 'default'));
  const toolName: string = readStr(payload, 'tool_name', readStr(payload, 'name', eventType));
  const commandOrTarget: string = readStr(payload, 'command', readStr(payload, 'target', readStr(payload, 'question', toolName)));
  const kind: ApprovalKind = inferKind(eventType, toolName);
  const risk: ApprovalRisk = inferRisk(kind, commandOrTarget);
  return {
    ok: true,
    eventId: readStr(root, 'event_id', eventType + ':' + requestId),
    eventType: eventType,
    requestId: requestId,
    sessionId: sessionId,
    agentName: readStr(payload, 'agent_name', 'worker'),
    kind: kind,
    risk: risk,
    title: readStr(payload, 'title', toolName),
    commandOrTarget: commandOrTarget,
    reason: readStr(payload, 'reason', ''),
    diffPreview: readStr(payload, 'diff', '')
  };
}

export function computeReconnectDelayMs(attempt: number): number {
  const safeAttempt: number = Math.max(0, Math.min(attempt, 6));
  const base: number = 1000 * Math.pow(2, safeAttempt);
  return Math.min(base, 30000);
}

export interface ClientEnvelopeResult {
  ok: boolean;
  requestId: string;
  dataJson: string;
  errorCode: string;
  errorMessage: string;
}

/**
 * Parses jiuwenswarm v0.2.11 _client_json HTTP envelope:
 *   ok:  {"request_id": "...", "ok": true, "data": {...}}
 *   err: {"request_id": "...", "ok": false, "error": {"code": "...", "message": "...", "details": {...}}}
 * Also accepts GET /api/v1/health response {"ok": true}.
 */
export function parseClientEnvelope(rawJson: string): ClientEnvelopeResult {
  let parsed: Object | null = null;
  try {
    parsed = JSON.parse(rawJson) as Object;
  } catch (_err) {
    return { ok: false, requestId: '', dataJson: '', errorCode: 'INVALID_JSON', errorMessage: 'Invalid JSON response' };
  }
  if (parsed === null || typeof parsed !== 'object') {
    return { ok: false, requestId: '', dataJson: '', errorCode: 'INVALID_ENVELOPE', errorMessage: 'Unexpected response body' };
  }
  const root: Record<string, Object> = parsed as Record<string, Object>;
  const reqId: string = readStr(root, 'request_id', '');
  const okFlag: boolean = root['ok'] === true;
  if (okFlag) {
    const dataObj: Object | undefined = root['data'];
    return {
      ok: true,
      requestId: reqId,
      dataJson: dataObj !== undefined ? JSON.stringify(dataObj) : '{}',
      errorCode: '',
      errorMessage: ''
    };
  }
  const errObj: Object | undefined = root['error'];
  if (errObj !== undefined && errObj !== null && typeof errObj === 'object') {
    const errRec: Record<string, Object> = errObj as Record<string, Object>;
    return {
      ok: false,
      requestId: reqId,
      dataJson: '',
      errorCode: readStr(errRec, 'code', 'ERROR'),
      errorMessage: readStr(errRec, 'message', readStr(errRec, 'code', 'Request failed'))
    };
  }
  return {
    ok: false,
    requestId: reqId,
    dataJson: '',
    errorCode: 'ERROR',
    errorMessage: readStr(root, 'message', 'Request rejected')
  };
}

export interface PairingQrPayload {
  valid: boolean;
  label: string;
  url: string;
  token: string;
  allowInsecureLan: boolean;
  errorCode: string;
}

/**
 * Parses a gateway pairing QR code. Supports either:
 *   - JSON: {"label":"...", "url":"https://...", "token":"...", "allowInsecureLan": false}
 *   - Plain URL: https://gw.example.com:19000 or wss://gw.example.com:19000
 */
export function parsePairingQr(raw: string): PairingQrPayload {
  const trimmed: string = raw.trim();
  if (trimmed.length === 0) {
    return { valid: false, label: '', url: '', token: '', allowInsecureLan: false, errorCode: 'EMPTY_QR' };
  }
  if (trimmed.startsWith('{')) {
    try {
      const parsed: Object = JSON.parse(trimmed) as Object;
      if (parsed !== null && typeof parsed === 'object') {
        const rec: Record<string, Object> = parsed as Record<string, Object>;
        const url: string = readStr(rec, 'url', '');
        const allowLan: boolean = rec['allowInsecureLan'] === true;
        const check = validateGatewayUrl(url, allowLan);
        if (!check.valid) {
          return { valid: false, label: '', url: url, token: '', allowInsecureLan: allowLan, errorCode: check.errorCode };
        }
        return {
          valid: true,
          label: readStr(rec, 'label', ''),
          url: check.normalizedUrl,
          token: readStr(rec, 'token', ''),
          allowInsecureLan: allowLan,
          errorCode: ''
        };
      }
    } catch (_err) {
      return { valid: false, label: '', url: '', token: '', allowInsecureLan: false, errorCode: 'INVALID_QR_JSON' };
    }
  }
  const check = validateGatewayUrl(trimmed, false);
  if (!check.valid) {
    return { valid: false, label: '', url: trimmed, token: '', allowInsecureLan: false, errorCode: check.errorCode };
  }
  return {
    valid: true,
    label: '',
    url: check.normalizedUrl,
    token: '',
    allowInsecureLan: false,
    errorCode: ''
  };
}

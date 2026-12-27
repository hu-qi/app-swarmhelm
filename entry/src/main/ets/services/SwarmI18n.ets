import { LocaleCode } from '../model/SwarmTypes';

export interface UiStrings {
  appName: string;
  unofficialBanner: string;
  tabSwarm: string;
  tabApprovals: string;
  tabDispatch: string;
  tabNodes: string;
  statusDemo: string;
  statusConnected: string;
  statusConnecting: string;
  statusDisconnected: string;
  statusError: string;
  statRunning: string;
  statPending: string;
  statToday: string;
  statTokens: string;
  statCost: string;
  activeRunsTitle: string;
  agentsTitle: string;
  artifactsTitle: string;
  filterAll: string;
  filterHigh: string;
  filterPending: string;
  emptyApprovals: string;
  emptyRuns: string;
  highRiskTag: string;
  mediumRiskTag: string;
  lowRiskTag: string;
  approveBtn: string;
  rejectBtn: string;
  approvedTag: string;
  rejectedTag: string;
  viewDetail: string;
  pauseBtn: string;
  resumeBtn: string;
  stopBtn: string;
  dispatchTitle: string;
  dispatchPlaceholder: string;
  dispatchSessionHint: string;
  dispatchBtn: string;
  dispatchOkDemo: string;
  dispatchOkLive: string;
  dispatchEmptyErr: string;
  modeWork: string;
  modeCode: string;
  modeSwarm: string;
  modeSingle: string;
  nodesTitle: string;
  demoModeLabel: string;
  demoModeHint: string;
  addNodeBtn: string;
  checkHealthBtn: string;
  healthOk: string;
  healthFail: string;
  appearanceTitle: string;
  appearanceSystem: string;
  appearanceLight: string;
  appearanceDark: string;
  languageTitle: string;
  aboutBtn: string;
  aboutTitle: string;
  aboutBody: string;
  upstreamTagLabel: string;
  sheetNodeTitle: string;
  nodeLabelPlaceholder: string;
  nodeUrlPlaceholder: string;
  nodeTokenPlaceholder: string;
  allowLanLabel: string;
  tokenMemoryNote: string;
  saveBtn: string;
  cancelBtn: string;
  closeBtn: string;
  diffTitle: string;
  reasonLabel: string;
  confirmHighRiskTitle: string;
  confirmHighRiskBody: string;
  confirmApproveBtn: string;
  statusWaiting: string;
  statusRunning: string;
  statusPaused: string;
  statusCompleted: string;
  statusFailed: string;
}

const ZH_STRINGS: UiStrings = {
  appName: '群枢',
  unofficialBanner: '非官方 · 兼容 openJiuwen / JiuwenSwarm v0.2.11 协议',
  tabSwarm: '集群',
  tabApprovals: '审批',
  tabDispatch: '派发',
  tabNodes: '节点',
  statusDemo: '演示 · v0.2.11',
  statusConnected: '已连接',
  statusConnecting: '连接中',
  statusDisconnected: '未连接',
  statusError: '连接异常',
  statRunning: '运行中',
  statPending: '待审批',
  statToday: '今日完成',
  statTokens: 'Tokens',
  statCost: '估算费用',
  activeRunsTitle: '任务列表',
  agentsTitle: '在线 Agent',
  artifactsTitle: '最近产物',
  filterAll: '全部',
  filterHigh: '高危',
  filterPending: '待处理',
  emptyApprovals: '暂无待审批项',
  emptyRuns: '暂无活跃任务',
  highRiskTag: '高危',
  mediumRiskTag: '中风险',
  lowRiskTag: '常规',
  approveBtn: '批准执行',
  rejectBtn: '拒绝',
  approvedTag: '已批准',
  rejectedTag: '已拒绝',
  viewDetail: '查看上下文与变更',
  pauseBtn: '暂停',
  resumeBtn: '继续',
  stopBtn: '终止',
  dispatchTitle: '新建任务',
  dispatchPlaceholder: '输入要派发给 Swarm 的任务目标...',
  dispatchSessionHint: '会话 ID（留空自动生成）',
  dispatchBtn: '发送任务',
  dispatchOkDemo: '已派发到本地 Mock 网关',
  dispatchOkLive: '已提交至 Gateway',
  dispatchEmptyErr: '请先输入任务内容',
  modeWork: 'Work',
  modeCode: 'Code',
  modeSwarm: 'Swarm',
  modeSingle: 'Single',
  nodesTitle: '网关节点',
  demoModeLabel: '离线演示模式',
  demoModeHint: '无服务器时使用内置 v0.2.11 模拟数据',
  addNodeBtn: '添加网关',
  checkHealthBtn: '探测健康',
  healthOk: '健康检查通过',
  healthFail: '探测失败',
  appearanceTitle: '外观',
  appearanceSystem: '跟随系统',
  appearanceLight: '浅色',
  appearanceDark: '深色',
  languageTitle: '语言',
  aboutBtn: '关于与合规说明',
  aboutTitle: '关于 群枢 (SwarmHelm)',
  aboutBody: '群枢是面向自托管 openJiuwen / JiuwenSwarm 开发者的非官方第三方移动端控制台，直连用户自建网关，不经第三方中转服务器，不内置云端模型或 API Key。\n\nv0.1 原型说明：访问令牌仅保留在当前会话内存，不落盘明文。v1.0 将接入 Asset Store Kit 与生物识别确认。',
  upstreamTagLabel: '协议基线：openJiuwen-ai/jiuwenswarm v0.2.11',
  sheetNodeTitle: '添加自托管网关',
  nodeLabelPlaceholder: '备注名（如 macmini-prod）',
  nodeUrlPlaceholder: 'https://your-gateway:19000',
  nodeTokenPlaceholder: '访问令牌（可选，仅本会话内存保存）',
  allowLanLabel: '允许局域网 HTTP/WS（仅自测）',
  tokenMemoryNote: '默认强制 HTTPS/WSS。令牌不会写入磁盘或日志。',
  saveBtn: '保存节点',
  cancelBtn: '取消',
  closeBtn: '关闭',
  diffTitle: '变更预览',
  reasonLabel: '申请说明',
  confirmHighRiskTitle: '高危操作二次确认',
  confirmHighRiskBody: '该请求包含潜在不可逆操作。确认后将向网关下发批准回执。',
  confirmApproveBtn: '确认批准',
  statusWaiting: '待审批',
  statusRunning: '运行中',
  statusPaused: '已暂停',
  statusCompleted: '已完成',
  statusFailed: '已终止'
};

const EN_STRINGS: UiStrings = {
  appName: 'SwarmHelm',
  unofficialBanner: 'Unofficial · Compatible with openJiuwen / JiuwenSwarm v0.2.11',
  tabSwarm: 'Swarm',
  tabApprovals: 'Inbox',
  tabDispatch: 'Dispatch',
  tabNodes: 'Nodes',
  statusDemo: 'Demo · v0.2.11',
  statusConnected: 'Connected',
  statusConnecting: 'Connecting',
  statusDisconnected: 'Offline',
  statusError: 'Error',
  statRunning: 'Running',
  statPending: 'Pending',
  statToday: 'Today',
  statTokens: 'Tokens',
  statCost: 'Est. cost',
  activeRunsTitle: 'Runs',
  agentsTitle: 'Agents',
  artifactsTitle: 'Artifacts',
  filterAll: 'All',
  filterHigh: 'High risk',
  filterPending: 'Pending',
  emptyApprovals: 'No pending approvals',
  emptyRuns: 'No active runs',
  highRiskTag: 'High risk',
  mediumRiskTag: 'Medium',
  lowRiskTag: 'Low',
  approveBtn: 'Approve',
  rejectBtn: 'Reject',
  approvedTag: 'Approved',
  rejectedTag: 'Rejected',
  viewDetail: 'Inspect context & diff',
  pauseBtn: 'Pause',
  resumeBtn: 'Resume',
  stopBtn: 'Stop',
  dispatchTitle: 'Dispatch task',
  dispatchPlaceholder: 'Describe the task for your Swarm...',
  dispatchSessionHint: 'Session ID (optional)',
  dispatchBtn: 'Send task',
  dispatchOkDemo: 'Dispatched to local Mock Gateway',
  dispatchOkLive: 'Sent to Gateway',
  dispatchEmptyErr: 'Enter a task prompt first',
  modeWork: 'Work',
  modeCode: 'Code',
  modeSwarm: 'Swarm',
  modeSingle: 'Single',
  nodesTitle: 'Gateways',
  demoModeLabel: 'Offline demo mode',
  demoModeHint: 'Uses built-in v0.2.11 mock data without a server',
  addNodeBtn: 'Add gateway',
  checkHealthBtn: 'Check health',
  healthOk: 'Health check OK',
  healthFail: 'Health check failed',
  appearanceTitle: 'Appearance',
  appearanceSystem: 'System',
  appearanceLight: 'Light',
  appearanceDark: 'Dark',
  languageTitle: 'Language',
  aboutBtn: 'About & notice',
  aboutTitle: 'About SwarmHelm',
  aboutBody: 'SwarmHelm is an unofficial third-party mobile console for self-hosted openJiuwen / JiuwenSwarm gateways. It connects directly to your endpoint with no relay server, no embedded LLM, and no API keys.\n\nv0.1 note: bearer tokens stay in session memory only and are never written to disk. v1.0 adds Asset Store Kit and biometric approval.',
  upstreamTagLabel: 'Protocol baseline: openJiuwen-ai/jiuwenswarm v0.2.11',
  sheetNodeTitle: 'Add gateway endpoint',
  nodeLabelPlaceholder: 'Label (e.g. macmini-prod)',
  nodeUrlPlaceholder: 'https://your-gateway:19000',
  nodeTokenPlaceholder: 'Bearer token (optional, memory only)',
  allowLanLabel: 'Allow LAN HTTP/WS (local test only)',
  tokenMemoryNote: 'HTTPS/WSS required by default. Tokens are never logged or saved to disk.',
  saveBtn: 'Save node',
  cancelBtn: 'Cancel',
  closeBtn: 'Close',
  diffTitle: 'Diff preview',
  reasonLabel: 'Reason',
  confirmHighRiskTitle: 'Confirm high-risk action',
  confirmHighRiskBody: 'This action may be irreversible. Confirming sends approval to your gateway.',
  confirmApproveBtn: 'Confirm approve',
  statusWaiting: 'Waiting',
  statusRunning: 'Running',
  statusPaused: 'Paused',
  statusCompleted: 'Done',
  statusFailed: 'Stopped'
};

export function getUiStrings(locale: LocaleCode): UiStrings {
  return locale === 'zh-CN' ? ZH_STRINGS : EN_STRINGS;
}

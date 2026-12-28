import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { LengthMetrics, uiMaterial } from '@kit.ArkUI';
import {
  AgentNode,
  AppearanceMode,
  ApprovalItem,
  ArtifactItem,
  GatewayEndpoint,
  LocaleCode,
  SheetKind,
  SwarmMode,
  SwarmPreferences,
  SwarmRun,
  SwarmStateSnapshot,
  SwarmStats,
  SwarmTab
} from '../model/SwarmTypes';
import { parsePairingQr, validateGatewayUrl } from '../engine/protocol_adapter';
import {
  appendDispatchedRun,
  applyRunControl,
  computeSwarmStats,
  formatDurationCompact,
  formatTokensCompact,
  ingestInteractionEvent,
  resolveApprovalIdempotent
} from '../engine/swarm_state';
import { createDemoSnapshot, createMockDispatchedRun } from '../engine/mock_gateway';
import { DEFAULT_PREFS, VaultStore } from '../services/VaultStore';
import { getUiStrings, LOCALE_OPTIONS, LocaleOption, UiStrings } from '../services/SwarmI18n';
import { GatewayClient } from '../services/GatewayClient';
import { GatewayWsClient } from '../services/GatewayWsClient';
import { verifyHighRiskApproval } from '../services/AuthGuard';
import { scanGatewayQr } from '../services/ScanPairing';
import { syncSwarmWidgets } from '../services/FormSyncService';

@Entry
@Component
struct Index {
  private vault: VaultStore = new VaultStore();
  private client: GatewayClient = new GatewayClient();
  private wsClient: GatewayWsClient = new GatewayWsClient();

  @StorageProp('currentColorMode') systemColorMode: number = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
  @StorageProp('swarmhelmTopInsetPx') topInsetPx: number = 0;
  @StorageProp('swarmhelmBottomInsetPx') bottomInsetPx: number = 0;
  @StorageProp('swarmhelmWindowHeightPx') windowHeightPx: number = 0;
  @StorageProp('pendingQuickTab') @Watch('onQuickTabChange') pendingQuickTab: string = '';

  @State private prefs: SwarmPreferences = DEFAULT_PREFS;
  @State private locale: LocaleCode = DEFAULT_PREFS.locale;
  @State private state: SwarmStateSnapshot = createDemoSnapshot(Date.now());
  @State private activeTab: SwarmTab = 'swarm';
  @State private approvalFilter: 'all' | 'high' | 'pending' = 'all';
  @State private wsConnected: boolean = false;

  @State private dispatchPrompt: string = '';
  @State private dispatchMode: SwarmMode = 'swarm';
  @State private dispatchSessionId: string = '';
  @State private dispatchFeedback: string = '';

  @State private statusBanner: string = '';
  @State private showSheet: boolean = false;
  @State private sheetKind: SheetKind = 'none';
  @State private selectedRunId: string = '';
  @State private selectedApprovalId: string = '';
  @State private selectedArtifactId: string = '';
  @State private confirmHighRiskId: string = '';
  @State private decisionNote: string = '';

  @State private draftNodeLabel: string = '';
  @State private draftNodeUrl: string = '';
  @State private draftNodeToken: string = '';
  @State private draftNodeAllowLan: boolean = false;
  @State private draftNodeError: string = '';
  @State private isCheckingHealth: boolean = false;

  aboutToAppear(): void {
    this.bootstrap();
    this.consumeQuickTab();
  }

  aboutToDisappear(): void {
    this.wsClient.disconnect();
  }

  private onQuickTabChange(): void {
    this.consumeQuickTab();
  }

  private consumeQuickTab(): void {
    const tab: string = this.pendingQuickTab;
    if (tab === 'swarm' || tab === 'approvals' || tab === 'dispatch' || tab === 'nodes') {
      this.activeTab = tab as SwarmTab;
      AppStorage.setOrCreate<string>('pendingQuickTab', '');
    }
  }

  private pushWidgetSync(): void {
    try {
      const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const stats: SwarmStats = computeSwarmStats(this.state);
      const label: string = this.prefs.demoMode ? this.s().statusDemo : this.activeEndpoint().label;
      syncSwarmWidgets(ctx, stats.runningCount, stats.waitingApprovalCount, stats.highRiskCount, label);
    } catch (_err) {
      // Ignore on previewer.
    }
  }

  private async resolveToken(endpointId: string): Promise<string> {
    return await this.vault.loadTokenSecure(endpointId);
  }

  private toggleWsConnection(ep: GatewayEndpoint): void {
    if (ep.isDemo) {
      this.statusBanner = this.s().statusDemo;
      return;
    }
    if (this.wsConnected) {
      this.wsClient.disconnect();
      this.wsConnected = false;
      this.statusBanner = this.s().statusDisconnected;
      return;
    }
    this.resolveToken(ep.id).then((token: string) => {
      const started: boolean = this.wsClient.connect(ep.baseUrl, token, ep.allowInsecureLan, {
        onOpen: () => {
          this.wsConnected = true;
          this.statusBanner = this.s().wsLiveTag;
        },
        onInteraction: (evt) => {
          this.state = ingestInteractionEvent(this.state, evt, Date.now());
          this.pushWidgetSync();
        },
        onClose: (_reason: string) => {
          this.wsConnected = false;
        },
        onError: (msg: string) => {
          this.wsConnected = false;
          this.statusBanner = msg;
        }
      });
      if (!started) {
        this.wsConnected = false;
      }
    });
  }

  private async handleScanQr(): Promise<void> {
    try {
      const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const res = await scanGatewayQr(ctx);
      if (!res.ok) {
        this.draftNodeError = this.s().scanFail;
        return;
      }
      const parsed = parsePairingQr(res.rawValue);
      if (!parsed.valid) {
        this.draftNodeError = parsed.errorCode;
        return;
      }
      this.draftNodeLabel = parsed.label;
      this.draftNodeUrl = parsed.url;
      this.draftNodeToken = parsed.token;
      this.draftNodeAllowLan = parsed.allowInsecureLan;
      this.draftNodeError = '';
      this.statusBanner = this.s().scanOk;
    } catch (_err) {
      this.draftNodeError = this.s().scanFail;
    }
  }

  private async bootstrap(): Promise<void> {
    try {
      const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await this.vault.init(ctx);
      const savedPrefs: SwarmPreferences = await this.vault.loadPreferences();
      const savedEndpoints: Array<GatewayEndpoint> = await this.vault.loadEndpoints();
      this.prefs = savedPrefs;
      this.locale = savedPrefs.locale;
      this.applyAppearance(savedPrefs.appearance);
      if (savedEndpoints.length > 0) {
        const mergedEndpoints: Array<GatewayEndpoint> = this.state.endpoints.slice();
        for (let i: number = 0; i < savedEndpoints.length; i++) {
          const item: GatewayEndpoint = savedEndpoints[i];
          if (!item.isDemo) {
            mergedEndpoints.push(item);
          }
        }
        this.state = {
          endpoints: mergedEndpoints,
          activeEndpointId: savedPrefs.activeEndpointId,
          connectionState: savedPrefs.demoMode ? 'demo' : 'disconnected',
          lastError: '',
          runs: savedPrefs.demoMode ? this.state.runs : [],
          agents: savedPrefs.demoMode ? this.state.agents : [],
          approvals: savedPrefs.demoMode ? this.state.approvals : [],
          artifacts: savedPrefs.demoMode ? this.state.artifacts : [],
          seenEventIds: this.state.seenEventIds,
          completedToday: savedPrefs.demoMode ? this.state.completedToday : 0,
          lastSyncAt: Date.now()
        };
      }
      this.pushWidgetSync();
    } catch (_err) {
      // Keep demo snapshot ready.
    }
  }

  private s(): UiStrings {
    return getUiStrings(this.locale);
  }

  private isDark(): boolean {
    if (this.prefs.appearance === 'dark') {
      return true;
    }
    if (this.prefs.appearance === 'light') {
      return false;
    }
    return this.systemColorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  }

  private cBgCanvas(): string { return this.isDark() ? '#FF000000' : '#FFF1F3F5'; }
  private cBgSurface(): string { return this.isDark() ? '#FF1C1C1E' : '#FFFFFFFF'; }
  private cBgElevated(): string { return this.isDark() ? '#FF2C2C2E' : '#FFF6F8FA'; }
  private cHairline(): string { return this.isDark() ? '#1FFFFFFF' : '#14000000'; }
  private cTextPrimary(): string { return this.isDark() ? '#FFF5F7FA' : '#FF111827'; }
  private cTextSecondary(): string { return this.isDark() ? '#FF9CA3AF' : '#FF5B6472'; }
  private cAccent(): string { return this.isDark() ? '#FF3B82F6' : '#FF0A59F7'; }
  private cAccentSoft(): string { return this.isDark() ? '#263B82F6' : '#1A0A59F7'; }
  private cRunning(): string { return this.isDark() ? '#FF22D3EE' : '#FF0891B2'; }
  private cWaiting(): string { return this.isDark() ? '#FFF59E0B' : '#FFD97706'; }
  private cWaitingSoft(): string { return this.isDark() ? '#26F59E0B' : '#1AD97706'; }
  private cSuccess(): string { return this.isDark() ? '#FF2EC28A' : '#FF0A7D56'; }
  private cDanger(): string { return this.isDark() ? '#FFF87171' : '#FFDC2626'; }
  private cDangerSoft(): string { return this.isDark() ? '#26F87171' : '#1ADC2626'; }

  private supportsImmersiveMaterial(): boolean {
    try {
      return uiMaterial.isImmersiveMaterialSupported();
    } catch (_err) {
      return false;
    }
  }

  private topSafeVp(): number {
    try {
      const vp: number = this.getUIContext().px2vp(this.topInsetPx);
      return vp > 0 ? vp : 38;
    } catch (_err) {
      return 38;
    }
  }

  private bottomSafeVp(): number {
    try {
      const vp: number = this.getUIContext().px2vp(this.bottomInsetPx);
      return vp > 0 ? vp : 20;
    } catch (_err) {
      return 20;
    }
  }

  private sheetScrollMaxHeight(): number {
    try {
      const winVp: number = this.windowHeightPx > 0 ? this.getUIContext().px2vp(this.windowHeightPx) : 780;
      const clamped: number = Math.round(winVp * 0.72) - 96;
      return Math.max(260, Math.min(clamped, 580));
    } catch (_err) {
      return 440;
    }
  }

  private applyAppearance(mode: AppearanceMode): void {
    try {
      const ctx: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const target: ConfigurationConstant.ColorMode =
        mode === 'dark'
          ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK
          : mode === 'light'
            ? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT
            : ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
      ctx.getApplicationContext().setColorMode(target);
    } catch (_err) {
      // Ignore on previewer.
    }
  }

  private async updatePrefs(next: SwarmPreferences): Promise<void> {
    this.prefs = next;
    this.locale = next.locale;
    this.applyAppearance(next.appearance);
    await this.vault.savePreferences(next);
  }

  private activeEndpoint(): GatewayEndpoint {
    for (let i: number = 0; i < this.state.endpoints.length; i++) {
      if (this.state.endpoints[i].id === this.state.activeEndpointId) {
        return this.state.endpoints[i];
      }
    }
    return this.state.endpoints[0];
  }

  private openSheet(kind: SheetKind): void {
    this.sheetKind = kind;
    this.showSheet = true;
  }

  private closeSheet(): void {
    this.showSheet = false;
    this.sheetKind = 'none';
    this.confirmHighRiskId = '';
    this.decisionNote = '';
    this.draftNodeError = '';
  }

  private filteredApprovals(): Array<ApprovalItem> {
    const out: Array<ApprovalItem> = [];
    const list: Array<ApprovalItem> = this.state.approvals;
    const filter: 'all' | 'high' | 'pending' = this.approvalFilter;
    for (let i: number = 0; i < list.length; i++) {
      const item: ApprovalItem = list[i];
      if (filter === 'high' && item.risk !== 'high') {
        continue;
      }
      if (filter === 'pending' && item.status !== 'pending') {
        continue;
      }
      out.push(item);
    }
    return out;
  }

  private findRun(runId: string): SwarmRun | null {
    for (let i: number = 0; i < this.state.runs.length; i++) {
      if (this.state.runs[i].id === runId) {
        return this.state.runs[i];
      }
    }
    return null;
  }

  private findApproval(approvalId: string): ApprovalItem | null {
    for (let i: number = 0; i < this.state.approvals.length; i++) {
      if (this.state.approvals[i].id === approvalId) {
        return this.state.approvals[i];
      }
    }
    return null;
  }

  private findArtifact(artifactId: string): ArtifactItem | null {
    for (let i: number = 0; i < this.state.artifacts.length; i++) {
      if (this.state.artifacts[i].id === artifactId) {
        return this.state.artifacts[i];
      }
    }
    return null;
  }

  private riskLabel(risk: string): string {
    if (risk === 'high') {
      return this.s().highRiskTag;
    }
    if (risk === 'medium') {
      return this.s().mediumRiskTag;
    }
    return this.s().lowRiskTag;
  }

  private riskColor(risk: string): string {
    if (risk === 'high') {
      return this.cDanger();
    }
    if (risk === 'medium') {
      return this.cWaiting();
    }
    return this.cAccent();
  }

  private runStatusColor(status: string): string {
    if (status === 'waiting') {
      return this.cWaiting();
    }
    if (status === 'running') {
      return this.cRunning();
    }
    if (status === 'completed') {
      return this.cSuccess();
    }
    if (status === 'failed') {
      return this.cDanger();
    }
    return this.cTextSecondary();
  }

  private runStatusLabel(status: string): string {
    if (status === 'waiting') {
      return this.s().statusWaiting;
    }
    if (status === 'running') {
      return this.s().statusRunning;
    }
    if (status === 'paused') {
      return this.s().statusPaused;
    }
    if (status === 'completed') {
      return this.s().statusCompleted;
    }
    return this.s().statusFailed;
  }

  private connectionLabel(): string {
    if (this.prefs.demoMode || this.state.connectionState === 'demo') {
      return this.s().statusDemo;
    }
    if (this.state.connectionState === 'connected') {
      return this.s().statusConnected + ' · ' + this.activeEndpoint().lastLatencyMs + ' ms';
    }
    if (this.state.connectionState === 'connecting') {
      return this.s().statusConnecting;
    }
    if (this.state.connectionState === 'error') {
      return this.s().statusError;
    }
    return this.s().statusDisconnected;
  }

  private connectionColor(): string {
    if (this.prefs.demoMode || this.state.connectionState === 'connected') {
      return this.cSuccess();
    }
    if (this.state.connectionState === 'connecting') {
      return this.cWaiting();
    }
    if (this.state.connectionState === 'error') {
      return this.cDanger();
    }
    return this.cTextSecondary();
  }

  private async handleApprovalAction(item: ApprovalItem, approve: boolean, confirmed: boolean): Promise<void> {
    if (item.status !== 'pending') {
      return;
    }
    if (approve && item.risk === 'high' && this.prefs.requireConfirmHighRisk && !confirmed) {
      this.selectedApprovalId = item.id;
      this.confirmHighRiskId = item.id;
      this.openSheet('approval_detail');
      return;
    }
    if (approve && item.risk === 'high' && !this.prefs.demoMode) {
      const auth = await verifyHighRiskApproval(this.s().confirmHighRiskTitle);
      if (!auth.authenticated) {
        this.statusBanner = this.s().authCancelledMsg;
        return;
      }
    }
    const decisionAction: string = approve ? 'approve_once' : 'continue_without_overlay';
    if (!this.prefs.demoMode) {
      const ep: GatewayEndpoint = this.activeEndpoint();
      const token: string = await this.resolveToken(ep.id);
      const res = await this.client.sendApprovalAnswer(
        ep.baseUrl,
        token,
        ep.allowInsecureLan,
        'req_' + Date.now(),
        item.sessionId,
        item.requestId,
        decisionAction,
        this.decisionNote
      );
      if (!res.ok) {
        this.statusBanner = res.errorMessage;
        return;
      }
    }
    this.state = resolveApprovalIdempotent(
      this.state,
      item.id,
      approve ? 'approved' : 'rejected',
      decisionAction,
      this.decisionNote,
      Date.now()
    );
    this.pushWidgetSync();
    this.confirmHighRiskId = '';
    this.decisionNote = '';
    this.statusBanner = approve ? this.s().approvedTag : this.s().rejectedTag;
    if (this.showSheet && this.sheetKind === 'approval_detail') {
      this.closeSheet();
    }
  }

  private async handleRunControl(run: SwarmRun, action: 'pause' | 'resume' | 'stop'): Promise<void> {
    if (!this.prefs.demoMode) {
      const ep: GatewayEndpoint = this.activeEndpoint();
      const token: string = await this.resolveToken(ep.id);
      const res = await this.client.controlSwarmflow(ep.baseUrl, token, ep.allowInsecureLan, run.sessionId, run.id, action);
      if (!res.ok) {
        this.statusBanner = res.errorMessage;
        return;
      }
    }
    this.state = applyRunControl(this.state, run.id, action, Date.now());
    this.pushWidgetSync();
    this.closeSheet();
  }

  private async handleDispatch(): Promise<void> {
    const prompt: string = this.dispatchPrompt.trim();
    if (prompt.length === 0) {
      this.dispatchFeedback = this.s().dispatchEmptyErr;
      return;
    }
    const nowMs: number = Date.now();
    const sessionId: string = this.dispatchSessionId.trim().length > 0
      ? this.dispatchSessionId.trim()
      : 'sess_' + (nowMs % 100000);
    if (this.prefs.demoMode) {
      const run: SwarmRun = createMockDispatchedRun(prompt, this.dispatchMode, sessionId, nowMs);
      this.state = appendDispatchedRun(this.state, run, null, nowMs);
      this.pushWidgetSync();
      this.dispatchPrompt = '';
      this.dispatchSessionId = '';
      this.dispatchFeedback = this.s().dispatchOkDemo;
      this.activeTab = 'swarm';
      return;
    }
    const ep: GatewayEndpoint = this.activeEndpoint();
    const token: string = await this.resolveToken(ep.id);
    const res = await this.client.dispatchTask(
      ep.baseUrl,
      token,
      ep.allowInsecureLan,
      'req_' + nowMs,
      sessionId,
      prompt,
      this.dispatchMode
    );
    if (!res.ok) {
      this.dispatchFeedback = res.errorMessage;
      return;
    }
    const run: SwarmRun = createMockDispatchedRun(prompt, this.dispatchMode, sessionId, nowMs);
    this.state = appendDispatchedRun(this.state, run, null, nowMs);
    this.pushWidgetSync();
    this.dispatchPrompt = '';
    this.dispatchSessionId = '';
    this.dispatchFeedback = this.s().dispatchOkLive;
    this.activeTab = 'swarm';
  }

  private async handleCheckHealth(ep: GatewayEndpoint): Promise<void> {
    let checking: boolean = true;
    this.isCheckingHealth = checking;
    let banner: string = '';
    if (ep.isDemo) {
      checking = false;
      this.isCheckingHealth = checking;
      this.statusBanner = this.s().healthOk + ' · 38 ms';
      return;
    }
    const token: string = await this.resolveToken(ep.id);
    const res = await this.client.checkHealth(ep.baseUrl, token, ep.allowInsecureLan);
    checking = false;
    this.isCheckingHealth = checking;
    if (res.ok) {
      const currentState: SwarmStateSnapshot = this.state;
      const updatedEndpoints: Array<GatewayEndpoint> = [];
      for (let i: number = 0; i < currentState.endpoints.length; i++) {
        const item: GatewayEndpoint = currentState.endpoints[i];
        if (item.id === ep.id) {
          updatedEndpoints.push({
            id: item.id,
            label: item.label,
            baseUrl: item.baseUrl,
            allowInsecureLan: item.allowInsecureLan,
            isDemo: item.isDemo,
            lastLatencyMs: res.latencyMs,
            lastHealthyAt: Date.now()
          });
        } else {
          updatedEndpoints.push(item);
        }
      }
      this.state = {
        endpoints: updatedEndpoints,
        activeEndpointId: ep.id,
        connectionState: 'connected',
        lastError: '',
        runs: currentState.runs,
        agents: currentState.agents,
        approvals: currentState.approvals,
        artifacts: currentState.artifacts,
        seenEventIds: currentState.seenEventIds,
        completedToday: currentState.completedToday,
        lastSyncAt: Date.now()
      };
      banner = this.s().healthOk + ' · ' + res.latencyMs + ' ms';
      this.statusBanner = banner;
      return;
    }
    banner = this.s().healthFail + ': ' + res.errorMessage;
    this.statusBanner = banner;
  }

  private async handleSaveNode(): Promise<void> {
    const rawUrl: string = this.draftNodeUrl;
    const allowLan: boolean = this.draftNodeAllowLan;
    const check = validateGatewayUrl(rawUrl, allowLan);
    if (!check.valid) {
      this.draftNodeError = check.errorCode;
      return;
    }
    const rawLabel: string = this.draftNodeLabel.trim();
    const label: string = rawLabel.length > 0 ? rawLabel : check.normalizedUrl;
    const newId: string = 'ep_' + Date.now();
    const ep: GatewayEndpoint = {
      id: newId,
      label: label,
      baseUrl: check.normalizedUrl,
      allowInsecureLan: this.draftNodeAllowLan,
      isDemo: false,
      lastLatencyMs: 0,
      lastHealthyAt: 0
    };
    await this.vault.saveTokenSecure(newId, this.draftNodeToken);
    const nextEndpoints: Array<GatewayEndpoint> = this.state.endpoints.slice();
    nextEndpoints.push(ep);
    await this.vault.saveEndpoints(nextEndpoints.filter((item: GatewayEndpoint): boolean => !item.isDemo));
    this.state = {
      endpoints: nextEndpoints,
      activeEndpointId: newId,
      connectionState: 'disconnected',
      lastError: '',
      runs: this.state.runs,
      agents: this.state.agents,
      approvals: this.state.approvals,
      artifacts: this.state.artifacts,
      seenEventIds: this.state.seenEventIds,
      completedToday: this.state.completedToday,
      lastSyncAt: Date.now()
    };
    await this.updatePrefs({
      locale: this.prefs.locale,
      appearance: this.prefs.appearance,
      demoMode: false,
      activeEndpointId: newId,
      requireConfirmHighRisk: this.prefs.requireConfirmHighRisk
    });
    this.draftNodeLabel = '';
    this.draftNodeUrl = '';
    this.draftNodeToken = '';
    this.draftNodeAllowLan = false;
    this.closeSheet();
  }

  private toggleDemoMode(enabled: boolean): void {
    const nowMs: number = Date.now();
    if (enabled) {
      this.wsClient.disconnect();
      this.wsConnected = false;
      const demo: SwarmStateSnapshot = createDemoSnapshot(nowMs);
      const custom: Array<GatewayEndpoint> = this.state.endpoints.filter((e: GatewayEndpoint): boolean => !e.isDemo);
      const merged: Array<GatewayEndpoint> = demo.endpoints.concat(custom);
      this.state = {
        endpoints: merged,
        activeEndpointId: 'ep_demo_local',
        connectionState: 'demo',
        lastError: '',
        runs: demo.runs,
        agents: demo.agents,
        approvals: demo.approvals,
        artifacts: demo.artifacts,
        seenEventIds: demo.seenEventIds,
        completedToday: demo.completedToday,
        lastSyncAt: nowMs
      };
      this.updatePrefs({
        locale: this.prefs.locale,
        appearance: this.prefs.appearance,
        demoMode: true,
        activeEndpointId: 'ep_demo_local',
        requireConfirmHighRisk: this.prefs.requireConfirmHighRisk
      });
    } else {
      const custom: Array<GatewayEndpoint> = this.state.endpoints.filter((e: GatewayEndpoint): boolean => !e.isDemo);
      const nextId: string = custom.length > 0 ? custom[0].id : 'ep_demo_local';
      this.state = {
        endpoints: this.state.endpoints,
        activeEndpointId: nextId,
        connectionState: 'disconnected',
        lastError: '',
        runs: [],
        agents: [],
        approvals: [],
        artifacts: [],
        seenEventIds: [],
        completedToday: 0,
        lastSyncAt: nowMs
      };
      this.updatePrefs({
        locale: this.prefs.locale,
        appearance: this.prefs.appearance,
        demoMode: false,
        activeEndpointId: nextId,
        requireConfirmHighRisk: this.prefs.requireConfirmHighRisk
      });
    }
  }

  private tabLabel(tab: SwarmTab): string {
    if (tab === 'swarm') {
      return this.s().tabSwarm;
    }
    if (tab === 'approvals') {
      return this.s().tabApprovals;
    }
    if (tab === 'dispatch') {
      return this.s().tabDispatch;
    }
    return this.s().tabNodes;
  }

  private headerTitleFor(tab: SwarmTab): string {
    if (tab === 'swarm') {
      return this.s().appName;
    }
    if (tab === 'approvals') {
      return this.s().tabApprovals;
    }
    if (tab === 'dispatch') {
      return this.s().dispatchTitle;
    }
    return this.s().nodesTitle;
  }

  private headerSubtitleFor(tab: SwarmTab): string {
    if (tab === 'swarm') {
      return this.s().unofficialBanner;
    }
    if (tab === 'approvals') {
      return computeSwarmStats(this.state).waitingApprovalCount + ' ' + this.s().statPending;
    }
    if (tab === 'dispatch') {
      return this.s().upstreamTagLabel;
    }
    return this.activeEndpoint().baseUrl;
  }

  @Builder
  private headerBlock(tab: SwarmTab) {
    Column({ space: 4 }) {
      Row({ space: 10 }) {
        Text(this.headerTitleFor(tab))
          .id('swarmhelm_page_title')
          .fontSize(26)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.cTextPrimary())
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Row({ space: 6 }) {
          Circle({ width: 7, height: 7 })
            .fill(this.connectionColor())
          Text(this.connectionLabel())
            .fontSize(12)
            .fontColor(this.cTextSecondary())
            .fontFeature('"tnum" 1')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
        .borderRadius(999)
        .backgroundColor(this.cBgSurface())
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(this.headerSubtitleFor(tab))
        .fontSize(12)
        .fontColor(this.cTextSecondary())
        .width('100%')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .padding({ top: this.topSafeVp() + 10, left: 0, right: 0, bottom: 6 })
  }

  @Builder
  private buildSwarmTab() {
    Column({ space: 12 }) {
      this.headerBlock('swarm')

      // Summary card
      Column({ space: 12 }) {
        Row() {
          this.statCell('running', '' + computeSwarmStats(this.state).runningCount, this.cRunning())
          this.statCell('pending', '' + computeSwarmStats(this.state).waitingApprovalCount, this.cWaiting())
          this.statCell('today', '' + computeSwarmStats(this.state).completedToday, this.cTextPrimary())
        }
        .width('100%')

        Divider().color(this.cHairline()).strokeWidth(0.5)

        Row() {
          Text(this.s().statTokens + ': ' + formatTokensCompact(computeSwarmStats(this.state).totalTokens))
            .fontSize(12)
            .fontColor(this.cTextSecondary())
            .fontFeature('"tnum" 1')
          Blank()
          Text(this.s().statCost + ': $' + computeSwarmStats(this.state).totalCostUsd.toFixed(2))
            .fontSize(12)
            .fontColor(this.cTextSecondary())
            .fontFeature('"tnum" 1')
        }
        .width('100%')
      }
      .padding(16)
      .width('100%')
      .borderRadius(20)
      .backgroundColor(this.cBgSurface())

      // Runs section
      Row() {
        Text(this.s().activeRunsTitle)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.cTextPrimary())
        Blank()
      }
      .width('100%')
      .padding({ top: 4 })

      if (this.state.runs.length === 0) {
        Text(this.s().emptyRuns)
          .fontSize(14)
          .fontColor(this.cTextSecondary())
          .padding(24)
          .width('100%')
          .textAlign(TextAlign.Center)
          .borderRadius(18)
          .backgroundColor(this.cBgSurface())
      } else {
        ForEach(this.state.runs, (run: SwarmRun) => {
          this.runCard(run)
        }, (run: SwarmRun): string => run.id + '_' + run.status + '_' + run.progressPercent + '_' + this.locale)
      }

      // Agents section
      if (this.state.agents.length > 0) {
        Row() {
          Text(this.s().agentsTitle)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.cTextPrimary())
          Blank()
        }
        .width('100%')
        .padding({ top: 6 })

        Column({ space: 0 }) {
          ForEach(this.state.agents, (agent: AgentNode, idx: number) => {
            Column() {
              Row({ space: 10 }) {
                Circle({ width: 8, height: 8 })
                  .fill(agent.status === 'waiting' ? this.cWaiting() :
                    agent.status === 'working' ? this.cRunning() : this.cSuccess())
                Column({ space: 2 }) {
                  Text(agent.name)
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.cTextPrimary())
                  Text(agent.role + ' · ' + agent.currentTask)
                    .fontSize(12)
                    .fontColor(this.cTextSecondary())
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 12, bottom: 12 })

              if (idx < this.state.agents.length - 1) {
                Divider().color(this.cHairline()).strokeWidth(0.5).margin({ left: 32 })
              }
            }
          }, (agent: AgentNode): string => agent.id + '_' + agent.status)
        }
        .width('100%')
        .borderRadius(18)
        .backgroundColor(this.cBgSurface())
      }
    }
    .padding({ left: 16, right: 16, bottom: this.bottomSafeVp() + 92 })
    .width('100%')
  }

  private statLabel(kind: 'running' | 'pending' | 'today'): string {
    if (kind === 'running') {
      return this.s().statRunning;
    }
    if (kind === 'pending') {
      return this.s().statPending;
    }
    return this.s().statToday;
  }

  @Builder
  private statCell(kind: 'running' | 'pending' | 'today', value: string, tone: string) {
    Column({ space: 3 }) {
      Text(value)
        .fontSize(26)
        .fontWeight(FontWeight.Bold)
        .fontColor(tone)
        .fontFeature('"tnum" 1')
      Text(this.statLabel(kind))
        .fontSize(12)
        .fontColor(this.cTextSecondary())
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private runCard(run: SwarmRun) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Circle({ width: 8, height: 8 })
          .fill(this.runStatusColor(run.status))
        Text(run.title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.cTextPrimary())
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(run.mode.toUpperCase())
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.cAccent())
          .padding({ left: 7, right: 7, top: 3, bottom: 3 })
          .borderRadius(6)
          .backgroundColor(this.cAccentSoft())
      }
      .width('100%')

      Row() {
        Text(run.leaderName + ' · ' + run.workerCount + 'w · ' + formatDurationCompact(run.elapsedSec))
          .fontSize(12)
          .fontColor(this.cTextSecondary())
          .fontFeature('"tnum" 1')
        Blank()
        Text(this.runStatusLabel(run.status) + ' · ' + run.progressPercent + '%')
          .fontSize(12)
          .fontColor(this.runStatusColor(run.status))
          .fontFeature('"tnum" 1')
      }
      .width('100%')

      Progress({ value: run.progressPercent, total: 100, type: ProgressType.Linear })
        .width('100%')
        .height(4)
        .color(this.runStatusColor(run.status))
        .backgroundColor(this.cHairline())
    }
    .padding(14)
    .width('100%')
    .borderRadius(18)
    .backgroundColor(this.cBgSurface())
    .id('run_card_' + run.id)
    .onClick(() => {
      this.selectedRunId = run.id;
      this.openSheet('run_detail');
    })
  }

  @Builder
  private buildApprovalsTab() {
    Column({ space: 12 }) {
      this.headerBlock('approvals')

      Row({ space: 8 }) {
        this.filterChip('all')
        this.filterChip('high')
        this.filterChip('pending')
      }
      .width('100%')

      if (this.statusBanner.length > 0) {
        Text(this.statusBanner)
          .fontSize(12)
          .fontColor(this.cAccent())
          .padding({ left: 12, right: 12, top: 8, bottom: 8 })
          .borderRadius(12)
          .backgroundColor(this.cAccentSoft())
          .width('100%')
      }

      if (this.filteredApprovals().length === 0) {
        Text(this.s().emptyApprovals)
          .fontSize(14)
          .fontColor(this.cTextSecondary())
          .padding(32)
          .width('100%')
          .textAlign(TextAlign.Center)
          .borderRadius(18)
          .backgroundColor(this.cBgSurface())
      } else {
        ForEach(this.filteredApprovals(), (item: ApprovalItem) => {
          this.approvalCard(item)
        }, (item: ApprovalItem): string => item.id + '_' + item.status + '_' + this.locale)
      }
    }
    .padding({ left: 16, right: 16, bottom: this.bottomSafeVp() + 92 })
    .width('100%')
  }

  private filterLabel(key: 'all' | 'high' | 'pending'): string {
    if (key === 'all') {
      return this.s().filterAll;
    }
    if (key === 'high') {
      return this.s().filterHigh + ' ' + computeSwarmStats(this.state).highRiskCount;
    }
    return this.s().filterPending;
  }

  @Builder
  private filterChip(key: 'all' | 'high' | 'pending') {
    Text(this.filterLabel(key))
      .id('filter_' + key)
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.approvalFilter === key ? '#FFFFFFFF' : this.cTextPrimary())
      .padding({ left: 12, right: 12, top: 7, bottom: 7 })
      .borderRadius(999)
      .backgroundColor(this.approvalFilter === key ? this.cAccent() : this.cBgSurface())
      .onClick(() => {
        this.approvalFilter = key;
      })
  }

  @Builder
  private approvalCard(item: ApprovalItem) {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text(this.riskLabel(item.risk))
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.riskColor(item.risk))
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .borderRadius(6)
          .backgroundColor(item.risk === 'high' ? this.cDangerSoft() : this.cWaitingSoft())
        Text(item.kind)
          .fontSize(11)
          .fontColor(this.cTextSecondary())
        Blank()
        Text(item.status === 'approved' ? this.s().approvedTag :
          item.status === 'rejected' ? this.s().rejectedTag : item.agentName)
          .fontSize(11)
          .fontColor(item.status === 'approved' ? this.cSuccess() :
            item.status === 'rejected' ? this.cDanger() : this.cTextSecondary())
      }
      .width('100%')

      Text(item.title)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.cTextPrimary())
        .width('100%')

      Text(item.commandOrTarget)
        .fontSize(12)
        .fontFamily('monospace')
        .fontColor(this.cTextPrimary())
        .padding(10)
        .width('100%')
        .borderRadius(10)
        .backgroundColor(this.cBgElevated())

      Row() {
        Text(this.s().viewDetail)
          .id('approval_detail_' + item.id)
          .fontSize(12)
          .fontColor(this.cAccent())
          .onClick(() => {
            this.selectedApprovalId = item.id;
            this.confirmHighRiskId = '';
            this.openSheet('approval_detail');
          })
        Blank()
      }
      .width('100%')

      if (item.status === 'pending') {
        Row({ space: 10 }) {
          Button(this.s().rejectBtn)
            .id('btn_reject_' + item.id)
            .layoutWeight(1)
            .height(38)
            .fontSize(14)
            .fontColor(this.cTextPrimary())
            .backgroundColor(this.cBgElevated())
            .borderRadius(12)
            .onClick(() => {
              this.handleApprovalAction(item, false, true);
            })
          Button(this.s().approveBtn)
            .id('btn_approve_' + item.id)
            .layoutWeight(1)
            .height(38)
            .fontSize(14)
            .fontColor('#FFFFFFFF')
            .backgroundColor(item.risk === 'high' ? this.cDanger() : this.cAccent())
            .borderRadius(12)
            .onClick(() => {
              this.handleApprovalAction(item, true, false);
            })
        }
        .width('100%')
      }
    }
    .padding(14)
    .width('100%')
    .borderRadius(18)
    .backgroundColor(this.cBgSurface())
  }

  @Builder
  private buildDispatchTab() {
    Column({ space: 12 }) {
      this.headerBlock('dispatch')

      Column({ space: 12 }) {
        Row({ space: 6 }) {
          this.modeChip('swarm', this.s().modeSwarm)
          this.modeChip('code', this.s().modeCode)
          this.modeChip('work', this.s().modeWork)
          this.modeChip('single', this.s().modeSingle)
        }
        .width('100%')

        TextArea({ placeholder: this.s().dispatchPlaceholder, text: this.dispatchPrompt })
          .id('dispatch_prompt_input')
          .height(120)
          .fontSize(14)
          .fontColor(this.cTextPrimary())
          .placeholderColor(this.cTextSecondary())
          .backgroundColor(this.cBgElevated())
          .borderRadius(12)
          .onChange((val: string) => {
            this.dispatchPrompt = val;
          })

        TextInput({ placeholder: this.s().dispatchSessionHint, text: this.dispatchSessionId })
          .height(42)
          .fontSize(13)
          .fontColor(this.cTextPrimary())
          .placeholderColor(this.cTextSecondary())
          .backgroundColor(this.cBgElevated())
          .borderRadius(12)
          .onChange((val: string) => {
            this.dispatchSessionId = val;
          })

        if (this.dispatchFeedback.length > 0) {
          Text(this.dispatchFeedback)
            .fontSize(12)
            .fontColor(this.cAccent())
            .width('100%')
        }

        Button(this.s().dispatchBtn)
          .id('btn_dispatch_send')
          .width('100%')
          .height(44)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFFFF')
          .backgroundColor(this.cAccent())
          .borderRadius(14)
          .onClick(() => {
            this.handleDispatch();
          })
      }
      .padding(16)
      .width('100%')
      .borderRadius(20)
      .backgroundColor(this.cBgSurface())

      if (this.state.artifacts.length > 0) {
        Row() {
          Text(this.s().artifactsTitle)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.cTextPrimary())
          Blank()
        }
        .width('100%')
        .padding({ top: 6 })

        ForEach(this.state.artifacts, (art: ArtifactItem) => {
          Column({ space: 4 }) {
            Row() {
              Text(art.title)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.cTextPrimary())
                .layoutWeight(1)
              Text(art.kind.toUpperCase())
                .fontSize(10)
                .fontColor(this.cAccent())
            }
            .width('100%')

            Text(art.summary)
              .fontSize(12)
              .fontColor(this.cTextSecondary())
              .width('100%')
          }
          .padding(14)
          .width('100%')
          .borderRadius(16)
          .backgroundColor(this.cBgSurface())
          .onClick(() => {
            this.selectedArtifactId = art.id;
            this.openSheet('artifact_preview');
          })
        }, (art: ArtifactItem): string => art.id)
      }
    }
    .padding({ left: 16, right: 16, bottom: this.bottomSafeVp() + 92 })
    .width('100%')
  }

  @Builder
  private modeChip(mode: SwarmMode, label: string) {
    Text(label)
      .layoutWeight(1)
      .textAlign(TextAlign.Center)
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.dispatchMode === mode ? '#FFFFFFFF' : this.cTextPrimary())
      .padding({ top: 8, bottom: 8 })
      .borderRadius(10)
      .backgroundColor(this.dispatchMode === mode ? this.cAccent() : this.cBgElevated())
      .onClick(() => {
        this.dispatchMode = mode;
      })
  }

  @Builder
  private buildNodesTab() {
    Column({ space: 12 }) {
      this.headerBlock('nodes')

      // Demo mode toggle card
      Row({ space: 12 }) {
        Column({ space: 3 }) {
          Text(this.s().demoModeLabel)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.cTextPrimary())
          Text(this.s().demoModeHint)
            .fontSize(12)
            .fontColor(this.cTextSecondary())
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Toggle({ type: ToggleType.Switch, isOn: this.prefs.demoMode })
          .selectedColor(this.cAccent())
          .onChange((isOn: boolean) => {
            if (isOn !== this.prefs.demoMode) {
              this.toggleDemoMode(isOn);
            }
          })
      }
      .padding(16)
      .width('100%')
      .borderRadius(18)
      .backgroundColor(this.cBgSurface())

      // Endpoint list
      Column({ space: 8 }) {
        ForEach(this.state.endpoints, (ep: GatewayEndpoint) => {
          Column({ space: 8 }) {
            Row({ space: 8 }) {
              Circle({ width: 8, height: 8 })
                .fill(ep.id === this.state.activeEndpointId ? this.cSuccess() : this.cTextSecondary())
              Text(ep.label)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.cTextPrimary())
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(ep.isDemo ? 'MOCK' : 'LIVE')
                .fontSize(10)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.cAccent())
                .padding({ left: 7, right: 7, top: 3, bottom: 3 })
                .borderRadius(6)
                .backgroundColor(this.cAccentSoft())
            }
            .width('100%')

            Row({ space: 8 }) {
              Text(ep.baseUrl)
                .fontSize(12)
                .fontColor(this.cTextSecondary())
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              if (!ep.isDemo) {
                Button(this.wsConnected ? this.s().wsDisconnectBtn : this.s().wsConnectBtn)
                  .height(30)
                  .fontSize(11)
                  .fontColor(this.wsConnected ? this.cSuccess() : this.cTextPrimary())
                  .backgroundColor(this.cBgElevated())
                  .borderRadius(8)
                  .onClick(() => {
                    this.toggleWsConnection(ep);
                  })
              }
              Button(this.s().checkHealthBtn)
                .height(30)
                .fontSize(12)
                .fontColor(this.cAccent())
                .backgroundColor(this.cAccentSoft())
                .borderRadius(8)
                .onClick(() => {
                  this.handleCheckHealth(ep);
                })
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)
          }
          .padding(14)
          .width('100%')
          .borderRadius(16)
          .backgroundColor(this.cBgSurface())
        }, (ep: GatewayEndpoint): string => ep.id + '_' + ep.lastLatencyMs + '_' + this.locale)

        if (this.statusBanner.length > 0) {
          Text(this.statusBanner)
            .fontSize(12)
            .fontColor(this.cAccent())
            .width('100%')
            .padding({ left: 6, right: 6 })
        }

        Button(this.s().addNodeBtn)
          .id('btn_add_node')
          .width('100%')
          .height(42)
          .fontSize(14)
          .fontColor('#FFFFFFFF')
          .backgroundColor(this.cAccent())
          .borderRadius(14)
          .onClick(() => {
            this.draftNodeError = '';
            this.openSheet('add_endpoint');
          })
      }
      .width('100%')

      // Appearance & language card
      Column({ space: 14 }) {
        Row() {
          Text(this.s().appearanceTitle)
            .fontSize(14)
            .fontColor(this.cTextPrimary())
          Blank()
          Row({ space: 6 }) {
            this.appearanceChip('system')
            this.appearanceChip('light')
            this.appearanceChip('dark')
          }
        }
        .width('100%')

        Divider().color(this.cHairline()).strokeWidth(0.5)

        Column({ space: 8 }) {
          Text(this.s().languageTitle)
            .fontSize(14)
            .fontColor(this.cTextPrimary())
            .width('100%')
          Flex({
            wrap: FlexWrap.Wrap,
            space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(6) }
          }) {
            ForEach(LOCALE_OPTIONS, (opt: LocaleOption) => {
              this.localeChip(opt.code, opt.shortLabel)
            }, (opt: LocaleOption): string => opt.code + '_' + (this.locale === opt.code ? '1' : '0'))
          }
          .width('100%')
        }
        .width('100%')

        Divider().color(this.cHairline()).strokeWidth(0.5)

        Row() {
          Text(this.s().aboutBtn)
            .id('btn_about')
            .fontSize(14)
            .fontColor(this.cAccent())
          Blank()
          Text('v1.0.0')
            .fontSize(12)
            .fontColor(this.cTextSecondary())
            .fontFeature('"tnum" 1')
        }
        .width('100%')
        .id('row_about')
        .onClick(() => {
          this.openSheet('about');
        })
      }
      .padding(16)
      .width('100%')
      .borderRadius(18)
      .backgroundColor(this.cBgSurface())
    }
    .padding({ left: 16, right: 16, bottom: this.bottomSafeVp() + 92 })
    .width('100%')
  }

  private appearanceLabel(mode: AppearanceMode): string {
    if (mode === 'system') {
      return this.s().appearanceSystem;
    }
    if (mode === 'light') {
      return this.s().appearanceLight;
    }
    return this.s().appearanceDark;
  }

  @Builder
  private appearanceChip(mode: AppearanceMode) {
    Text(this.appearanceLabel(mode))
      .id('theme_' + mode)
      .fontSize(12)
      .fontColor(this.prefs.appearance === mode ? '#FFFFFFFF' : this.cTextPrimary())
      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
      .borderRadius(8)
      .backgroundColor(this.prefs.appearance === mode ? this.cAccent() : this.cBgElevated())
      .onClick(() => {
        this.updatePrefs({
          locale: this.prefs.locale,
          appearance: mode,
          demoMode: this.prefs.demoMode,
          activeEndpointId: this.prefs.activeEndpointId,
          requireConfirmHighRisk: this.prefs.requireConfirmHighRisk
        });
      })
  }

  @Builder
  private localeChip(code: LocaleCode, label: string) {
    Text(label)
      .id('locale_' + code)
      .fontSize(12)
      .fontColor(this.prefs.locale === code ? '#FFFFFFFF' : this.cTextPrimary())
      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
      .borderRadius(8)
      .backgroundColor(this.prefs.locale === code ? this.cAccent() : this.cBgElevated())
      .onClick(() => {
        this.updatePrefs({
          locale: code,
          appearance: this.prefs.appearance,
          demoMode: this.prefs.demoMode,
          activeEndpointId: this.prefs.activeEndpointId,
          requireConfirmHighRisk: this.prefs.requireConfirmHighRisk
        });
      })
  }

  @Builder
  private buildFloatingNav() {
    Row({ space: 4 }) {
      this.navItem('swarm', $r('app.media.ic_swarm'), 0)
      this.navItem('approvals', $r('app.media.ic_inbox'),
        computeSwarmStats(this.state).waitingApprovalCount)
      this.navItem('dispatch', $r('app.media.ic_dispatch'), 0)
      this.navItem('nodes', $r('app.media.ic_nodes'), 0)
    }
    .padding({ left: 8, right: 8, top: 6, bottom: 6 })
    .borderRadius(999)
    .backgroundBlurStyle(this.supportsImmersiveMaterial()
      ? BlurStyle.COMPONENT_THICK
      : BlurStyle.COMPONENT_ULTRA_THICK)
    .backgroundColor(this.isDark() ? '#CC1C1C1E' : '#CCFFFFFF')
    .border({ width: 0.5, color: this.cHairline() })
    .shadow({ radius: 18, color: this.isDark() ? '#66000000' : '#1A000000', offsetY: 6 })
    .margin({ bottom: this.bottomSafeVp() + 10 })
  }

  @Builder
  private navItem(tab: SwarmTab, icon: Resource, badge: number) {
    Column({ space: 2 }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        Image(icon)
          .width(20)
          .height(20)
          .fillColor(this.activeTab === tab ? this.cAccent() : this.cTextSecondary())
        if (badge > 0) {
          Text('' + badge)
            .fontSize(9)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFFFF')
            .padding({ left: 4, right: 4, top: 1, bottom: 1 })
            .borderRadius(999)
            .backgroundColor(this.cWaiting())
            .offset({ x: 8, y: -4 })
        }
      }
      Text(this.tabLabel(tab))
        .fontSize(10)
        .fontWeight(this.activeTab === tab ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(this.activeTab === tab ? this.cAccent() : this.cTextSecondary())
    }
    .width(72)
    .padding({ top: 6, bottom: 6 })
    .borderRadius(999)
    .backgroundColor(this.activeTab === tab ? this.cAccentSoft() : '#00000000')
    .id('tab_' + tab)
    .onClick(() => {
      this.activeTab = tab;
    })
  }

  @Builder
  private buildSheetContent() {
    Column({ space: 12 }) {
      if (this.sheetKind === 'run_detail' && this.findRun(this.selectedRunId) !== null) {
        this.runDetailSheet(this.findRun(this.selectedRunId) as SwarmRun)
      } else if (this.sheetKind === 'approval_detail' && this.findApproval(this.selectedApprovalId) !== null) {
        this.approvalDetailSheet(this.findApproval(this.selectedApprovalId) as ApprovalItem)
      } else if (this.sheetKind === 'artifact_preview' && this.findArtifact(this.selectedArtifactId) !== null) {
        this.artifactPreviewSheet(this.findArtifact(this.selectedArtifactId) as ArtifactItem)
      } else if (this.sheetKind === 'add_endpoint') {
        this.addEndpointSheet()
      } else if (this.sheetKind === 'about') {
        this.aboutSheet()
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 20, bottom: this.bottomSafeVp() + 20 })
  }

  @Builder
  private runDetailSheet(run: SwarmRun) {
    Column({ space: 12 }) {
      Text(run.title)
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.cTextPrimary())
        .width('100%')

      Scroll() {
        Column({ space: 10 }) {
          Text(run.sessionId + ' · ' + run.mode.toUpperCase() + ' · ' + this.runStatusLabel(run.status))
            .fontSize(12)
            .fontColor(this.cTextSecondary())
            .width('100%')
          Text(run.summary)
            .fontSize(14)
            .fontColor(this.cTextPrimary())
            .width('100%')
          Row({ space: 12 }) {
            Text(this.s().statTokens + ': ' + formatTokensCompact(run.tokenCount))
              .fontSize(12)
              .fontColor(this.cTextSecondary())
              .fontFeature('"tnum" 1')
            Text(this.s().statCost + ': $' + run.estimatedCostUsd.toFixed(2))
              .fontSize(12)
              .fontColor(this.cTextSecondary())
              .fontFeature('"tnum" 1')
          }
          .width('100%')
        }
        .width('100%')
      }
      .constraintSize({ maxHeight: this.sheetScrollMaxHeight() })

      if (run.status === 'running' || run.status === 'paused') {
        Row({ space: 10 }) {
          Button(run.status === 'running' ? this.s().pauseBtn : this.s().resumeBtn)
            .id('sheet_run_toggle')
            .layoutWeight(1)
            .height(42)
            .fontColor(this.cTextPrimary())
            .backgroundColor(this.cBgElevated())
            .borderRadius(12)
            .onClick(() => {
              this.handleRunControl(run, run.status === 'running' ? 'pause' : 'resume');
            })
          Button(this.s().stopBtn)
            .id('sheet_run_stop')
            .layoutWeight(1)
            .height(42)
            .fontColor('#FFFFFFFF')
            .backgroundColor(this.cDanger())
            .borderRadius(12)
            .onClick(() => {
              this.handleRunControl(run, 'stop');
            })
        }
        .width('100%')
      } else {
        Button(this.s().closeBtn)
          .id('sheet_run_close_btn')
          .width('100%')
          .height(42)
          .fontColor(this.cTextPrimary())
          .backgroundColor(this.cBgElevated())
          .borderRadius(12)
          .onClick(() => {
            this.closeSheet();
          })
      }
    }
    .width('100%')
  }

  @Builder
  private approvalDetailSheet(item: ApprovalItem) {
    Column({ space: 12 }) {
      Text(this.confirmHighRiskId === item.id ? this.s().confirmHighRiskTitle : item.title)
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.cTextPrimary())
        .width('100%')

      Scroll() {
        Column({ space: 10 }) {
          if (this.confirmHighRiskId === item.id) {
            Text(this.s().confirmHighRiskBody)
              .fontSize(13)
              .fontColor(this.cDanger())
              .width('100%')
          }
          Text(item.commandOrTarget)
            .fontSize(12)
            .fontFamily('monospace')
            .fontColor(this.cTextPrimary())
            .padding(10)
            .width('100%')
            .borderRadius(10)
            .backgroundColor(this.cBgElevated())
          if (item.reason.length > 0) {
            Text(this.s().reasonLabel + ': ' + item.reason)
              .fontSize(13)
              .fontColor(this.cTextSecondary())
              .width('100%')
          }
          if (item.diffPreview.length > 0) {
            Text(this.s().diffTitle)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.cTextPrimary())
              .width('100%')
            Text(item.diffPreview)
              .fontSize(11)
              .fontFamily('monospace')
              .fontColor(this.cTextPrimary())
              .padding(10)
              .width('100%')
              .borderRadius(10)
              .backgroundColor(this.cBgElevated())
          }
        }
        .width('100%')
      }
      .constraintSize({ maxHeight: this.sheetScrollMaxHeight() })

      if (item.status === 'pending') {
        Row({ space: 10 }) {
          Button(this.s().rejectBtn)
            .id('sheet_approval_reject')
            .layoutWeight(1)
            .height(42)
            .fontColor(this.cTextPrimary())
            .backgroundColor(this.cBgElevated())
            .borderRadius(12)
            .onClick(() => {
              this.handleApprovalAction(item, false, true);
            })
          Button(this.confirmHighRiskId === item.id ? this.s().confirmApproveBtn : this.s().approveBtn)
            .id('sheet_approval_confirm')
            .layoutWeight(1)
            .height(42)
            .fontColor('#FFFFFFFF')
            .backgroundColor(item.risk === 'high' ? this.cDanger() : this.cAccent())
            .borderRadius(12)
            .onClick(() => {
              this.handleApprovalAction(item, true, true);
            })
        }
        .width('100%')
      } else {
        Button(this.s().closeBtn)
          .id('sheet_approval_close_btn')
          .width('100%')
          .height(42)
          .fontColor(this.cTextPrimary())
          .backgroundColor(this.cBgElevated())
          .borderRadius(12)
          .onClick(() => {
            this.closeSheet();
          })
      }
    }
    .width('100%')
  }

  @Builder
  private artifactPreviewSheet(art: ArtifactItem) {
    Column({ space: 12 }) {
      Text(art.title)
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.cTextPrimary())
        .width('100%')

      Scroll() {
        Text(art.content)
          .fontSize(12)
          .fontFamily(art.kind === 'diff' ? 'monospace' : 'sans-serif')
          .fontColor(this.cTextPrimary())
          .padding(12)
          .width('100%')
          .borderRadius(12)
          .backgroundColor(this.cBgElevated())
      }
      .constraintSize({ maxHeight: this.sheetScrollMaxHeight() })

      Button(this.s().closeBtn)
        .width('100%')
        .height(42)
        .fontColor(this.cTextPrimary())
        .backgroundColor(this.cBgElevated())
        .borderRadius(12)
        .onClick(() => {
          this.closeSheet();
        })
    }
    .width('100%')
  }

  @Builder
  private addEndpointSheet() {
    Column({ space: 12 }) {
      Text(this.s().sheetNodeTitle)
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.cTextPrimary())
        .width('100%')

      Scroll() {
        Column({ space: 10 }) {
          Button(this.s().scanQrBtn)
            .id('btn_scan_qr')
            .width('100%')
            .height(38)
            .fontSize(13)
            .fontColor(this.cAccent())
            .backgroundColor(this.cAccentSoft())
            .borderRadius(12)
            .onClick(() => { this.handleScanQr(); })

          TextInput({ placeholder: this.s().nodeLabelPlaceholder, text: this.draftNodeLabel })
            .height(42)
            .fontColor(this.cTextPrimary())
            .backgroundColor(this.cBgElevated())
            .borderRadius(12)
            .onChange((v: string) => { this.draftNodeLabel = v; })

          TextInput({ placeholder: this.s().nodeUrlPlaceholder, text: this.draftNodeUrl })
            .height(42)
            .fontColor(this.cTextPrimary())
            .backgroundColor(this.cBgElevated())
            .borderRadius(12)
            .onChange((v: string) => { this.draftNodeUrl = v; })

          TextInput({ placeholder: this.s().nodeTokenPlaceholder, text: this.draftNodeToken })
            .type(InputType.Password)
            .height(42)
            .fontColor(this.cTextPrimary())
            .backgroundColor(this.cBgElevated())
            .borderRadius(12)
            .onChange((v: string) => { this.draftNodeToken = v; })

          Row() {
            Text(this.s().allowLanLabel)
              .fontSize(13)
              .fontColor(this.cTextPrimary())
              .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.draftNodeAllowLan })
              .selectedColor(this.cAccent())
              .onChange((on: boolean) => { this.draftNodeAllowLan = on; })
          }
          .width('100%')

          Text(this.s().tokenMemoryNote)
            .fontSize(11)
            .fontColor(this.cTextSecondary())
            .width('100%')

          if (this.draftNodeError.length > 0) {
            Text(this.draftNodeError)
              .fontSize(12)
              .fontColor(this.cDanger())
              .width('100%')
          }
        }
        .width('100%')
      }
      .constraintSize({ maxHeight: this.sheetScrollMaxHeight() })

      Row({ space: 10 }) {
        Button(this.s().cancelBtn)
          .id('sheet_node_cancel')
          .layoutWeight(1)
          .height(42)
          .fontColor(this.cTextPrimary())
          .backgroundColor(this.cBgElevated())
          .borderRadius(12)
          .onClick(() => { this.closeSheet(); })
        Button(this.s().saveBtn)
          .layoutWeight(1)
          .height(42)
          .fontColor('#FFFFFFFF')
          .backgroundColor(this.cAccent())
          .borderRadius(12)
          .onClick(() => { this.handleSaveNode(); })
      }
      .width('100%')
    }
    .width('100%')
  }

  @Builder
  private aboutSheet() {
    Column({ space: 12 }) {
      Text(this.s().aboutTitle)
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.cTextPrimary())
        .width('100%')
      Scroll() {
        Text(this.s().aboutBody)
          .fontSize(14)
          .lineHeight(22)
          .fontColor(this.cTextSecondary())
          .width('100%')
      }
      .constraintSize({ maxHeight: this.sheetScrollMaxHeight() })
      Button(this.s().closeBtn)
        .id('sheet_about_close')
        .width('100%')
        .height(42)
        .fontColor(this.cTextPrimary())
        .backgroundColor(this.cBgElevated())
        .borderRadius(12)
        .onClick(() => { this.closeSheet(); })
    }
    .width('100%')
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Scroll() {
        if (this.activeTab === 'swarm') {
          this.buildSwarmTab()
        } else if (this.activeTab === 'approvals') {
          this.buildApprovalsTab()
        } else if (this.activeTab === 'dispatch') {
          this.buildDispatchTab()
        } else {
          this.buildNodesTab()
        }
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)

      this.buildFloatingNav()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.cBgCanvas())
    .bindSheet($$this.showSheet, this.buildSheetContent(), {
      detents: [SheetSize.FIT_CONTENT],
      dragBar: true,
      showClose: false,
      backgroundColor: this.cBgSurface(),
      onDisappear: () => {
        this.sheetKind = 'none';
        this.confirmHighRiskId = '';
      }
    })
  }
}

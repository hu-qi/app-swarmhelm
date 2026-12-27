import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { GatewayEndpoint, LocaleCode, AppearanceMode, SwarmPreferences } from '../model/SwarmTypes';

const PREF_NAME: string = 'swarmhelm_prefs_v1';
const KEY_PREFS: string = 'prefs_json';
const KEY_ENDPOINTS: string = 'endpoints_json';

export const DEFAULT_PREFS: SwarmPreferences = {
  locale: 'zh-CN',
  appearance: 'system',
  demoMode: true,
  activeEndpointId: 'ep_demo_local',
  requireConfirmHighRisk: true
};

/**
 * Local storage for non-secret metadata only.
 * Bearer tokens are kept strictly in session memory in v0.1;
 * v1.0 migrates tokens to Asset Store Kit / HUKS hardware-backed storage.
 */
export class VaultStore {
  private pref: preferences.Preferences | null = null;
  private sessionTokens: Map<string, string> = new Map<string, string>();

  async init(context: common.Context): Promise<void> {
    if (this.pref !== null) {
      return;
    }
    try {
      this.pref = await preferences.getPreferences(context, PREF_NAME);
    } catch (_err) {
      this.pref = null;
    }
  }

  setSessionToken(endpointId: string, token: string): void {
    const clean: string = token.trim();
    if (clean.length === 0) {
      this.sessionTokens.delete(endpointId);
      return;
    }
    this.sessionTokens.set(endpointId, clean);
  }

  getSessionToken(endpointId: string): string {
    return this.sessionTokens.get(endpointId) ?? '';
  }

  async loadPreferences(): Promise<SwarmPreferences> {
    if (this.pref === null) {
      return DEFAULT_PREFS;
    }
    try {
      const raw: string = (await this.pref.get(KEY_PREFS, '')) as string;
      if (raw.length === 0) {
        return DEFAULT_PREFS;
      }
      const parsed: Object = JSON.parse(raw) as Object;
      if (typeof parsed !== 'object' || parsed === null) {
        return DEFAULT_PREFS;
      }
      const rec: Record<string, Object> = parsed as Record<string, Object>;
      const locale: LocaleCode = rec['locale'] === 'en-US' ? 'en-US' : 'zh-CN';
      const appearance: AppearanceMode =
        rec['appearance'] === 'light' || rec['appearance'] === 'dark' ? (rec['appearance'] as AppearanceMode) : 'system';
      return {
        locale: locale,
        appearance: appearance,
        demoMode: typeof rec['demoMode'] === 'boolean' ? (rec['demoMode'] as boolean) : true,
        activeEndpointId: typeof rec['activeEndpointId'] === 'string'
          ? (rec['activeEndpointId'] as string)
          : DEFAULT_PREFS.activeEndpointId,
        requireConfirmHighRisk: typeof rec['requireConfirmHighRisk'] === 'boolean'
          ? (rec['requireConfirmHighRisk'] as boolean)
          : true
      };
    } catch (_err) {
      return DEFAULT_PREFS;
    }
  }

  async savePreferences(value: SwarmPreferences): Promise<void> {
    if (this.pref === null) {
      return;
    }
    try {
      await this.pref.put(KEY_PREFS, JSON.stringify(value));
      await this.pref.flush();
    } catch (_err) {
      // Best-effort persistence for v0.1 prototype.
    }
  }

  async loadEndpoints(): Promise<Array<GatewayEndpoint>> {
    if (this.pref === null) {
      return [];
    }
    try {
      const raw: string = (await this.pref.get(KEY_ENDPOINTS, '')) as string;
      if (raw.length === 0) {
        return [];
      }
      const parsed: Object = JSON.parse(raw) as Object;
      if (!Array.isArray(parsed)) {
        return [];
      }
      return parsed as Array<GatewayEndpoint>;
    } catch (_err) {
      return [];
    }
  }

  async saveEndpoints(endpoints: Array<GatewayEndpoint>): Promise<void> {
    if (this.pref === null) {
      return;
    }
    try {
      await this.pref.put(KEY_ENDPOINTS, JSON.stringify(endpoints));
      await this.pref.flush();
    } catch (_err) {
      // Ignore write failures on restricted previews.
    }
  }
}

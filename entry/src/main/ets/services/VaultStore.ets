import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';
import { AppearanceMode, GatewayEndpoint, LocaleCode, SwarmPreferences } from '../model/SwarmTypes';

const PREF_NAME: string = 'swarmhelm_prefs_v1';
const KEY_PREFS: string = 'prefs_json';
const KEY_ENDPOINTS: string = 'endpoints_json';
const ALIAS_PREFIX: string = 'swarmhelm_tok_';

export const DEFAULT_PREFS: SwarmPreferences = {
  locale: 'zh-CN',
  appearance: 'system',
  demoMode: true,
  activeEndpointId: 'ep_demo_local',
  requireConfirmHighRisk: true
};

function encodeUtf8(value: string): Uint8Array {
  const encoder: util.TextEncoder = new util.TextEncoder();
  return encoder.encodeInto(value);
}

function decodeUtf8(bytes: Uint8Array): string {
  const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
  return decoder.decodeToString(bytes);
}

/**
 * Persists non-secret metadata in Preferences and bearer tokens in HarmonyOS Asset Store Kit
 * (hardware-backed, scoped to this app, without IS_PERSISTENT so no extra permission is needed).
 * Falls back cleanly to in-memory map if Asset Store is unavailable on restricted previews.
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

  private aliasBytes(endpointId: string): Uint8Array {
    return encodeUtf8(ALIAS_PREFIX + endpointId);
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

  async saveTokenSecure(endpointId: string, token: string): Promise<boolean> {
    const clean: string = token.trim();
    this.setSessionToken(endpointId, clean);
    const alias: Uint8Array = this.aliasBytes(endpointId);
    if (clean.length === 0) {
      try {
        const query: asset.AssetMap = new Map();
        query.set(asset.Tag.ALIAS, alias);
        await asset.remove(query);
      } catch (_err) {
        // Ignore if entry did not exist.
      }
      return true;
    }
    try {
      const attrs: asset.AssetMap = new Map();
      attrs.set(asset.Tag.ALIAS, alias);
      attrs.set(asset.Tag.SECRET, encodeUtf8(clean));
      attrs.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_UNLOCKED);
      attrs.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
      await asset.add(attrs);
      return true;
    } catch (_err) {
      return false;
    }
  }

  async loadTokenSecure(endpointId: string): Promise<string> {
    const cached: string = this.getSessionToken(endpointId);
    if (cached.length > 0) {
      return cached;
    }
    try {
      const query: asset.AssetMap = new Map();
      query.set(asset.Tag.ALIAS, this.aliasBytes(endpointId));
      query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
      const list: Array<asset.AssetMap> = await asset.query(query);
      if (list.length > 0) {
        const secret = list[0].get(asset.Tag.SECRET) as Uint8Array | undefined;
        if (secret !== undefined && secret.length > 0) {
          const decoded: string = decodeUtf8(secret);
          this.sessionTokens.set(endpointId, decoded);
          return decoded;
        }
      }
    } catch (_err) {
      // Asset Store unavailable or key missing.
    }
    return '';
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
      const locRaw: Object | undefined = rec['locale'];
      const locale: LocaleCode = (
        locRaw === 'en-US' || locRaw === 'ja-JP' || locRaw === 'de-DE' ||
        locRaw === 'es-ES' || locRaw === 'fr-FR' || locRaw === 'ko-KR' || locRaw === 'zh-CN'
      ) ? (locRaw as LocaleCode) : 'zh-CN';
      const appearance: AppearanceMode =
        rec['appearance'] === 'light' || rec['appearance'] === 'dark'
          ? (rec['appearance'] as AppearanceMode)
          : 'system';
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
      // Best-effort persistence.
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
      // Ignore write failures.
    }
  }
}

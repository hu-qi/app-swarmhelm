import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { formBindingData, formProvider } from '@kit.FormKit';

const WIDGET_PREF_NAME: string = 'swarmhelm_widget_v1';
const KEY_FORM_IDS: string = 'form_ids';
const KEY_WIDGET_SNAPSHOT: string = 'widget_snapshot';

export interface SwarmWidgetSnapshot {
  runningCount: number;
  pendingCount: number;
  highRiskCount: number;
  endpointLabel: string;
}

export const DEFAULT_WIDGET_SNAPSHOT: SwarmWidgetSnapshot = {
  runningCount: 0,
  pendingCount: 0,
  highRiskCount: 0,
  endpointLabel: 'Demo · v0.2.11'
};

async function getPrefs(context: common.Context): Promise<preferences.Preferences | null> {
  try {
    return await preferences.getPreferences(context, WIDGET_PREF_NAME);
  } catch (_err) {
    return null;
  }
}

export async function loadWidgetSnapshot(context: common.Context): Promise<SwarmWidgetSnapshot> {
  const pref = await getPrefs(context);
  if (pref === null) {
    return DEFAULT_WIDGET_SNAPSHOT;
  }
  try {
    const raw: string = (await pref.get(KEY_WIDGET_SNAPSHOT, '')) as string;
    if (raw.length === 0) {
      return DEFAULT_WIDGET_SNAPSHOT;
    }
    const parsed: Object = JSON.parse(raw) as Object;
    if (typeof parsed !== 'object' || parsed === null) {
      return DEFAULT_WIDGET_SNAPSHOT;
    }
    const rec: Record<string, Object> = parsed as Record<string, Object>;
    return {
      runningCount: typeof rec['runningCount'] === 'number' ? (rec['runningCount'] as number) : 0,
      pendingCount: typeof rec['pendingCount'] === 'number' ? (rec['pendingCount'] as number) : 0,
      highRiskCount: typeof rec['highRiskCount'] === 'number' ? (rec['highRiskCount'] as number) : 0,
      endpointLabel: typeof rec['endpointLabel'] === 'string'
        ? (rec['endpointLabel'] as string)
        : DEFAULT_WIDGET_SNAPSHOT.endpointLabel
    };
  } catch (_err) {
    return DEFAULT_WIDGET_SNAPSHOT;
  }
}

export async function saveFormId(context: common.Context, formId: string): Promise<void> {
  const pref = await getPrefs(context);
  if (pref === null) {
    return;
  }
  try {
    const raw: string = (await pref.get(KEY_FORM_IDS, '')) as string;
    let ids: Array<string> = [];
    if (raw.length > 0) {
      const parsed: Object = JSON.parse(raw) as Object;
      if (Array.isArray(parsed)) {
        ids = parsed as Array<string>;
      }
    }
    if (ids.indexOf(formId) < 0) {
      ids.push(formId);
      await pref.put(KEY_FORM_IDS, JSON.stringify(ids));
      await pref.flush();
    }
  } catch (_err) {
    // Ignore storage failures.
  }
}

export async function removeFormId(context: common.Context, formId: string): Promise<void> {
  const pref = await getPrefs(context);
  if (pref === null) {
    return;
  }
  try {
    const raw: string = (await pref.get(KEY_FORM_IDS, '')) as string;
    if (raw.length === 0) {
      return;
    }
    const parsed: Object = JSON.parse(raw) as Object;
    if (!Array.isArray(parsed)) {
      return;
    }
    const next: Array<string> = [];
    for (let i: number = 0; i < parsed.length; i++) {
      if (parsed[i] !== formId) {
        next.push(parsed[i] as string);
      }
    }
    await pref.put(KEY_FORM_IDS, JSON.stringify(next));
    await pref.flush();
  } catch (_err) {
    // Ignore cleanup failures.
  }
}

export async function syncSwarmWidgets(
  context: common.Context,
  runningCount: number,
  pendingCount: number,
  highRiskCount: number,
  endpointLabel: string
): Promise<void> {
  const snapshot: SwarmWidgetSnapshot = {
    runningCount: runningCount,
    pendingCount: pendingCount,
    highRiskCount: highRiskCount,
    endpointLabel: endpointLabel
  };
  const pref = await getPrefs(context);
  if (pref === null) {
    return;
  }
  try {
    await pref.put(KEY_WIDGET_SNAPSHOT, JSON.stringify(snapshot));
    await pref.flush();
    const raw: string = (await pref.get(KEY_FORM_IDS, '')) as string;
    if (raw.length === 0) {
      return;
    }
    const parsed: Object = JSON.parse(raw) as Object;
    if (!Array.isArray(parsed)) {
      return;
    }
    const data: formBindingData.FormBindingData = formBindingData.createFormBindingData(snapshot);
    for (let i: number = 0; i < parsed.length; i++) {
      formProvider.updateForm(parsed[i] as string, data).catch(() => {
        // Ignore stale card IDs.
      });
    }
  } catch (_err) {
    // Best-effort card refresh.
  }
}

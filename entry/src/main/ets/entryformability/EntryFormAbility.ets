import { Want } from '@kit.AbilityKit';
import { formBindingData, FormExtensionAbility, formInfo, formProvider } from '@kit.FormKit';
import {
  DEFAULT_WIDGET_SNAPSHOT,
  loadWidgetSnapshot,
  removeFormId,
  saveFormId
} from '../services/FormSyncService';

export default class EntryFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const formId: string = (want.parameters?.[formInfo.FormParam.IDENTITY_KEY] ?? '') as string;
    if (formId.length > 0) {
      saveFormId(this.context, formId).then(async () => {
        const snapshot = await loadWidgetSnapshot(this.context);
        formProvider.updateForm(formId, formBindingData.createFormBindingData(snapshot)).catch(() => {
          // Ignore stale cards.
        });
      }).catch(() => {
        // Keep initial snapshot.
      });
    }
    return formBindingData.createFormBindingData(DEFAULT_WIDGET_SNAPSHOT);
  }

  onUpdateForm(formId: string): void {
    loadWidgetSnapshot(this.context).then((snapshot) => {
      formProvider.updateForm(formId, formBindingData.createFormBindingData(snapshot)).catch(() => {
        // Ignore stale cards.
      });
    }).catch(() => {
      // Ignore storage errors.
    });
  }

  onRemoveForm(formId: string): void {
    removeFormId(this.context, formId).catch(() => {
      // Ignore cleanup errors.
    });
  }

  onAcquireFormState(_want: Want): formInfo.FormState {
    return formInfo.FormState.READY;
  }
}

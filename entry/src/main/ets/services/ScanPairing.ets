import { common } from '@kit.AbilityKit';
import { scanBarcode, scanCore } from '@kit.ScanKit';

export interface ScanResultPayload {
  ok: boolean;
  rawValue: string;
  errorMessage: string;
}

/**
 * Opens HarmonyOS system ScanKit default UI (no CAMERA permission required).
 */
export async function scanGatewayQr(context: common.Context): Promise<ScanResultPayload> {
  try {
    const options: scanBarcode.ScanOptions = {
      scanTypes: [scanCore.ScanType.QR_CODE],
      enableMultiMode: false,
      enableAlbum: true
    };
    const result: scanBarcode.ScanResult = await scanBarcode.startScanForResult(context, options);
    const value: string = (result.originalValue ?? '').trim();
    if (value.length === 0) {
      return { ok: false, rawValue: '', errorMessage: 'EMPTY_QR' };
    }
    return { ok: true, rawValue: value, errorMessage: '' };
  } catch (err) {
    return {
      ok: false,
      rawValue: '',
      errorMessage: err instanceof Error ? err.message : 'SCAN_CANCELLED'
    };
  }
}

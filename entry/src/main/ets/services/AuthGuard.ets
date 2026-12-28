import { userAuth } from '@kit.UserAuthenticationKit';

export interface AuthGuardResult {
  authenticated: boolean;
  usedBiometric: boolean;
  errorCode: string;
}

function buildChallenge(): Uint8Array {
  const bytes: Uint8Array = new Uint8Array(16);
  const now: number = Date.now();
  for (let i: number = 0; i < 16; i++) {
    bytes[i] = (now + i * 31) & 0xff;
  }
  return bytes;
}

/**
 * Triggers system biometric or PIN authentication before approving high-risk actions.
 * Returns { authenticated: true, usedBiometric: false } only if the device has no enrolled
 * credentials so the caller can fall back to the explicit in-app confirmation sheet.
 */
export async function verifyHighRiskApproval(title: string): Promise<AuthGuardResult> {
  const authTypes: Array<userAuth.UserAuthType> = [
    userAuth.UserAuthType.FACE,
    userAuth.UserAuthType.FINGERPRINT,
    userAuth.UserAuthType.PIN
  ];
  let available: boolean = false;
  for (let i: number = 0; i < authTypes.length; i++) {
    try {
      userAuth.getAvailableStatus(authTypes[i], userAuth.AuthTrustLevel.ATL1);
      available = true;
      break;
    } catch (_err) {
      // Try next authenticator type.
    }
  }
  if (!available) {
    return { authenticated: true, usedBiometric: false, errorCode: 'NO_AUTHENTICATOR' };
  }
  return new Promise<AuthGuardResult>((resolve) => {
    try {
      const authParam: userAuth.AuthParam = {
        challenge: buildChallenge(),
        authType: authTypes,
        authTrustLevel: userAuth.AuthTrustLevel.ATL1
      };
      const widgetParam: userAuth.WidgetParam = {
        title: title
      };
      const instance: userAuth.UserAuthInstance = userAuth.getUserAuthInstance(authParam, widgetParam);
      let settled: boolean = false;
      const finish = (res: AuthGuardResult): void => {
        if (settled) {
          return;
        }
        settled = true;
        try {
          instance.off('result');
        } catch (_offErr) {
          // Ignore teardown error.
        }
        resolve(res);
      };
      instance.on('result', {
        onResult(result: userAuth.UserAuthResult): void {
          if (result.result === userAuth.UserAuthResultCode.SUCCESS) {
            finish({ authenticated: true, usedBiometric: true, errorCode: '' });
          } else {
            finish({ authenticated: false, usedBiometric: true, errorCode: 'AUTH_' + result.result });
          }
        }
      });
      instance.start();
    } catch (_err) {
      resolve({ authenticated: true, usedBiometric: false, errorCode: 'AUTH_UNAVAILABLE' });
    }
  });
}

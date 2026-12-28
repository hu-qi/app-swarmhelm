import { http } from '@kit.NetworkKit';
import { ApiRoutePlan, SwarmMode } from '../model/SwarmTypes';
import {
  buildAnswerRoute,
  buildDispatchRoute,
  buildHealthRoute,
  buildSwarmflowControlRoute,
  parseClientEnvelope,
  validateGatewayUrl
} from '../engine/protocol_adapter';

export interface GatewayCallResult {
  ok: boolean;
  statusCode: number;
  latencyMs: number;
  bodyText: string;
  errorMessage: string;
}

export class GatewayClient {
  private async execute(plan: ApiRoutePlan): Promise<GatewayCallResult> {
    const startMs: number = Date.now();
    const client: http.HttpRequest = http.createHttp();
    try {
      const method: http.RequestMethod = plan.method === 'POST' ? http.RequestMethod.POST : http.RequestMethod.GET;
      const options: http.HttpRequestOptions = {
        method: method,
        header: plan.headers,
        connectTimeout: 8000,
        readTimeout: 12000,
        expectDataType: http.HttpDataType.STRING
      };
      if (plan.method === 'POST' && plan.bodyJson.length > 0) {
        options.extraData = plan.bodyJson;
      }
      const resp: http.HttpResponse = await client.request(plan.url, options);
      const latencyMs: number = Date.now() - startMs;
      const code: number = resp.responseCode;
      const bodyText: string = typeof resp.result === 'string' ? resp.result : JSON.stringify(resp.result);
      const httpOk: boolean = code >= 200 && code < 300;
      const envelope = parseClientEnvelope(bodyText);
      const isOk: boolean = httpOk && envelope.ok;
      let errMsg: string = '';
      if (!httpOk) {
        errMsg = envelope.errorMessage.length > 0 && envelope.errorCode !== 'INVALID_JSON'
          ? envelope.errorCode + ': ' + envelope.errorMessage
          : 'HTTP ' + code;
      } else if (!envelope.ok) {
        errMsg = envelope.errorCode + ': ' + envelope.errorMessage;
      }
      return {
        ok: isOk,
        statusCode: code,
        latencyMs: latencyMs,
        bodyText: isOk ? envelope.dataJson : bodyText,
        errorMessage: errMsg
      };
    } catch (err) {
      return {
        ok: false,
        statusCode: 0,
        latencyMs: Date.now() - startMs,
        bodyText: '',
        errorMessage: err instanceof Error ? err.message : 'network error'
      };
    } finally {
      try {
        client.destroy();
      } catch (_destroyErr) {
        // Ignore teardown failures.
      }
    }
  }

  async checkHealth(baseUrl: string, token: string, allowInsecureLan: boolean): Promise<GatewayCallResult> {
    const check = validateGatewayUrl(baseUrl, allowInsecureLan);
    if (!check.valid) {
      return { ok: false, statusCode: 0, latencyMs: 0, bodyText: '', errorMessage: check.errorCode };
    }
    return await this.execute(buildHealthRoute(check.normalizedUrl, token));
  }

  async dispatchTask(
    baseUrl: string,
    token: string,
    allowInsecureLan: boolean,
    requestId: string,
    sessionId: string,
    prompt: string,
    mode: SwarmMode
  ): Promise<GatewayCallResult> {
    const check = validateGatewayUrl(baseUrl, allowInsecureLan);
    if (!check.valid) {
      return { ok: false, statusCode: 0, latencyMs: 0, bodyText: '', errorMessage: check.errorCode };
    }
    return await this.execute(buildDispatchRoute(check.normalizedUrl, token, requestId, sessionId, prompt, mode));
  }

  async sendApprovalAnswer(
    baseUrl: string,
    token: string,
    allowInsecureLan: boolean,
    requestId: string,
    sessionId: string,
    interactionId: string,
    decisionAction: string,
    note: string
  ): Promise<GatewayCallResult> {
    const check = validateGatewayUrl(baseUrl, allowInsecureLan);
    if (!check.valid) {
      return { ok: false, statusCode: 0, latencyMs: 0, bodyText: '', errorMessage: check.errorCode };
    }
    return await this.execute(
      buildAnswerRoute(check.normalizedUrl, token, requestId, sessionId, interactionId, decisionAction, note)
    );
  }

  async controlSwarmflow(
    baseUrl: string,
    token: string,
    allowInsecureLan: boolean,
    sessionId: string,
    runId: string,
    action: 'pause' | 'resume' | 'stop'
  ): Promise<GatewayCallResult> {
    const check = validateGatewayUrl(baseUrl, allowInsecureLan);
    if (!check.valid) {
      return { ok: false, statusCode: 0, latencyMs: 0, bodyText: '', errorMessage: check.errorCode };
    }
    return await this.execute(buildSwarmflowControlRoute(check.normalizedUrl, token, sessionId, runId, action));
  }
}

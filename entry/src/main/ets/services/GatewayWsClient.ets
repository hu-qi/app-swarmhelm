import { webSocket } from '@kit.NetworkKit';
import { NormalizedInteractionEvent } from '../model/SwarmTypes';
import {
  buildAuthHeaders,
  buildWsUrl,
  computeReconnectDelayMs,
  normalizeInteractionEvent,
  validateGatewayUrl
} from '../engine/protocol_adapter';

export interface WsCallbacks {
  onOpen: () => void;
  onInteraction: (event: NormalizedInteractionEvent) => void;
  onClose: (reason: string) => void;
  onError: (message: string) => void;
}

/**
 * Direct WebSocket (E2A) client for jiuwenswarm v0.2.11 gateways.
 * Supports WSS by default (LAN WS requires explicit opt-in), X-Jiuwen-Connection-Role: rpc,
 * and exponential backoff reconnection.
 */
export class GatewayWsClient {
  private ws: webSocket.WebSocket | null = null;
  private closedByUser: boolean = false;
  private attempt: number = 0;
  private reconnectTimer: number = -1;

  private clearTimer(): void {
    if (this.reconnectTimer >= 0) {
      clearTimeout(this.reconnectTimer);
      this.reconnectTimer = -1;
    }
  }

  connect(
    baseUrl: string,
    token: string,
    allowInsecureLan: boolean,
    callbacks: WsCallbacks
  ): boolean {
    this.disconnect();
    const check = validateGatewayUrl(baseUrl, allowInsecureLan);
    if (!check.valid) {
      callbacks.onError(check.errorCode);
      return false;
    }
    this.closedByUser = false;
    this.attempt = 0;
    this.openSocket(buildWsUrl(check.normalizedUrl), token, callbacks);
    return true;
  }

  private openSocket(wsUrl: string, token: string, callbacks: WsCallbacks): void {
    if (this.closedByUser) {
      return;
    }
    try {
      const socket: webSocket.WebSocket = webSocket.createWebSocket();
      this.ws = socket;

      socket.on('open', (_err, _val) => {
        this.attempt = 0;
        callbacks.onOpen();
      });

      socket.on('message', (err, value) => {
        if (err) {
          callbacks.onError('WS_MSG_ERROR');
          return;
        }
        const raw: string = typeof value === 'string' ? value : '';
        if (raw.length === 0) {
          return;
        }
        const event: NormalizedInteractionEvent = normalizeInteractionEvent(raw);
        if (event.ok) {
          callbacks.onInteraction(event);
        }
      });

      socket.on('close', (_err, value) => {
        this.ws = null;
        const reason: string = value && value.reason ? value.reason : 'closed';
        callbacks.onClose(reason);
        this.scheduleReconnect(wsUrl, token, callbacks);
      });

      socket.on('error', (err) => {
        const msg: string = err ? (err.message ?? 'WS_ERROR') : 'WS_ERROR';
        callbacks.onError(msg);
      });

      const headers: Record<string, string> = buildAuthHeaders(token, true);
      socket.connect(wsUrl, { header: headers }).catch(() => {
        callbacks.onError('WS_CONNECT_FAILED');
        this.scheduleReconnect(wsUrl, token, callbacks);
      });
    } catch (_err) {
      callbacks.onError('WS_UNSUPPORTED');
    }
  }

  private scheduleReconnect(wsUrl: string, token: string, callbacks: WsCallbacks): void {
    if (this.closedByUser) {
      return;
    }
    this.clearTimer();
    const delayMs: number = computeReconnectDelayMs(this.attempt);
    this.attempt++;
    this.reconnectTimer = setTimeout(() => {
      this.reconnectTimer = -1;
      this.openSocket(wsUrl, token, callbacks);
    }, delayMs);
  }

  async sendText(payloadJson: string): Promise<boolean> {
    const socket: webSocket.WebSocket | null = this.ws;
    if (socket === null) {
      return false;
    }
    try {
      return await socket.send(payloadJson);
    } catch (_err) {
      return false;
    }
  }

  disconnect(): void {
    this.closedByUser = true;
    this.clearTimer();
    const socket: webSocket.WebSocket | null = this.ws;
    this.ws = null;
    if (socket !== null) {
      try {
        socket.close().catch(() => {
          // Ignore close errors.
        });
      } catch (_err) {
        // Ignore teardown failures.
      }
    }
  }
}

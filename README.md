# 群枢 / SwarmHelm

> **非官方第三方客户端**：面向自托管 `openJiuwen` / `JiuwenSwarm`（`WorkSwarm`）开发者的原生 HarmonyOS 7 移动控制台（BYO-Gateway）。  
> 不经第三方中转服务器、不内置云端大模型或 API Key，也不使用官方商标或 Logo。

## 协议基线

- 目标上游仓库：`openJiuwen-ai/jiuwenswarm`
- 锁定 Release tag：`v0.2.11`（`c9c4335e`）
- HTTP REST：`/api/v1/health`、`/api/v1/agents`、`/api/v1/sessions`、`/api/v1/chat/completions`、`/api/v1/chat/{session_id}/actions/answer`、`/api/v1/sessions/{session_id}/swarmflow/actions/pause|resume|stop`
- 响应信封：对齐上游 `_client_json`（`{"request_id", "ok", "data" | "error": {"code", "message", "details"}}`）
- WebSocket (E2A)：`X-Jiuwen-Connection-Role: rpc` 及标准信封结构

## 本地验证（v0.1）

```bash
# 核心协议适配与状态机单测
node --test tests/engine.test.mjs

# 针对本地 Mock Gateway（v0.2.11 契约）跑 6 项端到端 HTTP 契约校验
node tools/verify_protocol.mjs

# 手动启动本地 Mock Gateway（仅监听 127.0.0.1）
python3 tools/mock_gateway_server.py --port 19000
```

> 说明：由于 `jiuwenswarm v0.2.11` 要求 Python `<3.15` 并依赖 `playwright` / `chromadb` / `google-adk` 等重型包，本仓库提供零依赖的 `tools/mock_gateway_server.py` 用于离线协议联调；不代表已完成真实 `openJiuwen` Python 运行时全链路验收。

## 安全说明

- 默认强制 `HTTPS / WSS`；仅在局域网主机显式勾选后允许 `HTTP / WS` 自测。
- `v0.1` 原型阶段访问令牌仅保存在当前会话内存，不写入磁盘或日志；`v1.0` 计划接入 `Asset Store Kit` 与 `UserAuthKit`。
- 内置离线演示模式（Mock Gateway），无服务端时也能完整浏览与操作集群、审批、派发与节点流程。

## 许可

本项目采用 [Apache License 2.0](LICENSE)。

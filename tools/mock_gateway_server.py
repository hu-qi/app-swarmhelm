#!/usr/bin/env python3
"""Zero-dependency local Mock Gateway implementing jiuwenswarm v0.2.11 /api/v1 contracts.

Strictly for local offline protocol testing; binds 127.0.0.1 only.
"""
from __future__ import annotations

import argparse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import re
import time


class MockState:
    def __init__(self, required_token: str = "") -> None:
        self.required_token = required_token.strip()
        self.runs = [
            {
                "id": "run_api_migration",
                "session_id": "sess_api_048",
                "title": "API doc migration & link audit",
                "mode": "swarm",
                "status": "waiting",
            },
            {
                "id": "run_test_flakiness",
                "session_id": "sess_qa_051",
                "title": "Investigate flaky WS reconnect test",
                "mode": "code",
                "status": "running",
            },
        ]
        self.agents = [
            {"id": "ag_leader", "name": "leader-01", "role": "Planner", "status": "waiting"},
            {"id": "ag_coder_1", "name": "coder-01", "role": "Engineer", "status": "working"},
        ]
        self.answers = []
        self.controls = []


def client_ok(request_id: str, data: dict) -> dict:
    return {"request_id": request_id, "ok": True, "data": data}


def client_err(request_id: str, code: str, message: str) -> dict:
    return {
        "request_id": request_id,
        "ok": False,
        "error": {"code": code, "message": message, "details": {"code": code, "error": message}},
    }


def make_handler(state: MockState):
    class Handler(BaseHTTPRequestHandler):
        def log_message(self, format: str, *args) -> None:
            return

        def _send_json(self, status: int, body: dict) -> None:
            raw = json.dumps(body, ensure_ascii=False).encode("utf-8")
            self.send_response(status)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)

        def _authorized(self) -> bool:
            if not state.required_token:
                return True
            auth = self.headers.get("Authorization", "")
            return auth == f"Bearer {state.required_token}"

        def _read_json(self) -> dict:
            length = int(self.headers.get("Content-Length") or "0")
            if length <= 0:
                return {}
            raw = self.rfile.read(length)
            try:
                data = json.loads(raw.decode("utf-8"))
                return data if isinstance(data, dict) else {}
            except json.JSONDecodeError:
                return {}

        def do_GET(self) -> None:
            path = self.path.split("?", 1)[0]
            if path == "/api/v1/health":
                self._send_json(200, {"ok": True})
                return
            if not self._authorized():
                self._send_json(401, client_err("http", "UNAUTHORIZED", "invalid bearer token"))
                return
            if path == "/api/v1/agents":
                self._send_json(200, client_ok("agents", {"agents": state.agents}))
                return
            if path == "/api/v1/sessions":
                self._send_json(200, client_ok("sessions", {"sessions": state.runs}))
                return
            self._send_json(404, client_err("http", "NOT_FOUND", f"unknown path: {path}"))

        def do_POST(self) -> None:
            path = self.path.split("?", 1)[0]
            if not self._authorized():
                self._send_json(401, client_err("http", "UNAUTHORIZED", "invalid bearer token"))
                return
            body = self._read_json()
            req_id = str(body.get("request_id") or "http")

            if path == "/api/v1/chat/completions":
                params = body.get("params") if isinstance(body.get("params"), dict) else {}
                query = str(params.get("query") or "").strip()
                if not query:
                    self._send_json(400, client_err(req_id, "BAD_REQUEST", "query is required"))
                    return
                session_id = str(body.get("session_id") or f"sess_{int(time.time())}")
                mode = str(params.get("mode") or "swarm")
                run = {"id": f"run_{len(state.runs) + 1}", "session_id": session_id, "title": query[:44], "mode": mode, "status": "running"}
                state.runs.insert(0, run)
                self._send_json(200, client_ok(req_id, {"accepted": True, "session_id": session_id, "run": run}))
                return

            m_answer = re.fullmatch(r"/api/v1/chat/([^/]+)/actions/answer", path)
            if m_answer:
                params = body.get("params") if isinstance(body.get("params"), dict) else {}
                answers = params.get("answers")
                if not isinstance(answers, list) or not answers:
                    self._send_json(400, client_err(req_id, "INTERACTION_BAD_REQUEST", "answers must not be empty"))
                    return
                state.answers.append({"session_id": m_answer.group(1), "answers": answers})
                self._send_json(200, client_ok(req_id, {"accepted": True, "event_type": "team.input.accepted"}))
                return

            m_ctrl = re.fullmatch(r"/api/v1/sessions/([^/]+)/swarmflow/actions/(pause|resume|stop)", path)
            if m_ctrl:
                sid, action = m_ctrl.group(1), m_ctrl.group(2)
                run_id = str(body.get("run_id") or body.get("workflow_run_id") or "").strip()
                if not run_id:
                    self._send_json(200, client_err(req_id, "ERROR", "run_id is required"))
                    return
                state.controls.append({"session_id": sid, "run_id": run_id, "action": action})
                for run in state.runs:
                    if run["session_id"] == sid:
                        run["status"] = "paused" if action == "pause" else "running" if action == "resume" else "failed"
                self._send_json(200, client_ok(req_id, {"accepted": True, "session_id": sid, "run_id": run_id, "action": action}))
                return

            self._send_json(404, client_err(req_id, "NOT_FOUND", f"unknown path: {path}"))

    return Handler


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=19000)
    parser.add_argument("--token", default="")
    args = parser.parse_args()
    state = MockState(required_token=args.token)
    server = ThreadingHTTPServer(("127.0.0.1", args.port), make_handler(state))
    print(f"SwarmHelm Mock Gateway (v0.2.11 contract) listening on http://127.0.0.1:{args.port}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()

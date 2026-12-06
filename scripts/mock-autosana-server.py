#!/usr/bin/env python3
"""Local mock of the Autosana API, for demos and manual testing only.

Not part of the action and never shipped with it. Uses the Python standard
library. It serves a status fixture from the endpoints entrypoint.sh calls:

  POST /api/v1/flows/run          -> {"batch_id": ..., "flow_run_count": N}
  GET  /api/v1/runs/status?...    -> the chosen fixture (always complete)
  POST /api/ci/upload-web-build   -> {"status": "registered", "app_id": ...}

Run it:
  python3 scripts/mock-autosana-server.py --fixture app_bug --port 8787

Then point the action at it with the api-url input (AUTOSANA_API_URL for
entrypoint.sh). See scripts/README.md.
"""
import argparse
import json
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from urllib.parse import urlparse

FIXTURE_DIR = Path(__file__).resolve().parent.parent / "fixtures"


def resolve_fixture(name):
    candidate = Path(name)
    if candidate.is_file():
        return candidate
    for option in (FIXTURE_DIR / name, FIXTURE_DIR / f"{name}.json", FIXTURE_DIR / f"status_{name}.json"):
        if option.is_file():
            return option
    available = ", ".join(sorted(p.stem.removeprefix("status_") for p in FIXTURE_DIR.glob("status_*.json")))
    sys.exit(f"Unknown fixture '{name}'. Available: {available}")


def make_handler(status_body, flow_count):
    class Handler(BaseHTTPRequestHandler):
        def _send(self, code, payload):
            body = json.dumps(payload).encode()
            self.send_response(code)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def _drain(self):
            length = int(self.headers.get("Content-Length") or 0)
            if length:
                self.rfile.read(length)

        def do_GET(self):
            path = urlparse(self.path).path
            if path == "/api/v1/runs/status":
                self._send(200, status_body)
            else:
                self._send(404, {"error": "unknown endpoint"})

        def do_POST(self):
            self._drain()
            path = urlparse(self.path).path
            if path == "/api/v1/flows/run":
                self._send(200, {"batch_id": "mock-batch-001", "flow_run_count": flow_count})
            elif path == "/api/ci/upload-web-build":
                self._send(200, {"status": "registered", "app_id": "mock-web-app"})
            else:
                self._send(404, {"error": "unknown endpoint"})

        def log_message(self, fmt, *args):
            # Log the method and path only. Never headers (they carry the API key).
            sys.stderr.write("mock-autosana: %s %s\n" % (self.command, urlparse(self.path).path))

    return Handler


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--fixture", default="all_pass", help="fixture name (for example app_bug) or a path to a JSON file")
    parser.add_argument("--port", type=int, default=8787)
    args = parser.parse_args()

    fixture = resolve_fixture(args.fixture)
    status_body = json.loads(fixture.read_text(encoding="utf-8"))
    flow_count = sum(len(g.get("runs", [])) for g in status_body.get("run_groups", []))

    server = HTTPServer(("127.0.0.1", args.port), make_handler(status_body, flow_count))
    print(f"mock-autosana: serving {fixture.name} on http://127.0.0.1:{args.port}", file=sys.stderr)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()

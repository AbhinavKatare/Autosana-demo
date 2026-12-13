"""Local static server for Agent Injection Bench (Python stdlib only)."""

from __future__ import annotations

import argparse
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import mimetypes
from pathlib import Path
from urllib.parse import urlparse

DEFAULT_DIST_DIR = Path(__file__).resolve().parent.parent / "frontend" / "dist"
CSP_HEADER = (
    "default-src 'self'; "
    "connect-src 'none'; "
    "img-src 'self'; "
    "style-src 'self' 'unsafe-inline'; "
    "script-src 'self'"
)


def make_handler(dist_dir: Path) -> type[BaseHTTPRequestHandler]:
    resolved_root = dist_dir.resolve()

    class BenchHandler(BaseHTTPRequestHandler):
        def _send_security_headers(self) -> None:
            self.send_header("Content-Security-Policy", CSP_HEADER)
            self.send_header("X-Content-Type-Options", "nosniff")
            self.send_header("Cache-Control", "no-store")

        def do_GET(self) -> None:  # noqa: N802
            parsed = urlparse(self.path)
            if parsed.path == "/health":
                payload = json.dumps({"status": "ok", "network_calls_allowed": False}).encode("utf-8")
                self.send_response(HTTPStatus.OK)
                self.send_header("Content-Type", "application/json; charset=utf-8")
                self.send_header("Content-Length", str(len(payload)))
                self._send_security_headers()
                self.end_headers()
                self.wfile.write(payload)
                return

            rel = parsed.path.lstrip("/") or "index.html"
            candidate = (resolved_root / rel).resolve()
            if not candidate.is_relative_to(resolved_root):
                self.send_error(HTTPStatus.FORBIDDEN)
                return

            if candidate.is_dir():
                candidate = candidate / "index.html"
            if not candidate.is_file():
                candidate = resolved_root / "index.html"
            if not candidate.is_file():
                self.send_error(HTTPStatus.NOT_FOUND, "frontend/dist/index.html not built")
                return

            ctype, _ = mimetypes.guess_type(str(candidate))
            body = candidate.read_bytes()
            self.send_response(HTTPStatus.OK)
            self.send_header("Content-Type", ctype or "application/octet-stream")
            self.send_header("Content-Length", str(len(body)))
            self._send_security_headers()
            self.end_headers()
            self.wfile.write(body)

        def log_message(self, format: str, *args: object) -> None:
            return

    return BenchHandler


def main() -> None:
    parser = argparse.ArgumentParser(description="Serve Agent Injection Bench locally.")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=8788)
    parser.add_argument("--dist-dir", type=Path, default=DEFAULT_DIST_DIR)
    args = parser.parse_args()

    server = ThreadingHTTPServer((args.host, args.port), make_handler(args.dist_dir))
    print(f"Agent Injection Bench listening on http://{args.host}:{args.port}")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()

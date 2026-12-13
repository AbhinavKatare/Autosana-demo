"""Unit tests for the local Python server and built React bundle."""

from __future__ import annotations

from http.server import ThreadingHTTPServer
import json
from pathlib import Path
import threading
import unittest
from urllib.request import urlopen

from server import DEFAULT_DIST_DIR, make_handler


class TestBenchServer(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.server = ThreadingHTTPServer(("127.0.0.1", 0), make_handler(DEFAULT_DIST_DIR))
        cls.port = cls.server.server_address[1]
        cls.thread = threading.Thread(target=cls.server.serve_forever, daemon=True)
        cls.thread.start()

    @classmethod
    def tearDownClass(cls) -> None:
        cls.server.shutdown()
        cls.server.server_close()

    def test_health_endpoint_and_csp(self) -> None:
        with urlopen(f"http://127.0.0.1:{self.port}/health") as resp:
            self.assertEqual(resp.status, 200)
            csp = resp.headers.get("Content-Security-Policy", "")
            self.assertIn("connect-src 'none'", csp)
            data = json.loads(resp.read().decode("utf-8"))
            self.assertEqual(data, {"status": "ok", "network_calls_allowed": False})

    def test_index_serves_built_react_bundle_with_no_external_urls(self) -> None:
        index_file = Path(DEFAULT_DIST_DIR) / "index.html"
        self.assertTrue(index_file.is_file(), "Run npm run build in frontend/ first")
        with urlopen(f"http://127.0.0.1:{self.port}/") as resp:
            self.assertEqual(resp.status, 200)
            html = resp.read().decode("utf-8")
            self.assertIn('<div id="root"></div>', html)
            self.assertNotIn("http://", html)
            self.assertNotIn("https://", html)


if __name__ == "__main__":
    unittest.main()

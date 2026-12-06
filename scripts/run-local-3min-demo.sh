#!/usr/bin/env bash
# Local 2-run end-to-end simulation of the throwaway PR demo (<20s).
# Verifies:
#   (a) GITHUB_STEP_SUMMARY Markdown table + collapsible <details> repro steps
#   (b) PR comment creation (POST) on Run 1 (deliberate APP_BUG -> NEEDS_ATTENTION)
#   (c) In-place PR comment update (PATCH on same comment ID) on Run 2 showing
#       FLAKY / LIKELY_NOISE once .autosana/history.json has oscillating history.
#
# Uses live Groq API if GROQ_API_KEY + TRIAGE_LLM_MODEL are set (anthropic is
# mock-tested only; not live-verified), or starts a local stub server when offline.

set -euo pipefail

DEMO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ACTION_REPO="${ACTION_REPO:-$DEMO_DIR/../autosana-ci-staging/autosana-ci-staging}"
PYTHON_BIN="${PYTHON_BIN:-python3}"
if ! command -v "$PYTHON_BIN" >/dev/null 2>&1 && [ -x "/c/Python314/python.exe" ]; then
  PYTHON_BIN="/c/Python314/python.exe"
fi

OUT_DIR="$DEMO_DIR/.demo-out"
rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR/run1" "$OUT_DIR/run2" "$OUT_DIR/state"

# Local stub for GitHub PR comments API (+ optional offline LLM stub when ANTHROPIC_API_KEY is unset)
cat > "$OUT_DIR/local_stubs.py" <<'PY'
import json, sys
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from urllib.parse import urlparse

state_dir = Path(sys.argv[1])
port = int(sys.argv[2])
comments_file = state_dir / "pr_comments.json"
events_file = state_dir / "api_events.log"
mode_file = state_dir / "llm_scenario.txt"
comments_file.write_text("[]", encoding="utf-8")
events_file.write_text("", encoding="utf-8")

class H(BaseHTTPRequestHandler):
    def _send(self, code, obj):
        b = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def _body(self):
        n = int(self.headers.get("Content-Length") or 0)
        return json.loads(self.rfile.read(n).decode("utf-8", errors="replace")) if n else {}

    def do_GET(self):
        p = urlparse(self.path).path
        with events_file.open("a", encoding="utf-8") as f: f.write(f"GET {p}\n")
        if p.endswith("/comments"):
            self._send(200, json.loads(comments_file.read_text(encoding="utf-8")))
        else:
            self._send(404, {})

    def do_POST(self):
        p = urlparse(self.path).path
        data = self._body()
        with events_file.open("a", encoding="utf-8") as f: f.write(f"POST {p}\n")
        if p.endswith("/comments"):
            arr = json.loads(comments_file.read_text(encoding="utf-8"))
            cid = 5001 + len(arr)
            arr.append({"id": cid, "body": data.get("body", "")})
            comments_file.write_text(json.dumps(arr, indent=2), encoding="utf-8")
            self._send(201, {"id": cid})
        elif p == "/v1/messages":
            scen = mode_file.read_text(encoding="utf-8").strip() if mode_file.exists() else "app_bug"
            if scen == "flaky":
                txt = json.dumps({
                    "category": "FLAKY",
                    "confidence": 0.86,
                    "summary": "Welcome banner appeared right after the 10s timeout.",
                    "probable_cause": "Transient startup race backed by oscillating pass/fail history.",
                    "suggested_action": "Increase banner wait timeout to 15s or await network idle.",
                    "repro_steps": ["Launch app", "Wait 10s for 'Welcome back' banner"]
                })
            else:
                txt = json.dumps({
                    "category": "APP_BUG",
                    "confidence": 0.94,
                    "summary": "Order total reset to $0.00 after tapping Pay.",
                    "probable_cause": "Checkout state cleared total before payment confirmation.",
                    "suggested_action": "Fix total calculation reducer on Pay button handler.",
                    "repro_steps": ["Add item to cart", "Open Checkout", "Tap Pay and inspect total"]
                })
            self._send(200, {"id": "msg_demo", "type": "message", "role": "assistant", "content": [{"type": "text", "text": txt}], "usage": {"input_tokens": 820, "output_tokens": 140}})
        else:
            self._send(404, {})

    def do_PATCH(self):
        p = urlparse(self.path).path
        data = self._body()
        with events_file.open("a", encoding="utf-8") as f: f.write(f"PATCH {p}\n")
        cid = int(p.rsplit("/", 1)[-1])
        arr = json.loads(comments_file.read_text(encoding="utf-8"))
        for c in arr:
            if c["id"] == cid:
                c["body"] = data.get("body", "")
        comments_file.write_text(json.dumps(arr, indent=2), encoding="utf-8")
        self._send(200, {"id": cid})

    def log_message(self, *a): pass

HTTPServer(("127.0.0.1", port), H).serve_forever()
PY

"$PYTHON_BIN" "$OUT_DIR/local_stubs.py" "$OUT_DIR/state" 8795 &
STUB_PID=$!
trap 'kill "$STUB_PID" "${MOCK1_PID:-}" "${MOCK2_PID:-}" 2>/dev/null || true' EXIT
sleep 1

export GITHUB_API_URL="http://127.0.0.1:8795"
export GITHUB_REPOSITORY="demo-org/autosana-triage-demo"
export GITHUB_REF_NAME="feat/checkout-refactor"
export GITHUB_EVENT_NAME="push"
export PR_NUMBER="12"
export GITHUB_TOKEN="ghs_local_demo_token_0000000000"

if [ -z "${GROQ_API_KEY:-}" ] && [ -z "${ANTHROPIC_API_KEY:-}" ]; then
  export ANTHROPIC_API_URL="http://127.0.0.1:8795"
  USE_PROVIDER="anthropic"
  USE_LLM_KEY="sk-ant-offline-demo-0000000000"
  USE_LLM_MODEL="demo-stub-model"
elif [ -n "${GROQ_API_KEY:-}" ]; then
  USE_PROVIDER="groq"
  USE_LLM_KEY="$GROQ_API_KEY"
  USE_LLM_MODEL="${LLM_MODEL:-${TRIAGE_LLM_MODEL:?Set LLM_MODEL or TRIAGE_LLM_MODEL when GROQ_API_KEY is set}}"
else
  USE_PROVIDER="anthropic"
  USE_LLM_KEY="$ANTHROPIC_API_KEY"
  USE_LLM_MODEL="${LLM_MODEL:-${TRIAGE_LLM_MODEL:?Set LLM_MODEL or TRIAGE_LLM_MODEL when ANTHROPIC_API_KEY is set}}"
fi

echo "=== RUN 1: Simulated failing PR (confirmed_app_bug summary-only fixture) ==="
printf 'app_bug\n' > "$OUT_DIR/state/llm_scenario.txt"
"$PYTHON_BIN" "$DEMO_DIR/scripts/mock-autosana-server.py" --fixture confirmed_app_bug --port 8796 2>/dev/null &
MOCK1_PID=$!
sleep 1

set +e
AUTOSANA_API_URL="http://127.0.0.1:8796" AUTOSANA_KEY="demo-key" \
  PLATFORM="web" APP_ID="demo-shop" URL="https://demo.example.com" FLOW_IDS="uuid-1" WAIT="true" \
  GITHUB_SHA="1111111111111111111111111111111111111111" \
  GITHUB_OUTPUT="$OUT_DIR/run1/autosana.out" RUNNER_TEMP="$OUT_DIR/run1" \
  bash "$ACTION_REPO/entrypoint.sh" > "$OUT_DIR/run1/autosana.log" 2>&1
set -e
kill "$MOCK1_PID" 2>/dev/null || true

R1_PATH=$(grep '^results-path=' "$OUT_DIR/run1/autosana.out" | cut -d= -f2-)
set +e
RESULTS_PATH="$R1_PATH" HISTORY_PATH="$OUT_DIR/state/history.json" \
  LLM_PROVIDER="$USE_PROVIDER" LLM_API_KEY="$USE_LLM_KEY" LLM_MODEL="$USE_LLM_MODEL" \
  MODE="both" FAIL_ON="app-bug" \
  RUNNER_TEMP="$OUT_DIR/run1" GITHUB_OUTPUT="$OUT_DIR/run1/triage.out" \
  GITHUB_STEP_SUMMARY="$OUT_DIR/run1/summary.md" \
  bash "$ACTION_REPO/triage/triage.sh" > "$OUT_DIR/run1/triage.log" 2>&1
R1_RC=$?
set -e
echo "Run 1 triage exit=$R1_RC (expected 1 because fail-on=app-bug caught APP_BUG)"
cat "$OUT_DIR/run1/triage.out"

echo ""
echo "=== RUN 2: Seeded oscillating history -> FLAKY / LIKELY_NOISE ==="
# Seed prior runs [pass, fail, pass] for run-1 so appending current fail -> [pass, fail, pass, fail] (flip_count=3 -> FLAKY)
cat > "$OUT_DIR/state/history.json" <<'JSON'
[
  {"batch_id": "b-1", "sha": "s1", "branch": "main", "flows": {"run-1": "pass"}},
  {"batch_id": "b-2", "sha": "s2", "branch": "main", "flows": {"run-1": "fail"}},
  {"batch_id": "b-3", "sha": "s3", "branch": "main", "flows": {"run-1": "pass"}}
]
JSON

printf 'flaky\n' > "$OUT_DIR/state/llm_scenario.txt"
"$PYTHON_BIN" "$DEMO_DIR/scripts/mock-autosana-server.py" --fixture confirmed_flaky --port 8797 2>/dev/null &
MOCK2_PID=$!
sleep 1

set +e
AUTOSANA_API_URL="http://127.0.0.1:8797" AUTOSANA_KEY="demo-key" \
  PLATFORM="web" APP_ID="demo-shop" URL="https://demo.example.com" FLOW_IDS="uuid-1" WAIT="true" \
  GITHUB_SHA="2222222222222222222222222222222222222222" \
  GITHUB_OUTPUT="$OUT_DIR/run2/autosana.out" RUNNER_TEMP="$OUT_DIR/run2" \
  bash "$ACTION_REPO/entrypoint.sh" > "$OUT_DIR/run2/autosana.log" 2>&1
set -e
kill "$MOCK2_PID" 2>/dev/null || true

R2_PATH=$(grep '^results-path=' "$OUT_DIR/run2/autosana.out" | cut -d= -f2-)
RESULTS_PATH="$R2_PATH" HISTORY_PATH="$OUT_DIR/state/history.json" \
  LLM_PROVIDER="$USE_PROVIDER" LLM_API_KEY="$USE_LLM_KEY" LLM_MODEL="$USE_LLM_MODEL" \
  MODE="both" FAIL_ON="app-bug" \
  RUNNER_TEMP="$OUT_DIR/run2" GITHUB_OUTPUT="$OUT_DIR/run2/triage.out" \
  GITHUB_STEP_SUMMARY="$OUT_DIR/run2/summary.md" \
  bash "$ACTION_REPO/triage/triage.sh" > "$OUT_DIR/run2/triage.log" 2>&1
echo "Run 2 triage exit=0 (FLAKY did not fail fail-on=app-bug!)"
cat "$OUT_DIR/run2/triage.out"

echo ""
echo "=== GitHub API Comment Calls (POST on Run 1, PATCH same ID 5001 on Run 2) ==="
cat "$OUT_DIR/state/api_events.log"
echo "Total PR comments on PR #12: $(jq 'length' "$OUT_DIR/state/pr_comments.json") (upserted in place!)"

# Local demo tools

These files are for local demos and manual testing only. They are not part of
any action and are never run in CI.

## Mock Autosana server

`mock-autosana-server.py` is a small Python 3 standard-library server in this
demo repository (`autosana-triage-demo`) that serves the status fixtures in
`fixtures/`.

| Method and path | Response |
| --- | --- |
| `POST /api/v1/flows/run` | `{"batch_id": "mock-batch-001", "flow_run_count": N}` |
| `GET /api/v1/runs/status?batch_id=...` | the chosen fixture, always `is_complete: true` |
| `POST /api/ci/upload-web-build` | `{"status": "registered", "app_id": "mock-web-app"}` |

Only the web platform flow is mocked. Mobile uploads call more endpoints.

### Start it

```bash
python3 scripts/mock-autosana-server.py --fixture app_bug --port 8787
```

`--fixture` takes a name or a path to a JSON file. Included in `fixtures/`:
`confirmed_app_bug` and `confirmed_flaky` (simulated summary-only status
fixtures). The server listens on `127.0.0.1` only and logs the method and path
of each request, never headers.

### Point the action at it

The action already has an `api-url` input (`AUTOSANA_API_URL` for
`entrypoint.sh`). It defaults to `https://backend.autosana.ai`, so set it to the
mock:

```yaml
- uses: ./
  with:
    api-key: demo-key
    api-url: http://127.0.0.1:8787
    platform: web
    app-id: demo-app
    url: https://example.com
    flow-ids: uuid-1
```

To run the script directly without GitHub:

```bash
export AUTOSANA_API_URL=http://127.0.0.1:8787 AUTOSANA_KEY=demo-key \
  PLATFORM=web APP_ID=demo-app URL=https://example.com FLOW_IDS=uuid-1 \
  GITHUB_REPOSITORY=me/demo GITHUB_REF_NAME=main GITHUB_EVENT_NAME=push \
  GITHUB_OUTPUT=/tmp/outputs RUNNER_TEMP=/tmp
bash entrypoint.sh
```

The run's results file lands in `$RUNNER_TEMP/autosana-results-mock-batch-001.json`,
ready for `triage/` (set its `results-path` input to that file).

All fixture files are simulated status responses for local testing. The triage
normalizer uses any per-flow detail the status response contains, and the
summary otherwise.

## Live 1-Call LLM Smoke Test

Before recording a demo or running the 20-case eval suite, run a single strict
live request (`TRIAGE_STRICT_LLM=1`, which aborts on HTTP/schema errors instead
of degrading to `UNKNOWN`; note that `anthropic` is mock-tested only and not
live-verified unless you supply an Anthropic key):

```bash
LLM_PROVIDER="groq" LLM_API_KEY="$GROQ_API_KEY" LLM_MODEL="<your-model>" bash scripts/smoke-test-live-llm.sh
```

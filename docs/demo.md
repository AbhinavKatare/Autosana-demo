# 3-Minute Reproducible Demo Guide (`autosana-triage-demo`)

This throwaway repository demonstrates the forked `autosana-ci` result outputs + `autosana-ci/triage` sub-action end-to-end without touching production application repos.

It runs **two modes** in `.github/workflows/triage-demo.yml`:
1. **Mock mode (`DEMO_MODE=mock`, default):** Boots `scripts/mock-autosana-server.py` inside the runner on `http://127.0.0.1:8787` using the upstream `api-url` input (`action.yml` lines 76–79) and serves **strictly confirmed-shape summary-only fixtures** (`confirmed_app_bug`, `confirmed_flaky` — `{id, name, status, url, summary}`, zero invented `steps` or `video_url` fields). GitHub Actions caches, `GITHUB_STEP_SUMMARY`, PR comments, and Anthropic API calls all run live.
2. **Live mode (`DEMO_MODE=live`):** Runs against `https://backend.autosana.ai` with your own Autosana account (`AUTOSANA_KEY`, `AUTOSANA_APP_ID`, `AUTOSANA_URL`, `AUTOSANA_FLOW_IDS`) so you can show real production `/api/v1/runs/status` summaries alongside the deterministic mock scenarios.

---

## Step 0 (Mandatory Before Recording): Verify Git History & Run Live Anthropic Smoke + Evals

Because production `triage.sh` degrades LLM errors to `UNKNOWN` with a warning, **never record before verifying your live Anthropic key and pasting real eval numbers into PR 2**. Both commands below set `TRIAGE_STRICT_LLM=1` so any auth, header (`anthropic-version: 2026-10-21`), or schema issue fails loudly (`exit 1`):

```bash
cd "d:/Company codes/autospy/autosana-ci-staging/autosana-ci-staging"

# 1. Confirm upstream commit history is intact (must show 6fa560c Initial commit)
git log --oneline | tail -3
git diff upstream/staging..feat/action-result-outputs -- action.yml

# 2. Run 1-call strict live smoke test (summary-only fixture, fails loudly on error)
LLM_API_KEY="sk-ant-..." LLM_MODEL="<your-model>" bash scripts/smoke-test-live-llm.sh

# 3. Run the 20-case live eval suite and copy evals/latest-results.md into PR 2's body
LLM_API_KEY="sk-ant-..." LLM_MODEL="<your-model>" EVAL_MIN_ACCURACY="0.80" bash evals/run.sh
```

*(Fallback only if you ever move patches into a fresh clone of your GitHub fork:)*
```bash
# Only needed if a directory lacks upstream history:
git format-patch upstream/staging..feat/triage-flakiness-history -o /tmp/triage-patches
# Inside fresh fork clone: git checkout -b feat/triage-flakiness-history upstream/staging && git am /tmp/triage-patches/*.patch
```

---

## Full GitHub PR Demo in 3 Minutes

### 1. Push the 3 stacked branches to your `autosana-ci` fork (30s)

*(Uses `set-url ... || add` so it succeeds whether or not `origin` already exists:)*
```bash
cd "d:/Company codes/autospy/autosana-ci-staging/autosana-ci-staging"
FORK_URL="https://github.com/<YOUR_GITHUB_USER>/autosana-ci.git"
git remote set-url origin "$FORK_URL" 2>/dev/null || git remote add origin "$FORK_URL"
git push -u origin feat/action-result-outputs feat/triage-action feat/triage-flakiness-history
```

### 2. Create & configure the throwaway GitHub repo (45s)

```bash
cd "d:/Company codes/autospy/autosana-triage-demo"
gh repo create <YOUR_GITHUB_USER>/autosana-triage-demo --public --source=. --remote=origin --push

gh secret set ANTHROPIC_API_KEY -R <YOUR_GITHUB_USER>/autosana-triage-demo
gh variable set FORK_REPO --body "<YOUR_GITHUB_USER>/autosana-ci" -R <YOUR_GITHUB_USER>/autosana-triage-demo
gh variable set FORK_REF --body "feat/triage-flakiness-history" -R <YOUR_GITHUB_USER>/autosana-triage-demo
gh variable set TRIAGE_LLM_MODEL --body "<your-model>" -R <YOUR_GITHUB_USER>/autosana-triage-demo
```

### 3. Clear any rehearsal caches, then trigger Run 1 — Failing PR (`APP_BUG`) (45s)

Rehearsal runs write `.autosana/history.json` to GitHub Actions cache. Always wipe caches before your clean take, and use **single quotes** on the commit message so `$0` in `$0.00` is not expanded by Bash:

```bash
gh cache delete --all -R <YOUR_GITHUB_USER>/autosana-triage-demo || true

git checkout -B demo/failing-checkout main
printf 'confirmed_app_bug\n' > demo-scenario.txt
git add demo-scenario.txt
git commit -m 'Simulate checkout $0.00 regression' --allow-empty
git push -f -u origin demo/failing-checkout
gh pr create --title "Refactor checkout Pay handler" --body "Demo PR for Autosana AI Triage"
```

What Run 1 shows:
- **(a) Job Summary (`GITHUB_STEP_SUMMARY`):** Verdict `NEEDS_ATTENTION`, `App bugs: 1`, failed-flows table classifying `Pay With Card` as `APP_BUG`, and collapsible `<details>` repro steps.
- **(b) PR Comment:** A single `<!-- autosana-triage -->` comment created on the PR, and the workflow step exits `1` because `fail-on: app-bug` caught `APP_BUG`.

### 4. Trigger Run 2 — Seeded History -> `FLAKY` / `LIKELY_NOISE` (45s)

Seed 3 prior runs (`pass -> fail -> pass`) in `demo-seed-history.json` (wipe the Run 1 cache first so the workflow loads the seeded file cleanly) and switch to `confirmed_flaky`:

```bash
gh cache delete --all -R <YOUR_GITHUB_USER>/autosana-triage-demo || true

cat > demo-seed-history.json <<'EOF'
[
  {"batch_id": "b-1", "sha": "s1", "branch": "main", "flows": {"run-1": "pass"}},
  {"batch_id": "b-2", "sha": "s2", "branch": "main", "flows": {"run-1": "fail"}},
  {"batch_id": "b-3", "sha": "s3", "branch": "main", "flows": {"run-1": "pass"}}
]
EOF
printf 'confirmed_flaky\n' > demo-scenario.txt
git add demo-seed-history.json demo-scenario.txt
git commit -m 'Re-run with seeded pass/fail/pass history'
git push
```

What Run 2 shows:
- **(c) Second Run (`FLAKY` from seeded history + in-place PR comment upsert):**
  - `triage/lib/history.sh` appends the current `fail` onto the seeded `[pass, fail, pass]` sequence (`flip_count: 3`, `failure_rate: 0.5` -> `FLAKY`). Say **"seeded history"** explicitly on camera.
  - The **existing** `<!-- autosana-triage -->` PR comment updates in place via `PATCH` (still 1 comment total on the PR).
  - Run verdict becomes `LIKELY_NOISE` (when model confidence >= 0.7) and the check turns **green** under `fail-on: app-bug`.

### 5. Live Autosana Segment (Shows Real Production Summary Shape)

Because real `/api/v1/runs/status` responses may only carry a short one-line `summary` (and unconfirmed fields like `steps` may be absent), run one workflow dispatch against your real Autosana web app to show honest live behavior:

```bash
gh secret set AUTOSANA_KEY -R <YOUR_GITHUB_USER>/autosana-triage-demo
gh variable set AUTOSANA_APP_ID --body "<your-web-app-id>" -R <YOUR_GITHUB_USER>/autosana-triage-demo
gh variable set AUTOSANA_URL --body "<your-preview-url>" -R <YOUR_GITHUB_USER>/autosana-triage-demo
gh variable set AUTOSANA_FLOW_IDS --body "<your-failing-flow-uuid>" -R <YOUR_GITHUB_USER>/autosana-triage-demo

gh workflow run triage-demo.yml -f demo_mode=live -R <YOUR_GITHUB_USER>/autosana-triage-demo
```

---

## Local 20-Second Dry Run (`run-local-3min-demo.sh`)

```bash
cd "d:/Company codes/autospy/autosana-triage-demo"
bash scripts/run-local-3min-demo.sh
```

---

## Step-by-Step Screen-Recording Checklist (2-Minute Video)

### Pre-Recording Checklist
- [ ] Run `scripts/smoke-test-live-llm.sh` and `evals/run.sh` with your real `ANTHROPIC_API_KEY`; paste the real table from `evals/latest-results.md` into PR 2's description.
- [ ] Run `gh cache delete --all -R <YOUR_GITHUB_USER>/autosana-triage-demo` before recording Run 1 so leftover rehearsal caches don't alter history counts.
- [ ] Record one complete clean run beforehand and keep those completed GitHub tabs open as a fallback in case runner queues or LLM latency spike during recording.
- [ ] Browser at **125% zoom**, **Do Not Disturb** enabled, terminal `clear`ed (zero secrets in scrollback).
- [ ] **Never recite scripted confidence or accuracy numbers from memory**—read the actual confidence, token counts, and eval score shown on your screen.
- [ ] Pre-open 5 tabs:
  1. **Tab 1:** Fork PR 1 diff (`feat/action-result-outputs` — `+29` lines in `entrypoint.sh` + 6 outputs in `action.yml`).
  2. **Tab 2:** Throwaway PR after **Run 1** (`APP_BUG` comment + red `fail-on: app-bug` check + Job Summary).
  3. **Tab 3:** Throwaway PR after **Run 2** (same comment updated in place via `PATCH`, **seeded** `FLAKY` history, green check).
  4. **Tab 4:** Live `DEMO_MODE=live` Job Summary against real Autosana (showing how triage handles real production one-line `summary` strings, degrading thin summaries to `UNKNOWN` rather than guessing).
  5. **Tab 5:** `evals/latest-results.md` + Bats test summary (`269` baseline -> `279` PR 1 -> `387` PR 2 -> `393` PR 3).

### Recording Steps
- [ ] **0:00–0:20:** Tab 1 — Show PR 1's minimal output additions (`status`, counts, `results-path` in `RUNNER_TEMP`).
- [ ] **0:20–0:55:** Tab 2 — Show Run 1 (`APP_BUG`, `NEEDS_ATTENTION`, expanded `<details>` repro steps, red check), reading the live confidence score off the table.
- [ ] **0:55–1:25:** Tab 3 — Show Run 2 with **seeded** `[pass, fail, pass]` history: point out the in-place `PATCH` on the same PR comment, the code-enforced `FLAKY` gate in `prompt.sh`, and the green check.
- [ ] **1:25–2:00:** Tab 4 & Tab 5 — Show the live Autosana run + your real 20-case eval table, note what was live vs mocked, and close with the status-schema question for maintainers.

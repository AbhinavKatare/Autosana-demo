# 3-Minute Reproducible Demo Guide (`autosana-triage-demo`)

This throwaway repository demonstrates the forked `autosana-ci` result outputs + `autosana-ci/triage` sub-action end-to-end without touching production application repos.

It runs **two modes** in `.github/workflows/triage-demo.yml`:
1. **Mock mode (`DEMO_MODE=mock`, default):** Boots `scripts/mock-autosana-server.py` inside this repo on `http://127.0.0.1:8787` using the upstream `api-url` input (`action.yml` lines 76–79) and serves **simulated summary-only status fixtures** (`fixtures/status_confirmed_app_bug.json`, `fixtures/status_confirmed_flaky.json`). GitHub Actions caches, `GITHUB_STEP_SUMMARY`, PR comments, and your configured LLM (`groq`; `anthropic` is mock-tested only and not live-verified) run live.
2. **Live mode (`DEMO_MODE=live`):** Runs against `https://backend.autosana.ai` with your own Autosana account (`AUTOSANA_KEY`, `AUTOSANA_APP_ID`, `AUTOSANA_URL`, `AUTOSANA_FLOW_IDS`) so you can show real `/api/v1/runs/status` responses alongside the simulated fixture scenarios.

---

## Step 0: Verify Git History & Live Groq Smoke + Evals (Before Recording)

```bash
cd "d:/Company codes/autospy/autosana-ci-staging/autosana-ci-staging"

# 1. Confirm upstream commit history is intact
git log --oneline | tail -3
git diff upstream/staging..feat/action-result-outputs -- action.yml

# 2. Run 1-call strict live smoke test on Groq (uses .env or explicit env vars)
LLM_PROVIDER="groq" LLM_API_KEY="$GROQ_API_KEY" LLM_MODEL="<your-model>" bash scripts/smoke-test-live-llm.sh

# 3. Run the 20-case simulated regression check on Groq with rate-limit spacing
LLM_PROVIDER="groq" LLM_API_KEY="$GROQ_API_KEY" LLM_MODEL="<your-model>" EVAL_CASE_DELAY_SECONDS="3" EVAL_MIN_ACCURACY="0.80" bash evals/run.sh
```

---

## Full GitHub PR Demo in 3 Minutes

### 1. Push the contribution branches to your `autosana-ci` fork (never push `archive/*`)

```bash
cd "d:/Company codes/autospy/autosana-ci-staging/autosana-ci-staging"
FORK_URL="https://github.com/<YOUR_GITHUB_USER>/autosana-ci.git"
git remote set-url origin "$FORK_URL" 2>/dev/null || git remote add origin "$FORK_URL"
git push -u origin \
  feat/action-result-outputs \
  feat/triage-core \
  feat/triage-pr-comment \
  feat/triage-flakiness-history \
  feat/triage-evals \
  feat/ci-shellcheck-triage
```

### 2. Create & configure the throwaway GitHub repo (45s)

```bash
cd "d:/Company codes/autospy/autosana-triage-demo"
gh repo create <YOUR_GITHUB_USER>/autosana-triage-demo --public --source=. --remote=origin --push

gh secret set GROQ_API_KEY -R <YOUR_GITHUB_USER>/autosana-triage-demo
# Optional if you also want to test Anthropic:
# gh secret set ANTHROPIC_API_KEY -R <YOUR_GITHUB_USER>/autosana-triage-demo

gh variable set FORK_REPO --body "<YOUR_GITHUB_USER>/autosana-ci" -R <YOUR_GITHUB_USER>/autosana-triage-demo
gh variable set FORK_REF --body "feat/triage-flakiness-history" -R <YOUR_GITHUB_USER>/autosana-triage-demo
gh variable set LLM_PROVIDER --body "groq" -R <YOUR_GITHUB_USER>/autosana-triage-demo
gh variable set LLM_MODEL --body "openai/gpt-oss-120b" -R <YOUR_GITHUB_USER>/autosana-triage-demo
```

### 3. Clear caches, then trigger Run 1 — Failing PR (`confirmed_app_bug` fixture)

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

### 4. Clear caches, then trigger Run 2 — Seeded History -> `FLAKY` / `LIKELY_NOISE`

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
  - Run verdict becomes `LIKELY_NOISE` and the check turns **green** under `fail-on: app-bug`.

---

## Live Autosana Run Checklist (Real Account, Real Status Response)

Use this checklist to run the forked action against your own Autosana account with a deliberately broken test app, inspect the real `/api/v1/runs/status` JSON, and save a sanitized copy:

- [ ] **1. Configure Autosana secrets & vars in `autosana-triage-demo`:**
  ```bash
  gh secret set AUTOSANA_KEY -R <YOUR_GITHUB_USER>/autosana-triage-demo
  gh variable set AUTOSANA_APP_ID --body "<your-web-app-id>" -R <YOUR_GITHUB_USER>/autosana-triage-demo
  gh variable set AUTOSANA_URL --body "<your-deliberately-broken-url>" -R <YOUR_GITHUB_USER>/autosana-triage-demo
  gh variable set AUTOSANA_FLOW_IDS --body "<your-flow-uuid>" -R <YOUR_GITHUB_USER>/autosana-triage-demo
  ```
- [ ] **2. Trigger the live run:**
  ```bash
  gh workflow run triage-demo.yml -f demo_mode=live -R <YOUR_GITHUB_USER>/autosana-triage-demo
  ```
- [ ] **3. Download or inspect `$RUNNER_TEMP/autosana-results-<batch-id>.json`** (for example by adding a temporary `actions/upload-artifact@v4` step for `steps.pick.outputs.results-path` on your private test run, then deleting the artifact after).
- [ ] **4. Scrub any account-specific tokens, emails, or internal URLs** from the downloaded JSON (`jq 'del(.. | .token?) '` and check with `grep -E 'http|@|key'`), then save it locally as `fixtures/live_autosana_sanitized.json` (never commit secrets).
- [ ] **5. Record the exact keys actually returned** (`jq '{top: keys, group: (.run_groups[0] | keys), run: (.run_groups[0].runs[0] | keys), summary: (.summary | keys)}' fixtures/live_autosana_sanitized.json`) so you know whether `steps`, `duration`, or `video_url` are present in production.

---

## Local 20-Second Dry Run (`run-local-3min-demo.sh`)

```bash
cd "d:/Company codes/autospy/autosana-triage-demo"
bash scripts/run-local-3min-demo.sh
```

---

## Step-by-Step Screen-Recording Checklist (2-Minute Video)

- [ ] Run `gh cache delete --all -R <YOUR_GITHUB_USER>/autosana-triage-demo` before recording so rehearsal caches don't pollute history.
- [ ] Keep one completed clean run open in browser tabs as a fallback.
- [ ] Browser at **125% zoom**, **Do Not Disturb** enabled, terminal `clear`ed.
- [ ] **Read live numbers off your screen** (never recite scripted confidence scores).
- [ ] **0:00–0:20:** PR 1 (`feat/action-result-outputs`) — show `status`, counts, and `results-path`.
- [ ] **0:20–0:55:** Run 1 (`APP_BUG`, `NEEDS_ATTENTION`, expanded `<details>` repro steps, red check) — disclose clearly: *"this part uses simulated fixtures"*.
- [ ] **0:55–1:25:** Run 2 (`FLAKY` from **seeded** history, same PR comment updated in place, green check).
- [ ] **1:25–2:00:** Live Autosana run (`DEMO_MODE=live`) + 20-case simulated regression check on Groq + close.

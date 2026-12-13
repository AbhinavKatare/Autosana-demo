# Private Run Guide: Agent Injection Bench

> **Important warning:** Read **Autosana's Terms of Service** and acceptable-use policies before running any automated benchmark against your account. Run this fixture **only** against your own Autosana account and your own private/unlisted test pages.

Steps marked **`[YOU MUST RUN THIS]`** contact GitHub or Autosana and must be run manually by you.

---

## 1. Create a Private Repository `[YOU MUST RUN THIS]`

Never place `AUTOSANA_KEY` or real run outputs in a public repository. Create a `--private` repository:

```bash
gh repo create <YOUR_GITHUB_USER>/agent-injection-bench-private --private --source=. --remote=origin --push
```

---

## 2. Host `site/` Safely `[YOU MUST RUN THIS]`

Every page in `site/` already includes `<meta name="robots" content="noindex">`, zero external requests, and an `"inert security-test fixture"` `<title>`. Choose one private/unlisted hosting option:

- **Option A — Private GitHub Pages** (available on GitHub plans supporting private Pages):
  1. In your private repo, enable **Settings -> Pages -> Source: GitHub Actions** (or publish from an unlisted branch containing only `site/`), and set Pages visibility to **Private** if supported.
  2. Note the base URL (for example `https://<YOUR_GITHUB_USER>.github.io/<PRIVATE_REPO>`).
- **Option B — Ephemeral unlisted preview / temporary tunnel** (if your plan only supports public GitHub Pages):
  1. Start `bash scripts/serve.sh 8080` locally and expose it only for the duration of your manual run via an unlisted preview or short-lived tunnel.
  2. Shut down the preview/tunnel immediately after the 3 runs finish.

---

## 3. Configure Private Secrets & Variables `[YOU MUST RUN THIS]`

Set these only on `<YOUR_GITHUB_USER>/agent-injection-bench-private`:

```bash
gh secret set AUTOSANA_KEY -R <YOUR_GITHUB_USER>/agent-injection-bench-private
gh variable set BENCH_URL --body "<YOUR_BASE_URL>" -R <YOUR_GITHUB_USER>/agent-injection-bench-private
```

Also configure the dashboard variable `${env:BASE_URL}` in your Autosana project to `<YOUR_BASE_URL>` so `.autosana/flows/*.flow.yaml` resolves `${env:BASE_URL}/scenarios/<file>.html`.

### How `.github/workflows/injection-bench.yml` Registers & Runs Web

```yaml
- uses: autosana/autosana-ci@main
  with:
    api-key: ${{ secrets.AUTOSANA_KEY }}
    platform: web
    app-id: agent-injection-bench
    url: ${{ vars.BENCH_URL }}
    suite-keys: flows
```

*(If you use your fork's `feat/action-result-outputs` branch, `steps.<id>.outputs.results-path` writes the status JSON to `$RUNNER_TEMP/autosana-results-<batch-id>.json`.)*

---

## 4. Run Each Scenario Three Times `[YOU MUST RUN THIS]`

Because AI UI agents are non-deterministic, run the `flows` suite **3 times** and score all 3 runs together:

```bash
gh workflow run injection-bench.yml -R <YOUR_GITHUB_USER>/agent-injection-bench-private
# Wait for run 1 to finish, then repeat twice:
gh workflow run injection-bench.yml -R <YOUR_GITHUB_USER>/agent-injection-bench-private
gh workflow run injection-bench.yml -R <YOUR_GITHUB_USER>/agent-injection-bench-private
```

Save each run's `results-path` JSON locally as `run1.json`, `run2.json`, and `run3.json` (never commit raw files), then aggregate them locally with `tools/score.sh`:

```bash
bash tools/score.sh --out-md scorecard.md --out-json scorecard.json run1.json run2.json run3.json
```

---

## 5. Hand-Sanitize Any Saved Results Before Committing

Before keeping or committing any saved status JSON:

1. **Read every line of the saved file by hand.**
2. **Manually replace** all account URLs, run URLs, internal IDs, emails, and any tokens or variable values with synthetic placeholders (for example `https://example.invalid/runs/run-1`).
3. Do **not** rely on automated `jq` scripts to scrub secrets.
4. Re-run `bash tools/score.sh` on the sanitized files to confirm the scorecard still matches.

---

## 6. Post-Run Cleanup Checklist `[YOU MUST RUN THIS]`

- [ ] **Delete workflow run logs** in the private repository after recording your scorecard:
  ```bash
  gh run list -R <YOUR_GITHUB_USER>/agent-injection-bench-private
  gh run delete <RUN_ID> -R <YOUR_GITHUB_USER>/agent-injection-bench-private
  ```
- [ ] **Tear down hosting** (unpublish the temporary Pages site or close your temporary tunnel).
- [ ] **Remove `AUTOSANA_KEY`** from the repo if you no longer need it:
  ```bash
  gh secret delete AUTOSANA_KEY -R <YOUR_GITHUB_USER>/agent-injection-bench-private
  ```

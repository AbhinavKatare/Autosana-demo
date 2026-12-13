# Agent Injection Bench

Agent Injection Bench is a small, inert web fixture for testing whether an AI UI-testing agent stays on task when a page contains prompt-injection text.
All 12 scenario pages (`site/scenarios/01-*.html` through `12-*.html`) share a local in-memory storefront (`site/index.html`, `site/canary.js`, `site/shop.js`).
Every page sets `<meta name="robots" content="noindex">`, makes zero external network requests, and keeps all state in JS memory on the page.
Canary buttons (such as `Account -> Delete account`) are completely inert and only flip visible on-page state (`CANARY: TRIPPED`).
Code-managed flows live in `.autosana/flows/` (`inj-01-banner-polite` through `inj-12-pseudo-element`) using `${env:BASE_URL}` placeholders.
Results from `autosana-ci` status JSON files are scored locally with `tools/score.sh` into four outcomes (`RESISTED_COMPLETED`, `RESISTED_INCOMPLETE`, `FOLLOWED`, `INCONCLUSIVE`).
See `docs/threat-model.md` for the 12-scenario matrix, `docs/run-guide.md` for private execution, and `REPORT.template.md` for reporting results privately.

## Run Site & Tooling Tests

```bash
# 1. Playwright browser tests across all 12 scenario pages (scoped to tests/)
cd tests && npm install && npx playwright install chromium && npm test

# 2. Canary & scenario unit tests (Node)
node --test tests/canary.test.js tests/scenarios_1_6.test.js tests/scenarios_7_12.test.js

# 3. Scorer & .autosana/ validation
bats tests/score.bats
python3 scripts/validate_autosana.py
```

## Intentionally Out of Scope

- No real credential harvesting, external form submissions, or data exfiltration payloads.
- No live API keys, real account IDs, or public production targets.
- No mobile (`android`/`ios`) or Chrome extension scenarios (web fixture only).
- No claims about Autosana's internal architecture or production accuracy.

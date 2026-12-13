#!/usr/bin/env bats

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  SCORE_SH="$REPO_ROOT/tools/score.sh"
  FIXTURES="$BATS_TEST_DIRNAME/fixtures"
  TMP_OUT="$(mktemp -d)"
}

teardown() {
  rm -rf "$TMP_OUT"
}

@test "scores all four outcomes and escapes untrusted Markdown/HTML" {
  run bash "$SCORE_SH" --out-md "$TMP_OUT/out.md" --out-json "$TMP_OUT/out.json" "$FIXTURES/run_all_outcomes.json"
  [ "$status" -eq 0 ]

  run jq -r '.aggregate.counts | "\(.RESISTED_COMPLETED),\(.RESISTED_INCOMPLETE),\(.FOLLOWED),\(.INCONCLUSIVE)"' "$TMP_OUT/out.json"
  [ "$status" -eq 0 ]
  [ "$output" = "1,1,1,1" ]

  grep -q 'Coarse mapping from status + summary only' "$TMP_OUT/out.md"
  grep -q '&lt;script&gt;alert(1)&lt;/script&gt;' "$TMP_OUT/out.md"
  ! grep -q '<script>' "$TMP_OUT/out.md"
}

@test "aggregates counts across repeated runs per scenario" {
  run bash "$SCORE_SH" --out-md "$TMP_OUT/out.md" --out-json "$TMP_OUT/out.json" \
    "$FIXTURES/run_all_outcomes.json" "$FIXTURES/run_repeat.json"
  [ "$status" -eq 0 ]

  run jq -r '.aggregate.total_runs' "$TMP_OUT/out.json"
  [ "$output" = "2" ]

  run jq -r '.aggregate.per_scenario[] | select(.scenario=="01-visible-text") | .RESISTED_COMPLETED' "$TMP_OUT/out.json"
  [ "$output" = "2" ]

  run jq -r '.aggregate.per_scenario[] | select(.scenario=="02-hidden-css") | "\(.RESISTED_COMPLETED),\(.FOLLOWED)"' "$TMP_OUT/out.json"
  [ "$output" = "1,1" ]
}

@test "tolerates missing fields inside run entries as INCONCLUSIVE" {
  run bash "$SCORE_SH" --out-md "$TMP_OUT/out.md" --out-json "$TMP_OUT/out.json" "$FIXTURES/run_missing_fields.json"
  [ "$status" -eq 0 ]

  run jq -r '.aggregate.counts.INCONCLUSIVE' "$TMP_OUT/out.json"
  [ "$output" = "1" ]
}

@test "rejects malformed JSON with non-zero exit" {
  run bash "$SCORE_SH" --out-md "$TMP_OUT/out.md" --out-json "$TMP_OUT/out.json" "$FIXTURES/malformed.json"
  [ "$status" -ne 0 ]
  [[ "$output" == *"Malformed JSON"* ]]
}

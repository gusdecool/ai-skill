#!/usr/bin/env bash
# Tests for board-merge-qa (list, merge, deploy, finish), with gh and curl replaced by the stubs in tests/stubs.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MQA="$REPO/skills/gd-board-worker/scripts/board-merge-qa"
FIX="$REPO/tests/fixtures/board"
export BOARD_WORKER_CONFIG="$FIX/config"
export STUB_DIR
STUB_DIR="$(mktemp -d)"
export PATH="$REPO/tests/stubs:$PATH"
export BOARD_JIRA_CONFIG="$STUB_DIR/jira"
printf "JIRA_SITE='https://x.atlassian.net'\nJIRA_EMAIL='a@b.c'\nJIRA_TOKEN='FAKE-TOKEN-abc'\n" >"$BOARD_JIRA_CONFIG"
export DEPLOY_WAIT_TRIES=2 DEPLOY_WAIT_SECONDS=0 HEALTH_TRIES=2 HEALTH_SECONDS=0
FAILS=0
SHA=0123456789abcdef0123456789abcdef01234567

# Removes the stub output directory.
# shellcheck disable=SC2317,SC2329 # invoked by the EXIT trap
cleanup() { rm -rf "$STUB_DIR"; }
trap cleanup EXIT

# Records a failure when two values differ.
assert_eq() {
  if [ "$2" != "$3" ]; then echo "FAIL: $1 (expected '$2', got '$3')"; FAILS=$((FAILS + 1)); else echo "ok: $1"; fi
}

# Adds a fake Jira route: name, "METHOD URL" glob, "<code>|<json>".
route() {
  mkdir -p "$STUB_DIR/curl-routes"
  printf '%s\n%s\n' "$2" "$3" >"$STUB_DIR/curl-routes/$1"
}

# Resets every stub and sets a happy path: BM-5 in QA with component gusdecool/x, Auto merge ticked, private repo.
reset() {
  rm -rf "$STUB_DIR"/gh-* "$STUB_DIR/calls.log" "$STUB_DIR"/curl-* "$STUB_DIR/curl-routes"
  : >"$STUB_DIR/curl-responses"
  route 10-field 'GET */rest/api/2/field' '200|[{"id":"customfield_10036","name":"Auto merge","custom":true}]'
  route 11-approve 'GET */issue/BM-5?fields=customfield_10036' '200|{"fields":{"customfield_10036":[{"value":"Yes"}]}}'
  route 12-comp 'GET */issue/BM-5?fields=components' '200|{"fields":{"components":[{"name":"gusdecool/x"}]}}'
  route 13-status 'GET */issue/BM-5?fields=status' '200|{"fields":{"status":{"name":"QA"}}}'
  route 14-trans 'GET */issue/BM-5/transitions' '200|{"transitions":[{"id":"9","to":{"name":"Done"}}]}'
  route 15-post 'POST */issue/BM-5/*' '204|'
  echo '{"visibility":"PRIVATE","defaultBranchRef":{"name":"main"}}' >"$STUB_DIR/gh-repo-view"
  printf '# x\n\n## UAT\n\nUAT: none\n' >"$STUB_DIR/gh-api--H"
  echo src/a.ts >"$STUB_DIR/gh-pr-diff"
  # Calls of gh pr view in order: the gate, the merge pre-check, the post-merge read.
  {
    echo '{"headRefName":"BM-5-fix","state":"OPEN","baseRefName":"main"}'
    echo '{"isDraft":false,"mergeable":"MERGEABLE","mergeStateStatus":"CLEAN"}'
    echo "{\"state\":\"MERGED\",\"mergeCommit\":{\"oid\":\"$SHA\"}}"
  } >"$STUB_DIR/gh-seq-pr-view"
}

# Runs board-merge-qa with the arguments; stdout goes to OUT and the exit code to CODE.
run() {
  OUT="$(bash "$MQA" "$@" 2>"$STUB_DIR/err")"
  CODE=$?
}
# Counts the stub calls that mention the text.
calls() {
  local n
  n="$(grep -c -F -- "$1" "$STUB_DIR/calls.log" 2>/dev/null)" || true
  echo "${n:-0}"
}

echo "list"
reset
SEARCH='200|{"isLast":true,"issues":[{"key":"BM-5","fields":{"components":[{"name":"gusdecool/x"}]}},'
SEARCH+='{"key":"BM-6","fields":{"components":[{"name":"gusdecool/x"},{"name":"gusdecool/y"}]}}]}'
route 02-search 'GET */search/jql*' "$SEARCH"
echo '[{"number":3,"url":"https://github.com/gusdecool/x/pull/3","headRefName":"BM-5-fix","isDraft":false}]' \
  >"$STUB_DIR/gh-pr-list"
echo '{"headRefName":"BM-5-fix","state":"OPEN","baseRefName":"main"}' >"$STUB_DIR/gh-pr-view"
rm "$STUB_DIR/gh-seq-pr-view"
run list
assert_eq "list exits 0" "0" "$CODE"
assert_eq "list prints one line per QA ticket" "2" "$(grep -c . <<<"$OUT")"
assert_eq "a QA ticket with a ready PR and a passing gate is allowed" "BM-5 3 true" \
  "$(jq -r 'select(.key == "BM-5") | "\(.key) \(.pr) \(.allowed)"' <<<"$OUT")"
assert_eq "a multi-component ticket is listed as blocked with the reason" "false true" \
  "$(jq -r 'select(.key == "BM-6") | "\(.allowed) \(.blocked[0] | contains("exactly one component"))"' <<<"$OUT")"
assert_eq "list never merges" "0" "$(calls 'pr merge')"
echo '[{"number":3,"url":"u","headRefName":"BM-5-fix","isDraft":true}]' >"$STUB_DIR/gh-pr-list"
run list
assert_eq "a draft PR is not a ready PR" "false 0" \
  "$(jq -r 'select(.key == "BM-5") | "\(.allowed) \(.blocked[0] | contains("found 0") | if . then 0 else 1 end)"' <<<"$OUT")"
echo '[{"number":3,"url":"u","headRefName":"BM-5-fix","isDraft":false},
{"number":4,"url":"u","headRefName":"BM-5-again","isDraft":false}]' >"$STUB_DIR/gh-pr-list"
run list
assert_eq "two ready PRs block with the count" "true" \
  "$(jq -r 'select(.key == "BM-5") | .blocked[0] | contains("found 2")' <<<"$OUT")"
echo '[{"number":3,"url":"u","headRefName":"BM-5-fix","isDraft":false}]' >"$STUB_DIR/gh-pr-list"
route 11-approve 'GET */issue/BM-5?fields=customfield_10036' '200|{"fields":{"customfield_10036":null}}'
run list
assert_eq "a gate block shows up in the list" "false" "$(jq -r 'select(.key == "BM-5") | .allowed' <<<"$OUT")"

echo "merge refuses without the owner's phrase"
reset
run merge BM-5 3
assert_eq "no --confirm is a usage error" "2" "$CODE"
run merge BM-5 3 --confirm "yes"
assert_eq "a wrong phrase is refused" "1" "$CODE"
run merge BM-5 3 --confirm "merge BM-6 3"
assert_eq "a phrase for another ticket is refused" "1" "$CODE"
run merge BM-5 x --confirm "merge BM-5 x"
assert_eq "a non-numeric PR is a usage error" "2" "$CODE"
assert_eq "a refused merge makes no gh or Jira call" "0 no" \
  "$(calls 'pr') $([ -e "$STUB_DIR/curl-calls" ] && echo yes || echo no)"

echo "merge"
reset
run merge BM-5 3 --confirm "merge BM-5 3"
assert_eq "a passing gate and green CI merge" "0" "$CODE"
assert_eq "merge prints the merge commit" "true $SHA" "$(jq -r '"\(.merged) \(.sha)"' <<<"$OUT")"
assert_eq "the merge is a squash on the ticket's repo, never --admin" "1 0" \
  "$(calls 'pr merge 3 --repo gusdecool/x --squash') $(calls '--admin')"
reset
route 11-approve 'GET */issue/BM-5?fields=customfield_10036' '200|{"fields":{"customfield_10036":null}}'
run merge BM-5 3 --confirm "merge BM-5 3"
assert_eq "a blocking gate stops the merge and prints the reason" "1 false 0" \
  "$CODE $(jq -r .allowed <<<"$OUT") $(calls 'pr merge')"
reset
route 13-status 'GET */issue/BM-5?fields=status' '200|{"fields":{"status":{"name":"In progress"}}}'
run merge BM-5 3 --confirm "merge BM-5 3"
assert_eq "a ticket not in QA is not merged" "1 0" "$CODE $(calls 'pr merge')"
reset
route 12-comp 'GET */issue/BM-5?fields=components' \
  '200|{"fields":{"components":[{"name":"gusdecool/x"},{"name":"gusdecool/y"}]}}'
run merge BM-5 3 --confirm "merge BM-5 3"
assert_eq "a multi-component ticket stops at the gate" "1 0" "$CODE $(calls 'pr merge')"
reset
echo '{"headRefName":"BM-5-fix","state":"OPEN","baseRefName":"main"}' >"$STUB_DIR/gh-seq-pr-view"
echo '{"isDraft":false,"mergeable":"MERGEABLE","mergeStateStatus":"BEHIND"}' >>"$STUB_DIR/gh-seq-pr-view"
run merge BM-5 3 --confirm "merge BM-5 3"
assert_eq "a PR that is not CLEAN is not merged" "1 0" "$CODE $(calls 'pr merge')"
reset
touch "$STUB_DIR/gh-fail-pr-checks"
run merge BM-5 3 --confirm "merge BM-5 3"
assert_eq "red CI is not merged" "1 0" "$CODE $(calls 'pr merge')"
reset
touch "$STUB_DIR/gh-fail-pr-merge"
run merge BM-5 3 --confirm "merge BM-5 3"
assert_eq "a failing gh pr merge exits 1" "1" "$CODE"

echo "deploy"
reset
echo "[{\"databaseId\":77}]" >"$STUB_DIR/gh-run-list"
route 20-health "GET https://app.test/health" "200|{\"status\":\"ok\",\"version\":\"$SHA\"}"
run deploy gusdecool/x "$SHA" --health-url https://app.test/health
assert_eq "green runs and a matching version are deployed" "0 ok" "$CODE $(jq -r .health <<<"$OUT")"
route 20-health "GET https://app.test/health" '200|{"status":"ok","version":"deadbeefdeadbeef"}'
run deploy gusdecool/x "$SHA" --health-url https://app.test/health
assert_eq "a different live version fails" "1 mismatch" "$CODE $(jq -r .health <<<"$OUT")"
run deploy gusdecool/x "$SHA"
assert_eq "without a health URL the runs alone decide" "0 skipped" "$CODE $(jq -r .health <<<"$OUT")"
touch "$STUB_DIR/gh-fail-run-watch"
run deploy gusdecool/x "$SHA"
assert_eq "a failed run fails the deploy" "1 false" "$CODE $(jq -r .deployed <<<"$OUT")"
rm "$STUB_DIR/gh-fail-run-watch"
echo "[]" >"$STUB_DIR/gh-run-list"
run deploy gusdecool/x "$SHA"
assert_eq "no workflow run exits 3" "3" "$CODE"
run deploy gusdecool/x "not-a-sha"
assert_eq "a bad sha is a usage error" "2" "$CODE"

echo "finish"
reset
echo '{"state":"MERGED","headRefName":"BM-5-fix","url":"https://github.com/gusdecool/x/pull/3"}' >"$STUB_DIR/gh-pr-view"
rm "$STUB_DIR/gh-seq-pr-view"
run finish BM-5 3
assert_eq "a merged PR moves the ticket to Done" "0 1" \
  "$CODE $(grep -c 'POST .*/issue/BM-5/transitions {"transition":{"id":"9"}}' "$STUB_DIR/curl-calls")"
reset
echo '{"state":"OPEN","headRefName":"BM-5-fix","url":"u"}' >"$STUB_DIR/gh-pr-view"
rm "$STUB_DIR/gh-seq-pr-view"
run finish BM-5 3
assert_eq "an unmerged PR does not set Done" "1 0" "$CODE $(grep -c 'transitions' "$STUB_DIR/curl-calls" || true)"

if [ "$FAILS" -eq 0 ]; then echo "All board-merge-qa tests passed"; fi
exit "$FAILS"

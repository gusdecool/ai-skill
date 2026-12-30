#!/usr/bin/env bash
# Tests for board-lib.sh, board-check-ready and board-set-status, with gh and curl replaced by the stubs in tests/stubs.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LIB="$REPO/skills/gd-board-worker/scripts/board-lib.sh"
CHECK="$REPO/skills/gd-board-worker/scripts/board-check-ready"
PICK="$REPO/skills/gd-board-worker/scripts/board-pick-next"
SETSTATUS="$REPO/skills/gd-board-worker/scripts/board-set-status"
PICKPROV="$REPO/skills/gd-board-worker/scripts/pick-provider"
PRECHECK="$REPO/skills/gd-board-worker/scripts/board-precheck"
WATCH="$REPO/skills/gd-board-worker/scripts/board-watch"
FIX="$REPO/tests/fixtures/board"
export BOARD_WORKER_CONFIG="$FIX/config"
GATE="$REPO/skills/gd-board-worker/scripts/board-merge-gate"
DIFF="$REPO/skills/gd-board-worker/scripts/board-check-diff"
APPROVE="$REPO/skills/gd-board-worker/scripts/board-check-merge-approved"
SETUP="$REPO/skills/gd-board-worker/scripts/board-setup"
export STUB_DIR
STUB_DIR="$(mktemp -d)"
export PATH="$REPO/tests/stubs:$PATH"
# A fake Jira config, so the Jira-backed scripts never read the user's real token.
export BOARD_JIRA_CONFIG="$STUB_DIR/jira"
printf "JIRA_SITE='https://x.atlassian.net'\nJIRA_EMAIL='a@b.c'\nJIRA_TOKEN='FAKE-TOKEN-abc'\n" >"$BOARD_JIRA_CONFIG"
export BOARD_PRECHECK_LOG="$STUB_DIR/precheck.log"
FAILS=0

# Removes the stub output directory.
# shellcheck disable=SC2317,SC2329 # invoked by the EXIT trap
cleanup() { rm -rf "$STUB_DIR"; }
trap cleanup EXIT

# Records a failure when two values differ.
assert_eq() {
  if [ "$2" != "$3" ]; then echo "FAIL: $1 (expected '$2', got '$3')"; FAILS=$((FAILS + 1)); else echo "ok: $1"; fi
}

# Clears the curl stub logs and queues the given responses, one "<code>|<json>" per argument.
reset_curl() {
  rm -f "$STUB_DIR"/curl-argv "$STUB_DIR"/curl-stdin "$STUB_DIR"/curl-body "$STUB_DIR"/curl-fail "$STUB_DIR"/curl-calls
  rm -rf "$STUB_DIR/curl-routes"
  : >"$STUB_DIR/curl-responses"
  local r
  for r in "$@"; do printf '%s\n' "$r" >>"$STUB_DIR/curl-responses"; done
}

# Queues the ticket that the curl stub returns for the ticket GET: $1 is the description, $2 the components JSON array.
set_ticket() {
  reset_curl "200|$(jq -cn --arg d "$1" --argjson c "$2" '{fields: {description: $d, components: $c}}')"
}

VALID_COMPONENTS='[{"name":"gusdecool/x"}]'
# Runs board-check-ready on a ticket with the given description (and components, default one valid one), storing
# its stdout in OUT and its exit code in CODE.
run_check() {
  set_ticket "$1" "${2:-$VALID_COMPONENTS}"
  OUT="$(bash "$CHECK" BM-1)"
  CODE=$?
}

# Runs board_owner_allowed in a subshell so the sourced library stays isolated.
# shellcheck disable=SC1090 # $LIB is a runtime path, not followable statically
owner_ok() { (source "$LIB"; board_owner_allowed "$1"); }

echo "Config"
CONF_DIR="$(mktemp -d)"
BOARD_WORKER_CONFIG="$CONF_DIR/none" bash "$CHECK" BM-1 2>"$CONF_DIR/err"
assert_eq "missing config exits 2" "2" "$?"
assert_eq "missing config prints one line naming board-setup" "1" "$(grep -c 'board-setup' "$CONF_DIR/err")"
printf 'BOARD_ALLOWED_OWNERS=acme,bad owner\n' >"$CONF_DIR/bad"
BOARD_WORKER_CONFIG="$CONF_DIR/bad" bash "$CHECK" BM-1 2>"$CONF_DIR/err"
assert_eq "an invalid allowed owner exits 2" "2" "$?"
printf 'BOARD_OWNER=acme\n' >"$CONF_DIR/noallowed"
BOARD_WORKER_CONFIG="$CONF_DIR/noallowed" bash "$CHECK" BM-1 2>"$CONF_DIR/err"
assert_eq "a config without BOARD_ALLOWED_OWNERS exits 2" "2" "$?"
printf 'BOARD_ALLOWED_OWNERS=acme,beta\n' >"$CONF_DIR/acme"
# shellcheck disable=SC1090
assert_eq "config values drive the allow-list" "0 1" \
  "$(BOARD_WORKER_CONFIG="$CONF_DIR/acme" bash -c \
    'source "$1"; board_owner_allowed beta/x; a=$?; board_owner_allowed bungamata/x; echo "$a $?"' _ "$LIB")"
printf 'BOARD_OWNER=old\nBOARD_PROJECT=9\nBOARD_ALLOWED_OWNERS=acme,beta\n' >"$CONF_DIR/old"
assert_eq "old BOARD_OWNER and BOARD_PROJECT lines are ignored" "0 1" \
  "$(BOARD_WORKER_CONFIG="$CONF_DIR/old" bash -c \
    'source "$1"; board_owner_allowed beta/x; a=$?; board_owner_allowed old/x; echo "$a $?"' _ "$LIB")"
# Runs board-setup against a fresh Jira answer; sets OUT (stdout), ERR (stderr) and CODE.
run_setup() {
  OUT="$(BOARD_WORKER_CONFIG="$1" bash "$SETUP" "${@:2}" 2>"$CONF_DIR/err" </dev/null)"; CODE=$?
  ERR="$(cat "$CONF_DIR/err")"
}
reset_curl '200|{"displayName":"Budi A"}'
run_setup "$CONF_DIR/new/config" --allowed acme,beta
assert_eq "board-setup writes only BOARD_ALLOWED_OWNERS" "BOARD_ALLOWED_OWNERS=acme,beta" \
  "$(cat "$CONF_DIR/new/config")"
assert_eq "board-setup reports the Jira user and exits 0" \
  "0 board-setup: wrote $CONF_DIR/new/config; Jira connected as Budi A" "$CODE $OUT"
assert_eq "board-setup never prints the token" "0" "$(grep -c 'FAKE-TOKEN' <<<"$OUT$ERR")"
assert_eq "board-setup asks Jira who am I" "GET https://x.atlassian.net/rest/api/2/myself " \
  "$(cat "$STUB_DIR/curl-calls")"
run_setup "$CONF_DIR/new1" --owner acme --allowed acme
assert_eq "board-setup rejects --owner with exit 2" "2" "$CODE"
assert_eq "board-setup prints a usage line for --owner" "1" "$(grep -c 'usage: board-setup' <<<"$ERR")"
assert_eq "board-setup writes nothing for --owner" "no" "$([ -e "$CONF_DIR/new1" ] && echo yes || echo no)"
run_setup "$CONF_DIR/new1" --project 4 --allowed acme
assert_eq "board-setup rejects --project with exit 2" "2" "$CODE"
run_setup "$CONF_DIR/new2" --allowed 'acme,bad owner'
assert_eq "board-setup rejects a bad owner" "2" "$CODE"
assert_eq "board-setup writes nothing on bad input" "no" "$([ -e "$CONF_DIR/new2" ] && echo yes || echo no)"
OUT="$(BOARD_WORKER_CONFIG="$CONF_DIR/new3" bash "$SETUP" </dev/null 2>&1)"
assert_eq "board-setup without a terminal or flag exits 2" "2" "$?"
OUT="$(BOARD_JIRA_CONFIG="$CONF_DIR/nojira" BOARD_WORKER_CONFIG="$CONF_DIR/new4" bash "$SETUP" --allowed acme 2>&1)"
assert_eq "board-setup with no Jira config exits 2" "2" "$?"
assert_eq "board-setup names the missing Jira config" "1" \
  "$(grep -c 'Jira config missing or invalid at .*nojira' <<<"$OUT")"
assert_eq "board-setup keeps the config when Jira config is missing" "BOARD_ALLOWED_OWNERS=acme" \
  "$(cat "$CONF_DIR/new4")"
printf "JIRA_SITE='http://bad'\nJIRA_EMAIL='a@b.c'\nJIRA_TOKEN='FAKE-TOKEN-abc'\n" >"$CONF_DIR/badjira"
OUT="$(BOARD_JIRA_CONFIG="$CONF_DIR/badjira" BOARD_WORKER_CONFIG="$CONF_DIR/new5" bash "$SETUP" --allowed acme 2>&1)"
assert_eq "board-setup with an invalid Jira config exits 2" "2" "$?"
assert_eq "board-setup does not leak the token for an invalid config" "0" "$(grep -c 'FAKE-TOKEN' <<<"$OUT")"
reset_curl '401|{}'
run_setup "$CONF_DIR/new6" --allowed acme
assert_eq "board-setup reports a Jira error with exit 2" "2" "$CODE"
assert_eq "board-setup keeps the config after a Jira error" "BOARD_ALLOWED_OWNERS=acme" "$(cat "$CONF_DIR/new6")"
assert_eq "board-setup prints the Jira line without the token" "1 0" \
  "$(grep -c 'Jira token rejected' <<<"$ERR") $(grep -c 'FAKE-TOKEN' <<<"$ERR")"
rm -rf "$CONF_DIR"

echo "Merge approval"
FIELDS_OK='[{"id":"description","name":"Description","custom":false},'
FIELDS_OK+='{"id":"customfield_10036","name":"Auto merge","custom":true}]'
# Queues the field list and the ticket's Auto merge value (a JSON value, default null), runs the approval check on
# BM-5; sets OUT and RC.
run_approve() {
  reset_curl "200|${2:-$FIELDS_OK}" "200|$(jq -cn --argjson v "${1:-null}" '{fields: {customfield_10036: $v}}')"
  OUT="$(bash "$APPROVE" BM-5 2>/dev/null)"; RC=$?
}
run_approve '[{"value":"Yes","id":"10036"}]'
assert_eq "a ticked field is approved" "0 true" "$RC $(jq -r .approved <<<"$OUT")"
assert_eq "the approved reason names the field" "the 'Auto merge' field is ticked" "$(jq -r .reason <<<"$OUT")"
run_approve
assert_eq "an absent value is not approved" "1 false" "$RC $(jq -r .approved <<<"$OUT")"
assert_eq "the not approved reason names the field" "the 'Auto merge' field is not ticked" "$(jq -r .reason <<<"$OUT")"
run_approve '[]'
assert_eq "an empty array is not approved" "1" "$RC"
run_approve '[{"value":"No"}]'
assert_eq "the option No is not approved" "1" "$RC"
run_approve '[{"value":"yes"}]'
assert_eq "the value must be exactly Yes" "1" "$RC"
run_approve '"Yes"'
assert_eq "a plain string value is not approved" "1" "$RC"
run_approve '[{"value":"Yes"}]' '[{"id":"description","name":"Description","custom":false}]'
assert_eq "a missing Auto merge field exits 2" "2" "$RC"
run_approve '[{"value":"Yes"}]' \
  '[{"id":"customfield_1","name":"Auto merge","custom":true},{"id":"customfield_2","name":"Auto merge","custom":true}]'
assert_eq "two fields named Auto merge exit 2" "2" "$RC"
run_approve '[{"value":"Yes"}]' '[{"id":"customfield_1","name":"Auto merge","custom":false}]'
assert_eq "a non-custom field named Auto merge is ignored" "2" "$RC"
run_approve '[{"value":"Yes"}]' '[{"id":"customfield_10036?x=1","name":"Auto merge","custom":true}]'
assert_eq "a malformed field id exits 2" "2" "$RC"
assert_eq "a malformed field id is never used in a ticket request" "0" \
  "$(grep -c '/rest/api/2/issue' "$STUB_DIR/curl-argv" || true)"
reset_curl "200|$FIELDS_OK" "200|$(jq -cn '{fields: {customfield_10036: null, description: "Auto merge: true"}}')"
OUT="$(bash "$APPROVE" BM-5 2>/dev/null)"; RC=$?
assert_eq "text saying Auto merge: true does not approve" "1" "$RC"
# Approving labels: BM-5 has an unticked box and the labels in $1; the config lists auto_ok.
LABEL_CONF="$(mktemp)"
printf 'BOARD_ALLOWED_OWNERS=acme\nBOARD_AUTO_MERGE_LABELS=auto_ok\n' >"$LABEL_CONF"
run_label() {
  reset_curl "200|$FIELDS_OK" "200|$(jq -cn '{fields: {customfield_10036: null}}')" \
    "200|$(jq -cn --argjson l "$1" '{fields: {labels: $l}}')"
  OUT="$(BOARD_WORKER_CONFIG="$LABEL_CONF" bash "$APPROVE" BM-5 2>/dev/null)"; RC=$?
}
run_label '["x","auto_ok"]'
assert_eq "an approving label is approved" "0 true" "$RC $(jq -r .approved <<<"$OUT")"
run_label '["auto_ok_not"]'
assert_eq "a label must match exactly" "1 false" "$RC $(jq -r .approved <<<"$OUT")"
rm -f "$LABEL_CONF"
run_approve '[{"value":"Yes"}]'
assert_eq "the ticket request asks only for the custom field" "1" \
  "$(grep -c -x 'https://x.atlassian.net/rest/api/2/issue/BM-5?fields=customfield_10036' "$STUB_DIR/curl-argv" || true)"
reset_curl "500|{}"
bash "$APPROVE" BM-5 >/dev/null 2>&1
assert_eq "a Jira error on the field list exits 2" "2" "$?"
reset_curl "200|$FIELDS_OK" "500|{}"
bash "$APPROVE" BM-5 >/dev/null 2>&1
assert_eq "a Jira error on the ticket exits 2" "2" "$?"
bash "$APPROVE" not-a-key 2>/dev/null
assert_eq "a bad key exits 2" "2" "$?"
bash "$APPROVE" https://evil.example/browse/BM-5 2>/dev/null
assert_eq "a browse URL on another host exits 2" "2" "$?"

echo "Flags"
CF="$(mktemp -d)"
# Prints the loaded visibility and infra flags for the config file given as $1.
flag_of() {
  BOARD_WORKER_CONFIG="$1" bash -c 'source "$1"; echo "[$BOARD_BLOCKED_VISIBILITIES] $BOARD_ALLOW_INFRA_CHANGE"' \
    _ "$LIB"
}
assert_eq "absent flags default to blocking public, no infra" "[public] false" "$(flag_of "$FIX/config")"
printf 'BOARD_ALLOWED_OWNERS=a\nBOARD_BLOCKED_VISIBILITIES=\n' \
  >"$CF/set"
printf 'BOARD_ALLOW_INFRA_CHANGE=true\n' >>"$CF/set"
assert_eq "an empty blocked list and infra true are honoured" "[] true" "$(flag_of "$CF/set")"
printf 'BOARD_ALLOWED_OWNERS=a\nBOARD_ALLOW_INFRA_CHANGE=yes\n' >"$CF/bad"
BOARD_WORKER_CONFIG="$CF/bad" bash "$CHECK" BM-1 2>/dev/null
assert_eq "an invalid flag exits 2" "2" "$?"
rm -rf "$CF"

echo "Visibility"
# shellcheck disable=SC1090 # LIB is a variable path
vis() { (source "$LIB"; board_visibility_blocked gusdecool/x); echo $?; }
echo '{"visibility":"PUBLIC"}' >"$STUB_DIR/gh-repo-view"
assert_eq "a public repo is blocked by default" "0" "$(vis)"
echo '{"visibility":"PRIVATE"}' >"$STUB_DIR/gh-repo-view"
assert_eq "a private repo is allowed" "1" "$(vis)"
touch "$STUB_DIR/gh-fail-repo-view"
assert_eq "an unreadable visibility is reported as 2" "2" "$(vis)"
rm -f "$STUB_DIR/gh-fail-repo-view"

echo "Owner allow-list"
for repo in gusdecool/x bungamata/x; do
  owner_ok "$repo"
  assert_eq "$repo is allowed" "0" "$?"
done
owner_ok acme/x
assert_eq "acme/x is rejected" "1" "$?"

echo "Board items"
# shellcheck disable=SC1090
assert_eq "the GitHub board_items helper is gone" "no" \
  "$(source "$LIB"; declare -F board_items >/dev/null && echo yes || echo no)"

echo "Ready check"
run_check $'## Goal\nShip the board worker.\n\n## Acceptance criteria\n- [ ] Works\n'
assert_eq "ready body prints ready" '{"ready":true,"missing":[]}' "$(jq -c . <<<"$OUT")"
assert_eq "ready body exits 0" "0" "$CODE"
run_check $'h2. Goal\nShip it.\n\nh2. Acceptance criteria\n* Works\n\nh2. Human setup\n* Create the Meta app\n'\
$'\nh2. Open questions\nNone.\n'
assert_eq "a Human setup section keeps a ticket ready" '{"ready":true,"missing":[]}' "$(jq -c . <<<"$OUT")"
run_check $'h2. Human setup\n* Set SSM /x/token\n'
assert_eq "Human setup does not replace Goal and Acceptance criteria" \
  '{"ready":false,"missing":["Goal","Acceptance criteria"]}' "$(jq -c . <<<"$OUT")"

run_check $'## Expected behavior\nIt works.\n'
assert_eq "missing Goal prints missing Goal" '["Goal"]' "$(jq -c .missing <<<"$OUT")"
assert_eq "missing Goal exits 1" "1" "$CODE"

run_check $'## Goal\nX\n'
assert_eq "missing acceptance section is reported" '["Acceptance criteria"]' "$(jq -c .missing <<<"$OUT")"
assert_eq "missing acceptance section exits 1" "1" "$CODE"

run_check $'## goal\r\nDo it.\r\n\r\n### done when\r\n- works\r\n'
assert_eq "CRLF and lowercase headings pass" '{"ready":true,"missing":[]}' "$(jq -c . <<<"$OUT")"
assert_eq "CRLF and lowercase headings exit 0" "0" "$CODE"

run_check $'## Goal\nX\n\n## Done when\nY\n\n## Open questions\nWhich database?\n'
assert_eq "open questions with content fail" '["Open questions"]' "$(jq -c .missing <<<"$OUT")"
assert_eq "open questions with content exit 1" "1" "$CODE"

for placeholder in 'none' 'None.' 'N/A' 'n/a.' '-' '—' '<!-- nothing yet -->'; do
  run_check $'## Goal\nX\n\n## Done when\nY\n\n## Open questions\n'"$placeholder"$'\n'
  assert_eq "open questions placeholder '$placeholder' counts as empty" "0" "$CODE"
done
run_check $'## Goal\nX\n\n## Done when\nY\n\n## Open questions\nnone\nWhich database?\n'
assert_eq "a placeholder next to a real question still fails" '["Open questions"]' "$(jq -c .missing <<<"$OUT")"

run_check $'## Goal:\nX\n\n## Acceptance criteria:\nY\n'
assert_eq "headings with a trailing colon pass" "0" "$CODE"
run_check $'**Goal**\nX\n\n**Acceptance criteria**\nY\n'
assert_eq "bold-only headings pass" "0" "$CODE"
run_check $'**Goal:**\nX\n\n**Done when**\nY\n\n**Open questions**\nWhich database?\n'
assert_eq "a bold Open questions heading with content fails" '["Open questions"]' "$(jq -c .missing <<<"$OUT")"

run_check $'## Goal\nX\n\n## Done when\nY\n\n## Open questions\n\n'
assert_eq "empty open questions pass" '{"ready":true,"missing":[]}' "$(jq -c . <<<"$OUT")"
assert_eq "empty open questions exit 0" "0" "$CODE"

run_check $'h2. Goal\nShip the board worker.\n\nh4. done when\n- works\n'
assert_eq "Jira wiki headings pass at any level" '{"ready":true,"missing":[]}' "$(jq -c . <<<"$OUT")"
assert_eq "Jira wiki headings exit 0" "0" "$CODE"
run_check $'h2. Goal\nX\n\nh2. Done when\nY\n\nh2. Open questions\nWhich database?\n'
assert_eq "Jira wiki open questions with an answer fail" '["Open questions"]' "$(jq -c .missing <<<"$OUT")"
assert_eq "Jira wiki open questions with an answer exit 1" "1" "$CODE"
run_check $'h2. Goal\nX\n\nh2. Done when\nY\n\nh2. Open questions\nnone\n\n## Notes\nWhich database?\n'
assert_eq "a later Markdown heading ends the Jira wiki open questions" '{"ready":true,"missing":[]}' \
  "$(jq -c . <<<"$OUT")"

run_check $'## Goal\nX\n\n## Done when\nY\n' '[]'
assert_eq "zero components fail with Component missing" '["Component"]' "$(jq -c .missing <<<"$OUT")"
assert_eq "zero components exit 1" "1" "$CODE"
run_check $'## Goal\nX\n\n## Done when\nY\n' '[{"name":"gusdecool/x"},{"name":"bungamata/api"}]'
assert_eq "two components fail with Component missing" '["Component"]' "$(jq -c .missing <<<"$OUT")"
run_check $'## Goal\nX\n\n## Done when\nY\n' '[{"name":"bungamata"}]'
assert_eq "a component without an owner fails" '["Component"]' "$(jq -c .missing <<<"$OUT")"
run_check $'## Goal\nX\n\n## Done when\nY\n' '[{"name":"bungamata/bm app"}]'
assert_eq "a component with a space fails" '["Component"]' "$(jq -c .missing <<<"$OUT")"

# Writes a Jira route for the curl stub. Args: route name, a glob matched against "METHOD URL", "<code>|<json>".
# Routes are persistent and the first by name wins, so a "00-" name overrides a default "50-" route.
route() {
  mkdir -p "$STUB_DIR/curl-routes"
  printf '%s\n%s\n' "$2" "$3" >"$STUB_DIR/curl-routes/$1"
}

READY_DESC=$'## Goal\nX\n\n## Done when\nY\n'
# Replaces the Todo tickets of the fake Jira board. Each argument is "KEY|Priority|component|links", the last three may
# be empty. links is a comma list of "BLOCKER:Status" (a Blocks link where the ticket is blocked), "rel:KEY:Status" (a
# Relates link) or "out:KEY:Status" (a Blocks link where the ticket is the blocker). Every ticket also gets a
# ready-check route (a ready description) with its component.
set_todos() {
  local spec key prio comp links issues="[]" link a b c
  for spec in "$@"; do
    IFS='|' read -r key prio comp links <<<"$spec"
    local il="[]"
    while IFS= read -r link; do
      [ -n "$link" ] || continue
      IFS=: read -r a b c <<<"$link"
      case "$a" in
        rel) il="$(jq -c --arg k "$b" --arg s "$c" '. + [{type: {name: "Relates"},
          inwardIssue: {key: $k, fields: {status: {name: $s}}}}]' <<<"$il")" ;;
        out) il="$(jq -c --arg k "$b" --arg s "$c" '. + [{type: {name: "Blocks"},
          outwardIssue: {key: $k, fields: {status: {name: $s}}}}]' <<<"$il")" ;;
        *) il="$(jq -c --arg k "$a" --arg s "$b" '. + [{type: {name: "Blocks"},
          inwardIssue: {key: $k, fields: {status: {name: $s}}}}]' <<<"$il")" ;;
      esac
    done < <(tr ',' '\n' <<<"$links")
    issues="$(jq -c --arg k "$key" --arg p "$prio" --arg c "$comp" --argjson il "$il" \
      '. + [{key: $k, fields: {priority: (if $p == "" then null else {name: $p} end),
        components: (if $c == "" then [] else [{name: $c}] end), issuelinks: $il}}]' <<<"$issues")"
    route "50-ready-$key" "GET */rest/api/2/issue/$key\\?fields=description,components" \
      "200|$(jq -cn --arg d "$READY_DESC" --arg c "$comp" \
        '{fields: {description: $d, components: (if $c == "" then [] else [{name: $c}] end)}}')"
  done
  route "50-search-todo" 'GET *status%20%3D%20%22Todo%22*' \
    "200|$(jq -cn --argjson i "$issues" '{issues: $i, isLast: true}')"
}

# Resets the stub state and loads the fake Jira board; every ticket is ready unless a test says otherwise.
reset_board() {
  rm -f "$STUB_DIR"/gh-* "$STUB_DIR/calls.log" "$STUB_DIR"/curl-argv "$STUB_DIR"/curl-calls "$STUB_DIR"/curl-body
  rm -rf "$STUB_DIR/curl-routes"
  : >"$STUB_DIR/curl-responses"
  echo '{"visibility":"PRIVATE"}' >"$STUB_DIR/gh-repo-view"
  route 50-transitions-get 'GET */transitions' \
    '200|{"transitions":[{"id":"41","name":"Park","to":{"name":"HITL"}}]}'
  route 50-transitions-post 'POST */transitions' '204|'
  route 50-label 'PUT */rest/api/2/issue/*' '204|'
  route 50-comment 'POST */comment' '201|{}'
  set_todos "BM-10|Low|gusdecool/x" "BM-11|High|gusdecool/x" "BM-12|Highest|gusdecool/x" \
    "BM-13|Medium|acme/y" "BM-14||gusdecool/x"
}

# Makes a ticket unready by giving it an empty description (and a valid component).
make_unready() {
  route "00-ready-$1" "GET */rest/api/2/issue/$1\\?fields=description,components" \
    '200|{"fields":{"description":"","components":[{"name":"gusdecool/x"}]}}'
}

# Prints the mutating Jira steps taken on a ticket, in order, as "move comment".
mutations() {
  awk -v k="$1" '$1 != "GET" && $2 ~ ("/issue/" k "(/|$)") {
    w = ($2 ~ /transitions$/) ? "move" : ($2 ~ /comment$/) ? "comment" : "label"
    printf "%s%s", (n++ ? " " : ""), w } END { print "" }' "$STUB_DIR/curl-calls"
}
# Counts every mutating Jira call (POST or PUT) of the last run.
mutation_count() { grep -c -E '^(POST|PUT) ' "$STUB_DIR/curl-calls" || true; }
# Counts the Jira calls of the last run that mention the given text.
jira_mentions() { grep -c -F -- "$1" "$STUB_DIR/curl-calls" || true; }
# Prints the body of the last POST to a ticket's comment endpoint.
comment_of() { grep "^POST .*/issue/$1/comment " "$STUB_DIR/curl-calls" | tail -n 1 | cut -d' ' -f3-; }

# Runs board-pick-next, storing stdout in OUT, stderr in ERR and the exit code in CODE.
run_pick() {
  rm -f "$STUB_DIR/curl-calls"
  OUT="$(bash "$PICK" "$@" 2>"$STUB_DIR/pick-err")"
  CODE=$?
  ERR="$(cat "$STUB_DIR/pick-err")"
}

echo "Pick next"
reset_board
run_pick
assert_eq "Highest priority wins" "BM-12" "$(jq -r .key <<<"$OUT")"
assert_eq "pick prints repo, key and browse url" \
  '{"repo":"gusdecool/x","key":"BM-12","url":"https://x.atlassian.net/browse/BM-12"}' "$(jq -c . <<<"$OUT")"
assert_eq "pick exits 0" "0" "$CODE"
assert_eq "pick lists the Todo tickets of the project" "1" \
  "$(grep -c 'search/jql?jql=project%20%3D%20BM%20AND%20status%20%3D%20%22Todo%22&fields=' "$STUB_DIR/curl-calls")"
assert_eq "a foreign-owner ticket is never checked" "00" \
  "$(grep -c 'acme/y' "$STUB_DIR/calls.log" || true)$(jira_mentions BM-13)"
assert_eq "a ready pick changes nothing" "0" "$(mutation_count)"

# Picks until the list is empty and prints the keys in pick order; ready tickets are removed one by one.
pick_order() {
  local specs=("$@") remaining order="" key spec
  while [ "${#specs[@]}" -gt 0 ]; do
    set_todos "${specs[@]}"
    run_pick
    [ "$CODE" -eq 0 ] || break
    key="$(jq -r .key <<<"$OUT")"
    order="$order $key"
    remaining=()
    for spec in "${specs[@]}"; do
      if [ "${spec%%|*}" != "$key" ]; then remaining+=("$spec"); fi
    done
    specs=("${remaining[@]+"${remaining[@]}"}")
  done
  printf '%s' "${order# }"
}
reset_board
assert_eq "priority order is Highest, High, Medium, Low, Lowest, none" "BM-6 BM-5 BM-4 BM-3 BM-2 BM-1" \
  "$(pick_order "BM-1||gusdecool/x" "BM-2|Lowest|gusdecool/x" "BM-3|Low|gusdecool/x" "BM-4|Medium|gusdecool/x" \
    "BM-5|High|gusdecool/x" "BM-6|Highest|gusdecool/x")"
reset_board
set_todos "BM-14||gusdecool/x"
run_pick
assert_eq "a ticket with no priority is still picked" "BM-14" "$(jq -r .key <<<"$OUT")"
set_todos "BM-14||gusdecool/x" "BM-30|Low|gusdecool/x"
run_pick
assert_eq "a ticket with a priority beats one with none" "BM-30" "$(jq -r .key <<<"$OUT")"
set_todos "BM-10|High|gusdecool/x" "BM-9|High|gusdecool/x"
run_pick
assert_eq "equal priority: BM-9 comes before BM-10 (numeric key order)" "BM-9" "$(jq -r .key <<<"$OUT")"
set_todos "BM-100|Medium|gusdecool/x" "BM-20|Medium|gusdecool/x"
run_pick
assert_eq "equal priority: the lower key number wins, not the text order" "BM-20" "$(jq -r .key <<<"$OUT")"

reset_board
make_unready BM-12
run_pick
assert_eq "an unready ticket is skipped for the next one" "BM-11" "$(jq -r .key <<<"$OUT")"
assert_eq "an unready ticket gets a comment naming the gap" "1" \
  "$(comment_of BM-12 | grep -c -F 'Missing: Goal, Acceptance criteria. Moved to HITL.')"
assert_eq "an unready ticket gets no label" "0" \
  "$(grep -c '^PUT https://x.atlassian.net/rest/api/2/issue/BM-12 {"update":{"labels"' "$STUB_DIR/curl-calls")"
assert_eq "an unready ticket moves to HITL" "1" \
  "$(grep -c '^POST .*/issue/BM-12/transitions {"transition":{"id":"41"}}$' "$STUB_DIR/curl-calls")"
assert_eq "parking moves, then comments" "move comment" "$(mutations BM-12)"

reset_board
set_todos "BM-13|Medium|acme/y"
run_pick
assert_eq "only a foreign-owner ticket: no qualifying ticket exits 1" "1" "$CODE"
assert_eq "a foreign-owner ticket is ignored untouched" "00" "$(mutation_count)$(jira_mentions BM-13)"

reset_board
set_todos "BM-20|Highest|" "BM-21|Low|gusdecool/x"
run_pick
assert_eq "an unknown-repo ticket is parked and the next one is picked" "BM-21" "$(jq -r .key <<<"$OUT")"
assert_eq "an unknown-repo ticket is parked with Component missing" "1" \
  "$(comment_of BM-20 | grep -c 'Missing: Component. Moved to HITL.')"
assert_eq "an unknown-repo ticket parks in order" "move comment" "$(mutations BM-20)"
assert_eq "an unknown-repo ticket is not looked up for visibility (only BM-21 is)" "1" \
  "$(grep -c 'repo view' "$STUB_DIR/calls.log" || true)"
set_todos "BM-22|High|bungamata"
run_pick
assert_eq "a component without an owner counts as unknown and is parked" "move comment" "$(mutations BM-22)"

reset_board
make_unready BM-12
route 00-comment-fail 'POST */comment' '500|{}'
run_pick
assert_eq "a failing comment while parking exits 2" "2" "$CODE"
assert_eq "a failing park prints cannot park" "1" "$(grep -c 'cannot park BM-12' <<<"$ERR")"

reset_board
make_unready BM-12
route 00-move-fail 'POST */transitions' '400|{"errorMessages":["Transition is not valid"]}'
run_pick
assert_eq "a failed move exits 2" "2" "$CODE"
assert_eq "a failed move posts no comment" "move" "$(mutations BM-12)"
assert_eq "a failed move never repeats a comment" "0" "$(jira_mentions BM-12/comment)"

reset_board
route 00-search-fail 'GET *search/jql*' '401|{}'
run_pick
assert_eq "a Jira error while listing exits 2" "2" "$CODE"
reset_board
route 00-ready-BM-12 'GET */rest/api/2/issue/BM-12\?fields=description,components' '500|{}'
run_pick
assert_eq "an unreadable ticket is skipped" "BM-11" "$(jq -r .key <<<"$OUT")"
assert_eq "an unreadable ticket is named on stderr" "1" "$(grep -c 'skipping BM-12, cannot read it' <<<"$ERR")"
assert_eq "an unreadable ticket is left alone" "" "$(mutations BM-12)"

echo "Pick next with dependencies"
X=gusdecool/x
reset_board
set_todos "BM-20|Highest|$X|BM-21:Todo" "BM-21|Low|$X"
run_pick
assert_eq "a Todo blocker is picked before its dependent" "BM-21" "$(jq -r .key <<<"$OUT")"
assert_eq "picking the blocker changes nothing" "0" "$(mutation_count)"
set_todos "BM-30|Highest|$X|BM-31:Todo" "BM-31|High|$X|BM-32:Todo" "BM-32|Low|$X"
run_pick
assert_eq "a chain of Todo blockers is walked to the first one" "BM-32" "$(jq -r .key <<<"$OUT")"
set_todos "BM-60|Highest|$X|BM-62:Done"
run_pick
assert_eq "a blocker in Done does not block" "BM-60" "$(jq -r .key <<<"$OUT")"
set_todos "BM-60|Highest|$X|BM-61:QA,BM-62:Done" "BM-63|Low|$X"
run_pick
assert_eq "a blocker in QA is unfinished: the dependent waits and the next ticket is picked" "BM-63" \
  "$(jq -r .key <<<"$OUT")"
assert_eq "a dependent waiting on a QA blocker is not moved or commented" "" "$(mutations BM-60)"
set_todos "BM-90|Highest|$X|rel:BM-91:Backlog,out:BM-92:Backlog"
run_pick
assert_eq "a Relates link and a Blocks link from the other side are ignored" "BM-90" "$(jq -r .key <<<"$OUT")"

reset_board
set_todos "BM-40|Highest|$X|BM-41:In progress" "BM-42|Low|$X"
run_pick
assert_eq "a dependent of an In progress ticket is skipped for the next one" "BM-42" "$(jq -r .key <<<"$OUT")"
assert_eq "an In progress blocker leaves the dependent untouched" "" "$(mutations BM-40)"

reset_board
set_todos "BM-50|Highest|$X|BM-51:Backlog" "BM-52|Low|$X"
run_pick
assert_eq "a dependent of a Backlog ticket is skipped for the next one" "BM-52" "$(jq -r .key <<<"$OUT")"
assert_eq "a dependent of a Backlog ticket is parked: move, then comment" "move comment" "$(mutations BM-50)"
assert_eq "the comment names the blocker and its status" "1" \
  "$(comment_of BM-50 | grep -c -F 'Blocked by BM-51 (Backlog)')"
assert_eq "the comment says the ticket moved to HITL" "1" "$(comment_of BM-50 | grep -c -F 'Moved to HITL.')"
set_todos "BM-50|Highest|$X|BM-51:HITL,BM-53:Todo" "BM-53|Low|$X"
run_pick
assert_eq "a HITL blocker parks the dependent even when another blocker is Todo" "1" \
  "$(comment_of BM-50 | grep -c -F 'BM-51 (HITL)')"
run_pick --dry-run
assert_eq "dry-run skips a blocked ticket without changing anything" "BM-53 0" \
  "$(jq -r .key <<<"$OUT") $(mutation_count)"

reset_board
set_todos "BM-70|Highest|$X|BM-71:Todo" "BM-71|High|$X|BM-70:Todo" "BM-72|Low|$X"
run_pick
assert_eq "a dependency cycle is skipped for the next ticket" "BM-72" "$(jq -r .key <<<"$OUT")"
assert_eq "both tickets of a cycle are parked once" "move comment|move comment" \
  "$(mutations BM-70)|$(mutations BM-71)"
assert_eq "the cycle comment shows the cycle" "1" "$(comment_of BM-70 | grep -c -F 'cycle: BM-70 -> BM-71 -> BM-70')"

reset_board
set_todos "BM-80|Highest|$X|BM-81:Todo" "BM-81|High|acme/y" "BM-82|Low|$X"
run_pick
assert_eq "a Todo blocker of a not-allowed owner parks the dependent" "BM-82 move-comment" \
  "$(jq -r .key <<<"$OUT") $(mutations BM-80 | tr ' ' '-')"
assert_eq "the not-allowed blocker is left untouched" "" "$(mutations BM-81)"

reset_board
set_todos "BM-100|Highest|$X|BM-101:Todo" "BM-101|High|$X" "BM-102|Low|$X"
make_unready BM-101
run_pick
assert_eq "an unready blocker is parked and then its dependent is parked once" \
  "BM-102|move comment|move comment" "$(jq -r .key <<<"$OUT")|$(mutations BM-101)|$(mutations BM-100)"
assert_eq "the dependent's comment names the parked blocker" "1" "$(comment_of BM-100 | grep -c -F 'BM-101 (HITL)')"

echo "Set status"
TRANSITIONS='{"transitions":[{"id":"11","name":"Start","to":{"name":"In progress"}},'
TRANSITIONS+='{"id":"31","name":"Finish","to":{"name":"Done"}}]}'
reset_curl "200|$TRANSITIONS" '204|'
OUT="$(bash "$SETSTATUS" https://x.atlassian.net/browse/BM-1 Done 2>"$STUB_DIR/err")"; CODE=$?
assert_eq "set-status exits 0 when the transition posts" "0" "$CODE"
assert_eq "set-status prints nothing on success" "" "$OUT"
assert_eq "set-status posts the matching transition id" '{"transition":{"id":"31"}}' \
  "$(jq -c . "$STUB_DIR/curl-body")"
assert_eq "set-status sends a POST after the GET" "1" "$(grep -c -x 'POST' "$STUB_DIR/curl-argv")"
assert_eq "set-status reads and posts the transitions of the browse URL's key" "2" \
  "$(grep -c -x 'https://x.atlassian.net/rest/api/2/issue/BM-1/transitions' "$STUB_DIR/curl-argv")"
reset_curl "200|$TRANSITIONS" '204|'
bash "$SETSTATUS" BM-1 "In progress" 2>/dev/null
assert_eq "set-status finds a status with a space" "0" "$?"
assert_eq "set-status posts the In progress transition id" '{"transition":{"id":"11"}}' \
  "$(jq -c . "$STUB_DIR/curl-body")"
reset_curl
bash "$SETSTATUS" BM-1 Doing 2>"$STUB_DIR/err"
assert_eq "set-status rejects an unknown status with 2" "2" "$?"
assert_eq "set-status prints one line for an unknown status" "board-set-status: unknown status 'Doing'" \
  "$(cat "$STUB_DIR/err")"
assert_eq "set-status never calls curl on an unknown status" "no" \
  "$([ -e "$STUB_DIR/curl-argv" ] && echo yes || echo no)"
reset_curl "200|{\"transitions\":[{\"id\":\"4\",\"name\":\"Cancelled\",\"to\":{\"name\":\"Cancelled\"}}]}" '204|'
bash "$SETSTATUS" BM-1 Cancelled 2>/dev/null
assert_eq "set-status accepts Cancelled" "0" "$?"
assert_eq "set-status posts the Cancelled transition id" '{"transition":{"id":"4"}}' \
  "$(jq -c . "$STUB_DIR/curl-body")"
bash "$SETSTATUS" BM-1 "done" 2>/dev/null
assert_eq "set-status status match is case-sensitive" "2" "$?"
bash "$SETSTATUS" not-a-key Done 2>/dev/null
assert_eq "set-status rejects a bad ticket key with 2" "2" "$?"
assert_eq "set-status never calls curl for a bad key" "no" "$([ -e "$STUB_DIR/curl-argv" ] && echo yes || echo no)"
reset_curl "200|{\"transitions\":[{\"id\":\"11\",\"name\":\"Start\",\"to\":{\"name\":\"In progress\"}}]}"
bash "$SETSTATUS" BM-1 QA 2>"$STUB_DIR/err"
assert_eq "set-status with no matching transition exits 2" "2" "$?"
assert_eq "set-status with no matching transition prints one line" \
  "board-set-status: no transition to 'QA' from the current status" "$(cat "$STUB_DIR/err")"
assert_eq "set-status with no matching transition posts nothing" "0" \
  "$(grep -c -x 'POST' "$STUB_DIR/curl-argv" || true)"
assert_eq "set-status with no matching transition makes only the GET" "1" \
  "$(grep -c '^https://' "$STUB_DIR/curl-argv")"
reset_curl "200|$TRANSITIONS" '400|{"errorMessages":["Transition is not valid"]}'
bash "$SETSTATUS" BM-1 Done 2>"$STUB_DIR/err"
assert_eq "a Jira error on the POST exits 2" "2" "$?"
assert_eq "a Jira error on the POST prints the Jira line only" \
  "gd-board-worker: Jira HTTP 400: Transition is not valid" "$(cat "$STUB_DIR/err")"
reset_curl '404|{"errorMessages":["Issue does not exist or you do not have permission to see it."]}'
bash "$SETSTATUS" BM-999 Done 2>"$STUB_DIR/err"
assert_eq "an unknown ticket exits 2 on the Jira 404" "2" "$?"
JIRA404="gd-board-worker: Jira HTTP 404: Issue does not exist or you do not have permission to see it."
assert_eq "an unknown ticket prints the Jira line only" "$JIRA404" "$(cat "$STUB_DIR/err")"

echo "Pick provider"
cat >"$STUB_DIR/orca" <<'STUB'
#!/usr/bin/env bash
# Test stub for orca: prints the fixture named by $ACCOUNTS_FIXTURE for "account list --json".
cat "$ACCOUNTS_FIXTURE"
STUB
chmod +x "$STUB_DIR/orca"
cat >"$STUB_DIR/provider-models.md" <<'TABLE'
# Fixture

| Provider | Low | Mid | High | Ultra |
|---|---|---|---|---|
| Claude | Haiku 5.5 | Sonnet 5.5 | Opus 5.5 | Fable 5.2 |
| Codex | Luna, Terra | Sol | none | Astra |
| Gemini | 3.5 Flash-Lite, 3.6 Flash | 3.8 Flash | none | none |
| DeepSeek | V4.1 Flash | V4 Pro | none | none |
| Kimi | K2.6 | K2.7 Code | none | none |

## Providers

| Quota provider | Agent CLI | Table rows |
|---|---|---|
| claude | claude | Claude |
| codex | codex | Codex |
| antigravity | antigravity | Gemini |
| opencodeGo | opencode | DeepSeek, Kimi |

## Launch IDs

| Provider | Model | Launch id |
|---|---|---|
| Claude | Haiku 5.5 | `claude-haiku-5-5` |
| Claude | Sonnet 5.5 | `claude-sonnet-5-5` |
| Claude | Opus 5.5 | `claude-opus-5-5` |
| Claude | Fable 5.2 | `claude-fable-5-2` |
| Codex | Luna | `gpt-6-luna` |
| Codex | Terra | `gpt-6.1-terra` |
| Codex | Sol | `gpt-6.1-sol` |
| Codex | Astra | `gpt-6-astra` |
| Gemini | 3.5 Flash-Lite | none |
| Gemini | 3.6 Flash | none |
| Gemini | 3.8 Flash | `gemini-3.8-flash-medium` |
| DeepSeek | V4.1 Flash | `opencode-go/deepseek-v4.1-flash` |
| DeepSeek | V4 Pro | `opencode-go/deepseek-v4-pro` |
| Kimi | K2.6 | none |
| Kimi | K2.7 Code | `opencode-go/kimi-k2.7-code` |
TABLE

# Runs pick-provider against a fixture at the fixed clock, storing stdout in OUT and the exit code in CODE.
run_provider() {
  ACCOUNTS_FIXTURE="$1" CLAUDECODE="${CLAUDECODE-1}" ORCA_BIN="$STUB_DIR/orca" \
    MODELS_FILE="${MODELS_FILE:-$STUB_DIR/provider-models.md}" \
    NOW_MS=1000000000000 bash "$PICKPROV" "${@:2}" 2>/dev/null
}
# Writes a modified copy of the accounts fixture, built from a jq filter, to $STUB_DIR/accounts.json.
tweak_accounts() { jq "$1" "$FIX/accounts.json" >"$STUB_DIR/accounts.json"; }

OUT="$(run_provider "$FIX/accounts.json")"
CODE=$?
assert_eq "worked example picks codex" \
  '{"provider":"codex","model":"gpt-6.1-sol","tier":"Mid"}' "$(jq -c . <<<"$OUT")"
assert_eq "worked example exits 0" "0" "$CODE"

tweak_accounts '.result.rateLimits.claude.weekly.usedPercent = 10 | .result.rateLimits.claude.session.usedPercent = 5
  | .result.rateLimits.codex.status = "error"'
OUT="$(run_provider "$STUB_DIR/accounts.json")"
assert_eq "provider with status not ok is skipped" "claude" "$(jq -r .provider <<<"$OUT")"
assert_eq "claude gets its model" "claude-sonnet-5-5" "$(jq -r .model <<<"$OUT")"

tweak_accounts '.result.rateLimits.claude.weekly.usedPercent = 76 | .result.rateLimits.codex.status = "error"'
OUT="$(run_provider "$STUB_DIR/accounts.json")"
assert_eq "claude over its reserved weekly cutoff is skipped" "antigravity" "$(jq -r .provider <<<"$OUT")"
assert_eq "antigravity gets its model" "gemini-3.8-flash-medium" "$(jq -r .model <<<"$OUT")"

tweak_accounts '.result.rateLimits.claude.weekly.usedPercent = 10 | .result.rateLimits.codex.session.usedPercent = 90
  | .result.rateLimits.antigravity.weekly.usedPercent = 95'
OUT="$(run_provider "$STUB_DIR/accounts.json")"
assert_eq "others are skipped at 90 session or 95 weekly" "claude" "$(jq -r .provider <<<"$OUT")"

tweak_accounts '.result.rateLimits.claude.session.usedPercent = 80 | .result.rateLimits.codex.session.usedPercent = 90
  | .result.rateLimits.antigravity.weekly.usedPercent = 95'
OUT="$(run_provider "$STUB_DIR/accounts.json")"
CODE=$?
assert_eq "all over cutoff exits 1" "1" "$CODE"
assert_eq "all over cutoff reports the earliest reset" \
  '{"error":"all providers over cutoff","earliestResetsAt":1000012600000}' "$(jq -c . <<<"$OUT")"

tweak_accounts '.result.rateLimits.claude.weekly.usedPercent = 10 | .result.rateLimits.claude.session.usedPercent = 5
  | .result.rateLimits.codex = .result.rateLimits.claude | .result.rateLimits.antigravity.status = "error"'
OUT="$(run_provider "$STUB_DIR/accounts.json")"
assert_eq "a tie goes to claude" "claude" "$(jq -r .provider <<<"$OUT")"

tweak_accounts '.result.rateLimits.claude.session = null | .result.rateLimits.claude.weekly = null'
OUT="$(run_provider "$STUB_DIR/accounts.json")"
assert_eq "a provider with no windows is not eligible" "codex" "$(jq -r .provider <<<"$OUT")"

tweak_accounts '.result.rateLimits.claude.weekly.usedPercent = 74.9 | .result.rateLimits.claude.session.usedPercent = 70
  | .result.rateLimits.codex.session.usedPercent = 1'
OUT="$(run_provider "$STUB_DIR/accounts.json")"
assert_eq "without the flag codex can win" "codex" "$(jq -r .provider <<<"$OUT")"
OUT="$(run_provider "$STUB_DIR/accounts.json" --orchestrator)"
assert_eq "--orchestrator makes the same load-balanced pick as the default" \
  "$(run_provider "$STUB_DIR/accounts.json" | jq -c .)" "$(jq -c . <<<"$OUT")"
OUT="$(run_provider "$STUB_DIR/accounts.json" --pause-check)"
CODE=$?
assert_eq "--pause-check picks claude even when codex scores higher" "claude 0" "$(jq -r .provider <<<"$OUT") $CODE"

tweak_accounts '.result.rateLimits.claude.weekly.usedPercent = 77 | .result.rateLimits.claude.session.usedPercent = 85'
OUT="$(run_provider "$STUB_DIR/accounts.json" --pause-check)"
CODE=$?
assert_eq "--pause-check allows claude over the reserved cutoffs" "claude 0" "$(jq -r .provider <<<"$OUT") $CODE"
OUT="$(run_provider "$STUB_DIR/accounts.json")"
assert_eq "without the flag claude over the reserved cutoffs is not a worker" "codex" "$(jq -r .provider <<<"$OUT")"

tweak_accounts '.result.rateLimits.claude.weekly.usedPercent = 90 | .result.rateLimits.claude.session.usedPercent = 10
  | .result.rateLimits.codex.session.usedPercent = 1'
OUT="$(run_provider "$STUB_DIR/accounts.json" --pause-check)"
CODE=$?
assert_eq "--pause-check exits 1 when claude reaches 90 weekly" "1" "$CODE"
assert_eq "--pause-check names the error" "1" "$(jq -r 'has("error") | if . then 1 else 0 end' <<<"$OUT")"

tweak_accounts '.result.rateLimits.codex.weekly.usedPercent = 60 | .result.rateLimits.claude.weekly.usedPercent = 10
  | .result.rateLimits.claude.session.usedPercent = 5 | .result.rateLimits.antigravity.status = "error"'
OUT="$(run_provider "$STUB_DIR/accounts.json" --reserved claude)"
assert_eq "--reserved claude keeps claude eligible under its cutoff" "claude" "$(jq -r .provider <<<"$OUT")"
OUT="$(run_provider "$STUB_DIR/accounts.json" --reserved codex)"
assert_eq "--reserved codex puts the reserved cutoff on codex, so it is skipped over 50" "claude" \
  "$(jq -r .provider <<<"$OUT")"
OUT="$(run_provider "$STUB_DIR/accounts.json" --reserved gemini)"
CODE=$?
assert_eq "--reserved with an unknown provider exits 2" "2" "$CODE"
OUT="$(CLAUDECODE='' run_provider "$STUB_DIR/accounts.json")"
CODE=$?
assert_eq "no flag and no detectable agent exits 2" "2" "$CODE"

OPENCODE='{"provider":"opencode-go","status":"ok",
  "session":{"usedPercent":0,"windowMinutes":300,"resetsAt":1000010000000},
  "weekly":{"usedPercent":0,"windowMinutes":10080,"resetsAt":1000500000000},
  "monthly":{"usedPercent":0,"windowMinutes":43200,"resetsAt":1002000000000}}'
tweak_accounts ".result.rateLimits.opencodeGo = $OPENCODE | .result.rateLimits.claude.status = \"error\"
  | .result.rateLimits.codex.status = \"error\"
  | .result.rateLimits.antigravity.status = \"error\""
OUT="$(run_provider "$STUB_DIR/accounts.json")"
assert_eq "opencode go can be picked with its DeepSeek model" \
  '{"provider":"opencode","model":"opencode-go/deepseek-v4-pro","tier":"Mid"}' "$(jq -c . <<<"$OUT")"

tweak_accounts ".result.rateLimits.opencodeGo = $OPENCODE | .result.rateLimits.opencodeGo.monthly.usedPercent = 95
  | .result.rateLimits.claude.status = \"error\" | .result.rateLimits.codex.status = \"error\"
  | .result.rateLimits.antigravity.status = \"error\""
OUT="$(run_provider "$STUB_DIR/accounts.json")"
CODE=$?
assert_eq "opencode go over its monthly cutoff is skipped" "1" "$CODE"

sed 's/| Opus 5.5 | Fable 5.2 |/| none | none |/' "$STUB_DIR/provider-models.md" >"$STUB_DIR/models.md"
OUT="$(MODELS_FILE="$STUB_DIR/models.md" run_provider "$FIX/accounts.json" --tier High)"
CODE=$?
assert_eq "High with no model still needs approval" "2" "$CODE"
ERR="$(MODELS_FILE="$STUB_DIR/models.md" ACCOUNTS_FIXTURE="$FIX/accounts.json" ORCA_BIN="$STUB_DIR/orca" \
  NOW_MS=1000000000000 bash "$PICKPROV" --tier High 2>&1 >/dev/null)"
assert_eq "the refusal names tier and required approval" "1" \
  "$(grep -c "High needs the user's OK" <<<"$ERR" | grep -q '^1$' && echo 1 || echo 0)"
awk -F '|' 'BEGIN { OFS = "|" }
  /^\| Provider \| Low / { tiers = 1; print; next }
  /^#/ { tiers = 0 }
  tiers && $2 ~ /^ (Claude|Codex|Gemini|DeepSeek|Kimi) $/ { $3 = " none " }
  { print }' "$STUB_DIR/provider-models.md" >"$STUB_DIR/no-low.md"
OUT="$(MODELS_FILE="$STUB_DIR/no-low.md" run_provider "$FIX/accounts.json" --tier Low)"
CODE=$?
assert_eq "a tier no provider has exits 1" "1" "$CODE"
assert_eq "no Low model reports the tier error" '{"error":"no provider has a Low model"}' "$(jq -c . <<<"$OUT")"
OUT="$(MODELS_FILE="$STUB_DIR/models.md" run_provider "$FIX/accounts.json" --tier Mid)"
CODE=$?
assert_eq "tier Mid still works with the table" "codex Mid 0" "$(jq -r '.provider + " " + .tier' <<<"$OUT") $CODE"
OUT="$(MODELS_FILE="$STUB_DIR/models.md" run_provider "$FIX/accounts.json" --tier workhorse)"
CODE=$?
assert_eq "an old tier name is refused" "2" "$CODE"
sed -i.bak 's/| none | none |$/| Opus 5.5 | none |/;' "$STUB_DIR/models.md"
OUT="$(MODELS_FILE="$STUB_DIR/models.md" run_provider "$FIX/accounts.json" --tier High)"
CODE=$?
assert_eq "a tier with no known model id exits 2" "2" "$CODE"

# With ORCA_BIN unset and no orca on PATH (the Orca scheduler's case), pick-provider uses the fallback binary.
NOORCA="$STUB_DIR/noorca-bin"
mkdir -p "$NOORCA"
for tool in bash jq date dirname cat awk; do ln -sf "$(command -v "$tool")" "$NOORCA/$tool"; done
OUT="$(env -u ORCA_BIN PATH="$NOORCA" ORCA_FALLBACK_BIN="$STUB_DIR/orca" ACCOUNTS_FIXTURE="$FIX/accounts.json" \
  MODELS_FILE="${MODELS_FILE:-$STUB_DIR/provider-models.md}" NOW_MS=1000000000000 \
  "$(command -v bash)" "$PICKPROV" 2>/dev/null)"
CODE=$?
assert_eq "no orca on PATH uses the fallback binary" "codex 0" "$(jq -r .provider <<<"$OUT") $CODE"

echo "Board watch"
W="$STUB_DIR/w"
mkdir -p "$W"
cat >"$STUB_DIR/watch-orca" <<'STUB'
#!/usr/bin/env bash
# Test stub for orca: worker-show and worker-read answer from $WATCH_DIR, account list from $ACCOUNTS_FIXTURE.
case "$1 $2" in
  "orchestration worker-show") cat "$WATCH_DIR/show-$4.json" ;;
  "orchestration worker-read") cat "$WATCH_DIR/read-$4.json" ;;
  "account list") cat "$ACCOUNTS_FIXTURE" ;;
  *) exit 1 ;;
esac
STUB
chmod +x "$STUB_DIR/watch-orca"

# Writes the worker-show and worker-read answers for one dispatch. Args: id, stage, waitingOnHuman (json), tail text.
watch_worker() {
  jq -n --arg id "$1" --arg stage "$2" --argjson wait "$3" \
    '{ok:true,result:{dispatchId:$id,state:"running",stage:$stage,waitingOnHuman:$wait}}' >"$W/show-$1.json"
  jq -n --arg t "$4" '{ok:true,result:{terminal:{tail:($t | split("\n"))}}}' >"$W/read-$1.json"
}
# Runs board-watch with the stub orca and no waiting, storing stdout in OUT and the exit code in CODE.
# POLLS (default 1) and SILENT (default 600) tune the run.
run_watch() {
  OUT="$(ORCA_BIN="$STUB_DIR/watch-orca" WATCH_DIR="$W" ACCOUNTS_FIXTURE="$STUB_DIR/accounts.json" \
    NOW_MS=1000000000000 WATCH_INTERVAL=0 WATCH_MAX_POLLS="${POLLS:-1}" SILENT_SECONDS="${SILENT:-600}" \
    bash "$WATCH" "$@" 2>/dev/null)"
  CODE=$?
}
tweak_accounts '.result.rateLimits.codex.session.usedPercent = 10'

watch_worker d1 settled false "all done"
run_watch d1:codex
assert_eq "a settled worker exits 0 with event settled" "0 settled" "$CODE $(jq -r .event <<<"$OUT")"

watch_worker d1 running false "working on it"
run_watch d1:codex
assert_eq "a healthy worker reports no event" "3 none" "$CODE $(jq -r .event <<<"$OUT")"

watch_worker d1 running true "Switch to gpt-6-luna?"
run_watch d1:codex
assert_eq "a worker waiting on a human is stuck" "1 stuck waiting_on_human" \
  "$CODE $(jq -r '"\(.event) \(.reason)"' <<<"$OUT")"

watch_worker d1 running false "ran git diff
You've hit your usage limit. Upgrade to Pro or try again at 3:13 PM."
run_watch d1:codex
assert_eq "a usage limit on screen is stuck" "1 stuck limit_text" "$CODE $(jq -r '"\(.event) \(.reason)"' <<<"$OUT")"
assert_eq "the limit line is in the detail" "1" "$(jq -r .detail <<<"$OUT" | grep -c 'try again at 3:13 PM')"

OLD="You've hit your usage limit.
$(seq 1 20 | sed 's/^/line /')"
watch_worker d1 running false "$OLD"
run_watch d1:codex
assert_eq "a limit phrase more than 15 lines up is old output" "3 none" "$CODE $(jq -r .event <<<"$OUT")"

tweak_accounts '.result.rateLimits.codex.session.usedPercent = 90'
watch_worker d1 running false "working"
run_watch d1:codex
assert_eq "codex at its 90 session cutoff is stuck" "1 quota_cutoff" "$CODE $(jq -r .reason <<<"$OUT")"
tweak_accounts '.result.rateLimits.codex.session.usedPercent = 89'
run_watch d1:codex
assert_eq "codex just under the cutoff is fine" "3" "$CODE"
tweak_accounts '.result.rateLimits.claude.weekly.usedPercent = 10 | .result.rateLimits.claude.session.usedPercent = 80'
run_watch d1:claude
assert_eq "claude at its reserved 80 session cutoff is stuck" "1 quota_cutoff" "$CODE $(jq -r .reason <<<"$OUT")"
tweak_accounts '.result.rateLimits.claude.weekly.usedPercent = 10 | .result.rateLimits.claude.session.usedPercent = 79'
run_watch d1:claude
assert_eq "claude just under its cutoff is fine" "3" "$CODE"

tweak_accounts '.result.rateLimits.codex.session.usedPercent = 10'
watch_worker d1 running false "same output"
POLLS=2 SILENT=0 run_watch d1:codex
assert_eq "unchanged output on two polls is silent" "1 silent" "$CODE $(jq -r .reason <<<"$OUT")"

rm "$W/show-d1.json"
run_watch d1:codex
assert_eq "an unreadable worker exits 2" "2" "$CODE"

echo "Pick next --dry-run"
reset_board
make_unready BM-12
run_pick --dry-run
assert_eq "dry-run still picks the next ready ticket" "BM-11" "$(jq -r .key <<<"$OUT")"
assert_eq "dry-run exits 0" "0" "$CODE"
assert_eq "dry-run never comments, labels or moves" "0" "$(mutation_count)"

echo "Draft check"
DRAFT="$(mktemp)"
printf '## Goal\nShip it.\n\n## Acceptance criteria\n- works\n' >"$DRAFT"
OUT="$(bash "$CHECK" --file "$DRAFT")"; CODE=$?
assert_eq "a ready draft file passes" "0 true" "$CODE $(jq -r .ready <<<"$OUT")"
reset_curl
OUT="$(bash "$CHECK" --file "$DRAFT")"; CODE=$?
assert_eq "a draft has no component check and makes no Jira call" "0 no" \
  "$CODE $([ -e "$STUB_DIR/curl-argv" ] && echo yes || echo no)"
printf '## Acceptance criteria\n- works\n' >"$DRAFT"
OUT="$(bash "$CHECK" --file "$DRAFT")"; CODE=$?
assert_eq "a draft without a Goal fails" "1 [\"Goal\"]" "$CODE $(jq -c .missing <<<"$OUT")"
bash "$CHECK" --file "$DRAFT.none" 2>/dev/null
assert_eq "a missing draft file exits 2" "2" "$?"
rm -f "$DRAFT"

echo "Pick next with a blocked visibility"
reset_board
echo '{"visibility":"PUBLIC"}' >"$STUB_DIR/gh-repo-view"
run_pick
assert_eq "all public: nothing is picked" "1" "$CODE"
assert_eq "a public repo's ticket is commented" "1" \
  "$(comment_of BM-12 | grep -c -F "Ignored by the board worker: this repo's visibility is blocked")"
assert_eq "a public repo's ticket moves to HITL, then is commented" "move comment" "$(mutations BM-12)"
assert_eq "a public repo's ticket gets no label" "0" \
  "$(grep -c '^PUT .*/issue/BM-12 {"update":{"labels"' "$STUB_DIR/curl-calls")"
reset_board
echo '{"visibility":"PUBLIC"}' >"$STUB_DIR/gh-repo-view"
run_pick --dry-run
assert_eq "dry-run on a public repo changes nothing" "0" "$(mutation_count)"
reset_board
touch "$STUB_DIR/gh-fail-repo-view"
run_pick
assert_eq "an unreadable visibility skips the ticket, exit 1" "1" "$CODE"
assert_eq "an unreadable visibility changes nothing" "0" "$(mutation_count)"
rm -f "$STUB_DIR/gh-fail-repo-view"

echo "Diff check"
# Runs board-check-diff on a file list; sets OUT and RC.
run_diff() { printf '%s\n' "$@" >"$STUB_DIR/gh-pr-diff"; OUT="$(bash "$DIFF" 3 gusdecool/x 2>/dev/null)"; RC=$?; }
run_diff src/app.ts README.md
assert_eq "plain files pass" "0 false false" "$RC $(jq -r '[.cicd,.infra]|join(" ")' <<<"$OUT")"
run_diff src/app.ts .github/workflows/ci.yml
assert_eq "a workflow file is CI/CD" "1 true" "$RC $(jq -r .cicd <<<"$OUT")"
run_diff infra/main.tf
assert_eq "a .tf file is infra" "1 true" "$RC $(jq -r .infra <<<"$OUT")"
run_diff services/api/Dockerfile
assert_eq "a nested Dockerfile is infra" "1 true" "$RC $(jq -r .infra <<<"$OUT")"
run_diff .GitHub/Workflows/CI.yml
assert_eq "upper case does not hide CI/CD" "1 true" "$RC $(jq -r .cicd <<<"$OUT")"
run_diff docs/terraform-notes.md
assert_eq "a doc that only mentions terraform passes" "0" "$RC"
printf '%s\n' deployment/prod.yaml >"$STUB_DIR/gh-pr-diff"
OUT="$(BOARD_WORKER_CONFIG="$FIX/config-extra" bash "$DIFF" 3 gusdecool/x 2>/dev/null)"
assert_eq "extra infra globs from the config apply" "true" "$(jq -r .infra <<<"$OUT")"
touch "$STUB_DIR/gh-fail-pr-diff"
bash "$DIFF" 3 gusdecool/x 2>/dev/null
assert_eq "an unreadable file list exits 2" "2" "$?"
rm -f "$STUB_DIR/gh-fail-pr-diff"

# Runs board-check-diff on a file list ($1, one path) and a patch whose added lines are the rest; sets OUT and RC.
run_patch() {
  local path="$1"; shift
  printf '%s\n' "$path" >"$STUB_DIR/gh-pr-diff"
  { printf 'diff --git a/%s b/%s\n--- a/%s\n+++ b/%s\n@@ -0,0 +1 @@\n' "$path" "$path" "$path" "$path"
    printf '+%s\n' "$@"; } >"$STUB_DIR/gh-pr-diff-patch"
  OUT="$(bash "$DIFF" 3 gusdecool/x 2>/dev/null)"; RC=$?
}
echo "Diff hard stops"
for hard_path in CODEOWNERS docs/CODEOWNERS .env .env.production config/prod.env certs/server.pem id.key \
  skills/gd-board-worker/scripts/board-merge-gate skills/gd-board-worker/scripts/board-check-diff \
  skills/gd-board-worker/scripts/board-check-merge-approved skills/gd-board-worker/scripts/board-lib.sh; do
  run_diff "$hard_path"
  assert_eq "$hard_path is a hard stop" "1 true" "$RC $(jq -r .hard <<<"$OUT")"
done
run_diff .env.example
assert_eq ".env.example is not a hard stop" "0 false" "$RC $(jq -r .hard <<<"$OUT")"
run_patch db/migrate.sql "DROP TABLE user;"
assert_eq "DROP TABLE is a hard stop" "1 true" "$RC $(jq -r .hard <<<"$OUT")"
run_patch db/migrate.sql "alter table user drop column email;"
assert_eq "DROP COLUMN in lower case is a hard stop" "true" "$(jq -r .hard <<<"$OUT")"
run_patch db/migrate.sql "TRUNCATE TABLE bid;"
assert_eq "TRUNCATE is a hard stop" "true" "$(jq -r .hard <<<"$OUT")"
run_patch db/migrate.sql "CREATE TABLE bid (id int);"
assert_eq "a harmless migration passes" "0 false" "$RC $(jq -r .hard <<<"$OUT")"
run_patch docs/notes.md "a truncated list of items"
assert_eq "the word truncated is not a hard stop" "0" "$RC"
run_patch src/a.ts "const k = '$(printf 'AKIA%s' ABCDEFGHIJKLMNOP)';"
assert_eq "a cloud key id is a hard stop" "1 src/a.ts: credential-shaped value" \
  "$RC $(jq -r '.reasons[0]' <<<"$OUT")"
run_patch src/a.ts "-----$(printf 'BEGIN RSA %s' 'PRIVATE KEY')-----"
assert_eq "a private key header is a hard stop" "true" "$(jq -r .hard <<<"$OUT")"
run_patch src/a.ts "token $(printf 'ghp_%s' abcdefghijklmnopqrstuvwxyz0123456789)"
assert_eq "a GitHub token is a hard stop" "true" "$(jq -r .hard <<<"$OUT")"
run_patch src/a.ts "url = $(printf 'postgres://%s:%s@host/db' u p)"
assert_eq "a URL with a password is a hard stop" "true" "$(jq -r .hard <<<"$OUT")"
run_patch src/a.ts "url = postgres://host/db"
assert_eq "a URL without a password passes" "0" "$RC"
run_patch package.json '"postinstall": "node setup.js"'
assert_eq "a postinstall script is a hard stop" "1 package.json: new install lifecycle script" \
  "$RC $(jq -r '.reasons[0]' <<<"$OUT")"
run_patch package.json '"preinstall": "node setup.js"'
assert_eq "a preinstall script is a hard stop" "true" "$(jq -r .hard <<<"$OUT")"
run_patch package.json '"test": "node --test"'
assert_eq "a test script passes" "0" "$RC"
run_patch src/a.ts '"postinstall": "x"'
assert_eq "an install word outside package.json passes" "0" "$RC"
printf '%s\n' src/a.ts >"$STUB_DIR/gh-pr-diff"
printf 'diff --git a/src/a.ts b/src/a.ts\n--- a/src/a.ts\n+++ b/src/a.ts\n@@ -1 +0,0 @@\n-DROP TABLE user;\n' \
  >"$STUB_DIR/gh-pr-diff-patch"
bash "$DIFF" 3 gusdecool/x >/dev/null 2>&1
assert_eq "a removed destructive line is not a hard stop" "0" "$?"
rm -f "$STUB_DIR/gh-pr-diff-patch"

echo "Merge gate"
# Runs the merge gate on BM-5 / PR 3. Args: Auto merge value (JSON), visibility, then the PR file list. The ticket
# has the component in COMPONENTS (default gusdecool/x). Sets OUT and RC.
COMPONENTS='[{"name":"gusdecool/x"}]'
# Queues the three Jira answers of a gate run: components, field list, Auto merge value (arg 1, JSON).
queue_gate() {
  reset_curl "200|$(jq -cn --argjson c "$COMPONENTS" '{fields: {components: $c}}')" "200|$FIELDS_OK" \
    "200|$(jq -cn --argjson v "$1" '{fields: {customfield_10036: $v}}')"
}
PRVIEW='{"headRefName":"BM-5-fix-it","state":"OPEN","baseRefName":"main"}'
# The README on the default branch, as the gate reads it; tests change it to test the UAT branch.
README_DEFAULT=$'# x\n\n## UAT\n\nUAT: none\n'
run_gate() {
  queue_gate "$1"
  printf '%s\n' "$PRVIEW" >"$STUB_DIR/gh-pr-view"
  echo "{\"visibility\":\"$2\",\"defaultBranchRef\":{\"name\":\"main\"}}" >"$STUB_DIR/gh-repo-view"
  printf '%s' "$README_DEFAULT" >"$STUB_DIR/gh-api--H"
  printf '%s\n' "${@:3}" >"$STUB_DIR/gh-pr-diff"
  : >"$STUB_DIR/calls.log"
  OUT="$(bash "$GATE" BM-5 3 2>/dev/null)"; RC=$?
}
# Prints the first blocked reason of the last gate run.
first_block() { jq -r '.blocked[0]' <<<"$OUT"; }
TICKED='[{"value":"Yes"}]'
run_gate "$TICKED" PRIVATE src/a.ts
assert_eq "everything in order is allowed" "0 true" "$RC $(jq -r .allowed <<<"$OUT")"
assert_eq "the allowed output has no reasons" "[]" "$(jq -c .blocked <<<"$OUT")"
COMPONENTS='[{"name":"other/x"}]'
run_gate "$TICKED" PRIVATE src/a.ts
assert_eq "an owner outside the allow-list blocks the merge" "1 repo owner is not in the allowed owners" \
  "$RC $(first_block)"
COMPONENTS='[{"name":"gusdecool/x"}]'
run_gate "$TICKED" PUBLIC src/a.ts
assert_eq "a public repo blocks the merge" "1 repo visibility is blocked by the gd-board-worker config" \
  "$RC $(first_block)"
touch "$STUB_DIR/gh-fail-repo-view"
queue_gate "$TICKED"
OUT="$(bash "$GATE" BM-5 3 2>/dev/null)"; RC=$?
rm -f "$STUB_DIR/gh-fail-repo-view"
assert_eq "an unreadable visibility blocks the merge" "1 repo visibility could not be read" "$RC $(first_block)"
run_gate null PRIVATE src/a.ts
assert_eq "an unticked Auto merge blocks the merge" "1 the 'Auto merge' field is not ticked" "$RC $(first_block)"
reset_curl "200|$(jq -cn --argjson c "$COMPONENTS" '{fields: {components: $c}}')" "500|{}"
printf '%s\n' src/a.ts >"$STUB_DIR/gh-pr-diff"
echo '{"visibility":"PRIVATE"}' >"$STUB_DIR/gh-repo-view"
OUT="$(bash "$GATE" BM-5 3 2>/dev/null)"; RC=$?
assert_eq "an unreadable approval blocks the merge" "1 approval could not be read" "$RC $(first_block)"
run_gate "$TICKED" PRIVATE .github/workflows/x.yml
assert_eq "a CI/CD change blocks the merge" "1" "$RC"
assert_eq "the CI/CD reason lists the path" "true" \
  "$(jq -r '.blocked[0] | contains("CI/CD") and contains(".github/workflows/x.yml")' <<<"$OUT")"
run_gate "$TICKED" PRIVATE main.tf
assert_eq "an infra change blocks by default" "1" "$RC"
run_gate "$TICKED" PRIVATE CODEOWNERS
assert_eq "a hard-stop file blocks the merge" "1" "$RC"
assert_eq "the hard-stop reason lists the path" "true" \
  "$(jq -r '.blocked[0] | contains("hard stop") and contains("CODEOWNERS")' <<<"$OUT")"
run_gate "$TICKED" PRIVATE CODEOWNERS
queue_gate "$TICKED"
OUT="$(BOARD_WORKER_CONFIG="$FIX/config-infra" bash "$GATE" BM-5 3 2>/dev/null)"; RC=$?
assert_eq "a hard stop blocks even with the infra flag" "1" "$RC"
run_gate "$TICKED" PRIVATE main.tf
queue_gate "$TICKED"
OUT="$(BOARD_WORKER_CONFIG="$FIX/config-infra" bash "$GATE" BM-5 3 2>/dev/null)"; RC=$?
assert_eq "an infra change passes when the flag is true" "0" "$RC"
run_gate "$TICKED" PRIVATE .github/workflows/x.yml
queue_gate "$TICKED"
OUT="$(BOARD_WORKER_CONFIG="$FIX/config-infra" bash "$GATE" BM-5 3 2>/dev/null)"; RC=$?
assert_eq "a CI/CD change blocks even with the infra flag" "1" "$RC"
run_gate "$TICKED" PRIVATE src/a.ts
touch "$STUB_DIR/gh-fail-pr-diff"
queue_gate "$TICKED"
OUT="$(bash "$GATE" BM-5 3 2>/dev/null)"; RC=$?
rm -f "$STUB_DIR/gh-fail-pr-diff"
assert_eq "an unreadable file list blocks the merge" "1 the PR file list could not be read" "$RC $(first_block)"
BAD_COMPONENTS=('[]' '[{"name":"gusdecool/x"},{"name":"gusdecool/y"}]' '[{"name":"not a repo"}]' '[{"name":"a/b/c"}]')
for COMPONENTS in "${BAD_COMPONENTS[@]}"; do
  run_gate "$TICKED" PRIVATE src/a.ts
  assert_eq "components $COMPONENTS block with the component reason" \
    "1 the ticket must have exactly one component named owner/repo" "$RC $(first_block)"
  assert_eq "components $COMPONENTS never read the PR diff" "0" "$(grep -c 'pr diff' "$STUB_DIR/calls.log" || true)"
  assert_eq "components $COMPONENTS still run the approval" "3" \
    "$(grep -c "/rest/api/2/" "$STUB_DIR/curl-argv" || true)"
done
COMPONENTS='[]'
run_gate null PRIVATE src/a.ts
assert_eq "no component and no approval give two reasons" "2" "$(jq '.blocked | length' <<<"$OUT")"
COMPONENTS='[{"name":"gusdecool/x"}]'
reset_curl "500|{}"
bash "$GATE" BM-5 3 >/dev/null 2>&1
assert_eq "a Jira error on the components exits 2" "2" "$?"
run_gate "$TICKED" PRIVATE src/a.ts
OUT="$(bash "$GATE" BM-5 abc 2>/dev/null)"; RC=$?
assert_eq "a non-numeric PR number exits 2" "2" "$RC"
bash "$GATE" not-a-key 3 >/dev/null 2>&1
assert_eq "a bad key exits 2" "2" "$?"
run_gate null PUBLIC .github/workflows/x.yml
assert_eq "several blocks are all listed" "3" "$(jq '.blocked | length' <<<"$OUT")"
assert_eq "the blocked output is valid JSON" "true" \
  "$(jq -e '.allowed == false and (.blocked | type == "array")' <<<"$OUT")"

# Runs the gate for PR view JSON $1 on a valid, approved, private-repo ticket; sets OUT and RC.
run_gate_pr() { PRVIEW="$1"; run_gate "$TICKED" PRIVATE src/a.ts; }
run_gate_pr '{"headRefName":"BM-5-x","state":"OPEN","baseRefName":"main"}'
assert_eq "an open PR on the ticket branch passes" "0" "$RC"
assert_eq "the repo is printed on success" "gusdecool/x" "$(jq -r .repo <<<"$OUT")"
assert_eq "the output keys are in order" '["allowed","repo","blocked"]' "$(jq -c 'keys_unsorted' <<<"$OUT")"
assert_eq "the PR is looked up in the ticket's repo" "1" \
  "$(grep -c -x 'pr view 3 --repo gusdecool/x --json headRefName,state,baseRefName' "$STUB_DIR/calls.log" || true)"
BRANCH_MSG="the PR branch does not belong to this ticket (it must start with BM-5-)"
run_gate_pr '{"headRefName":"BM-55-x","state":"OPEN"}'
assert_eq "a longer key prefix is another ticket" "1 $BRANCH_MSG" "$RC $(first_block)"
run_gate_pr '{"headRefName":"bm-5-x","state":"OPEN"}'
assert_eq "a lowercase key blocks" "1 $BRANCH_MSG" "$RC $(first_block)"
run_gate_pr '{"headRefName":"BM-5","state":"OPEN"}'
assert_eq "the bare key as branch blocks" "1 $BRANCH_MSG" "$RC $(first_block)"
run_gate_pr '{"headRefName":"feature/BM-5-x","state":"OPEN"}'
assert_eq "a key that is not at the start blocks" "1" "$RC"
run_gate_pr '{"headRefName":"BM-5-x","state":"MERGED"}'
assert_eq "a merged PR blocks" "1 the PR is not open" "$RC $(first_block)"
run_gate_pr '{"headRefName":"BM-5-x","state":"CLOSED"}'
assert_eq "a closed PR blocks" "1 the PR is not open" "$RC $(first_block)"
assert_eq "a PR that fails check 5 is not diffed" "0" "$(grep -c 'pr diff' "$STUB_DIR/calls.log" || true)"
run_gate_pr 'not json'
assert_eq "unparseable PR data blocks" "1 the PR could not be read in gusdecool/x" "$RC $(first_block)"
run_gate_pr '{"state":"OPEN"}'
assert_eq "PR data without a branch blocks" "1" "$RC"
PRVIEW='{"headRefName":"BM-5-x","state":"OPEN","baseRefName":"main"}'
touch "$STUB_DIR/gh-fail-pr-view"
run_gate "$TICKED" PRIVATE src/a.ts
rm -f "$STUB_DIR/gh-fail-pr-view"
assert_eq "a failing gh pr view blocks" "1 the PR could not be read in gusdecool/x" "$RC $(first_block)"
assert_eq "a failing gh pr view never reaches the diff" "0" "$(grep -c 'pr diff' "$STUB_DIR/calls.log" || true)"
run_gate_pr '{"headRefName":"BM-5-x","state":"MERGED"}'
assert_eq "a blocked PR keeps the other results (repo still printed)" "gusdecool/x" "$(jq -r .repo <<<"$OUT")"
COMPONENTS='[]'
run_gate_pr '{"headRefName":"BM-5-x","state":"OPEN","baseRefName":"main"}'
assert_eq "no valid component prints an empty repo" '""' "$(jq -c .repo <<<"$OUT")"
assert_eq "no valid component never calls gh pr view" "0" "$(grep -c 'pr view' "$STUB_DIR/calls.log" || true)"
COMPONENTS='[{"name":"gusdecool/x"}]'
PRVIEW='{"headRefName":"BM-5-fix-it","state":"OPEN","baseRefName":"main"}'

echo "Merge gate base branch"
run_gate_pr '{"headRefName":"BM-5-x","state":"OPEN","baseRefName":"develop"}'
assert_eq "a PR to a branch other than the default blocks" "1" "$RC"
assert_eq "the base reason names both branches" "true" \
  "$(jq -r '.blocked[0] | contains("develop") and contains("main")' <<<"$OUT")"
README_DEFAULT=$'# x\n\n## UAT\n\nUAT: develop | deploy.yml | https://example.test\n'
run_gate_pr '{"headRefName":"BM-5-x","state":"OPEN","baseRefName":"develop"}'
assert_eq "the UAT branch named on the default branch is allowed" "0" "$RC"
run_gate_pr '{"headRefName":"BM-5-x","state":"OPEN","baseRefName":"other"}'
assert_eq "a branch the UAT line does not name still blocks" "1" "$RC"
README_DEFAULT=$'# x\n\n## UAT\n\nUAT: unknown\n'
run_gate_pr '{"headRefName":"BM-5-x","state":"OPEN","baseRefName":"unknown"}'
assert_eq "UAT: unknown never names a branch" "1" "$RC"
README_DEFAULT=$'# x\n\n## UAT\n\nUAT: none\n'
run_gate_pr '{"headRefName":"BM-5-x","state":"OPEN"}'
assert_eq "a PR without a base branch blocks" "1" "$RC"
run_gate_pr '{"headRefName":"BM-5-x","state":"OPEN","baseRefName":"main"}'
touch "$STUB_DIR/gh-fail-api--H"
queue_gate "$TICKED"
OUT="$(bash "$GATE" BM-5 3 2>/dev/null)"; RC=$?
rm -f "$STUB_DIR/gh-fail-api--H"
assert_eq "an unreadable default-branch README blocks" "1 the default branch or its README UAT line could not be read" \
  "$RC $(first_block)"
README_DEFAULT=$'# x\n\n## UAT\n\nUAT: none\n'

echo "Precheck"
NOW_ISO=2026-11-06T12:00:00Z
NOW_EPOCH="$(date -j -u -f %Y-%m-%dT%H:%M:%SZ "$NOW_ISO" +%s 2>/dev/null || date -u -d "$NOW_ISO" +%s)"
cat >"$STUB_DIR/pp-ok" <<'STUB'
#!/usr/bin/env bash
echo '{"provider":"claude","model":"m","tier":"Mid"}'
STUB
cat >"$STUB_DIR/pp-fail" <<'STUB'
#!/usr/bin/env bash
echo '{"error":"all providers over cutoff"}'
exit 1
STUB
chmod +x "$STUB_DIR/pp-ok" "$STUB_DIR/pp-fail"

# Replaces the In progress tickets of the fake Jira board. Each argument is "KEY|updated|component"; updated and
# component may be empty (no updated field, no component).
set_progress() {
  local spec key upd comp issues="[]"
  for spec in "$@"; do
    IFS='|' read -r key upd comp <<<"$spec"
    issues="$(jq -c --arg k "$key" --arg u "$upd" --arg c "$comp" \
      '. + [{key: $k, fields: ({components: (if $c == "" then [] else [{name: $c}] end)}
        + (if $u == "" then {} else {updated: $u} end))}]' <<<"$issues")"
  done
  route "50-search-progress" 'GET *%22In%20progress%22*' \
    "200|$(jq -cn --argjson i "$issues" '{issues: $i, isLast: true}')"
}

# Loads the board with In progress tickets BM-20 (30 minutes quiet, +0800 clock) and BM-21 (1 hour quiet) on top of
# the Todo fixtures.
precheck_board() {
  reset_board
  set_progress "BM-20|2026-11-06T19:30:00.123+0800|gusdecool/x" "BM-21|2026-11-06T11:00:00.000+0000|gusdecool/x"
  echo '[]' >"$STUB_DIR/gh-pr-list"
}
# Runs board-precheck with a fixed clock and a provider stub, storing the exit code in CODE and stderr in ERR.
run_precheck() {
  rm -f "$STUB_DIR/curl-calls"
  ERR="$(NOW_EPOCH="$NOW_EPOCH" PICK_PROVIDER="$STUB_DIR/${1:-pp-ok}" bash "$PRECHECK" 2>&1 >/dev/null)"
  CODE=$?
}

precheck_board
run_precheck
assert_eq "two active In progress tickets exit 1" "1" "$CODE"
assert_eq "the failed condition is named on one line" "1" "$(wc -l <<<"$ERR" | tr -d ' ')"
assert_eq "the line names the In progress limit" "1" "$(grep -c 'In progress' <<<"$ERR")"
assert_eq "active tickets are not reaped" "0" "$(mutation_count)"
assert_eq "the In progress search uses the project and the status" "1" \
  "$(grep -c 'jql=project%20%3D%20BM%20AND%20status%20%3D%20%22In%20progress%22&fields=summary%2Ccomponents%2Cupdated' \
    "$STUB_DIR/curl-calls")"

precheck_board
set_progress "BM-20|2026-11-06T17:00:00.123+0800|gusdecool/x" "BM-21|2026-11-06T11:00:00.000+0000|gusdecool/x"
echo '[{"updatedAt":"2026-11-06T08:00:00Z","url":"https://github.com/gusdecool/x/pull/99"}]' >"$STUB_DIR/gh-pr-list"
run_precheck
assert_eq "a 3-hour-stale ticket is reaped and frees a slot" "0" "$CODE"
assert_eq "the stale ticket gets a comment with the 2-hour rule, last activity and last PR" "1" \
  "$(comment_of BM-20 \
    | grep -c -E 'since 2026-11-06T09:00:00Z.*2 hours.*seen: https://github.com/gusdecool/x/pull/99\.')"
assert_eq "the stale ticket gets no label" "0" \
  "$(grep -c '^PUT .*/issue/BM-20 {"update":{"labels"' "$STUB_DIR/curl-calls")"
assert_eq "the stale ticket moves, then is commented" "move comment" "$(mutations BM-20)"
assert_eq "the fresh ticket is left alone" "" "$(mutations BM-21)"
assert_eq "the precheck never parks Todo tickets" "" "$(mutations BM-1[0-4])"
assert_eq "the PR search is by ticket key, newest first, 100 results" "1" \
  "$(grep -c -E '^pr list --repo gusdecool/x --state all --limit 100 --search BM-20 sort:updated-desc ' \
    "$STUB_DIR/calls.log")"

precheck_board
set_progress "BM-20|2026-11-06T17:00:00.000+0800|gusdecool/x" "BM-21|2026-11-06T11:00:00.000+0000|gusdecool/x"
echo '[{"updatedAt":"2026-11-06T11:45:00Z","url":"https://github.com/gusdecool/x/pull/98"}]' >"$STUB_DIR/gh-pr-list"
run_precheck
assert_eq "recent PR activity keeps a ticket with a stale Jira update" "1" "$CODE"
assert_eq "a ticket with recent PR activity is not reaped" "0" "$(mutation_count)"

precheck_board
set_progress "BM-20|2026-11-06T19:30:00.123+0800|gusdecool/x" "BM-21|2026-11-06T04:00:00.000-0500|gusdecool/x"
run_precheck
assert_eq "a -0500 time is converted: 04:00-0500 is 09:00Z, stale" "0" "$CODE"
assert_eq "the -0500 ticket is reaped with its UTC time" "1" \
  "$(comment_of BM-21 | grep -c -F 'No activity since 2026-11-06T09:00:00Z')"
assert_eq "a +0800 time is converted: 19:30+0800 is 11:30Z, fresh" "" "$(mutations BM-20)"
precheck_board
set_progress "BM-20|2026-11-06T17:00:00.123+0800|gusdecool/x" "BM-21|2026-11-06T06:30:00.000-0500|gusdecool/x"
run_precheck
assert_eq "a +0800 time is converted: 17:00+0800 is 09:00Z, stale" "move comment" "$(mutations BM-20)"
assert_eq "a -0500 time is converted: 06:30-0500 is 11:30Z, fresh" "" "$(mutations BM-21)"
assert_eq "the offset conversion lets the precheck pass" "0" "$CODE"
precheck_board
set_progress "BM-20|2026-11-06T11:59:00.5+0000|gusdecool/x" "BM-21|2026-11-06T14:00:00Z|gusdecool/x"
run_precheck
assert_eq "an offset +0000 and a Z time are both read" "1" "$CODE"

precheck_board
set_todos
run_precheck
assert_eq "no Todo ticket and two active tickets exit 1" "1" "$CODE"
set_progress "BM-20|2026-11-06T19:30:00.123+0800|gusdecool/x"
run_precheck
assert_eq "no Todo ticket exits 1" "1" "$CODE"
assert_eq "no Todo ticket is named" "1" "$(grep -c 'Todo' <<<"$ERR")"

precheck_board
set_progress "BM-20|2026-11-06T19:30:00.123+0800|gusdecool/x"
run_precheck pp-fail
assert_eq "provider failure exits 1" "1" "$CODE"
assert_eq "provider failure is named" "1" "$(grep -c 'provider' <<<"$ERR")"
run_precheck pp-ok
assert_eq "one In progress ticket, a Todo ticket and a provider exit 0" "0" "$CODE"

precheck_board
set_progress "BM-20|2026-11-06T17:00:00.000+0800|gusdecool/x" "BM-21|2026-11-06T16:00:00.000+0800|gusdecool/x"
run_precheck
assert_eq "both stale tickets are reaped, so the precheck passes" "0" "$CODE"
assert_eq "the status move happens before the comment" "move comment" "$(mutations BM-20)"
assert_eq "the second stale ticket is reaped too" "move comment" "$(mutations BM-21)"

precheck_board
set_progress "BM-20|2026-11-06T17:00:00.000+0800|gusdecool/x" "BM-21|2026-11-06T17:00:00.000+0800|gusdecool/x"
route 00-comment-fail 'POST */comment' '500|{}'
run_precheck
assert_eq "a failing reap exits 2" "2" "$CODE"
assert_eq "a failing reap still tries the next ticket" "move comment" "$(mutations BM-21)"
assert_eq "a failing reap names the failed tickets" "2" "$(grep -o 'BM-2[01]' <<<"$ERR" | sort -u | wc -l | tr -d ' ')"

precheck_board
set_progress "BM-20|2026-11-06T17:00:00.000+0800|gusdecool/x" "BM-21|2026-11-06T11:00:00.000+0000|gusdecool/x"
route 00-move-fail 'POST */transitions' '400|{"errorMessages":["no"]}'
run_precheck
assert_eq "a failed move exits 2 and the ticket is named" "2 1" \
  "$CODE $(grep -c 'could not reap: BM-20' <<<"$ERR")"
assert_eq "a failed move adds no label and no comment" "move" "$(mutations BM-20)"

precheck_board
set_progress "BM-20|2026-11-06T17:00:00.000+0800|gusdecool/x" "BM-21|2026-11-06T17:00:00.000+0800|gusdecool/x"
touch "$STUB_DIR/gh-fail-pr-list"
run_precheck
assert_eq "unreadable activity counts as active" "1" "$CODE"
assert_eq "unreadable activity never reaps" "0" "$(mutation_count)"

precheck_board
set_progress "BM-20||gusdecool/x" "BM-21||gusdecool/x"
run_precheck
assert_eq "a missing updated time counts as active and is not reaped" "1" "$CODE"
assert_eq "a missing updated time never reaps" "0" "$(mutation_count)"

precheck_board
set_progress "BM-20|2026-11-06T19:30:00.123+0800|gusdecool/x" "BM-30|2026-11-06T01:00:00.000+0000|acme/y"
run_precheck
assert_eq "a foreign-owner In progress ticket is counted" "1" "$CODE"
assert_eq "a foreign-owner In progress ticket is never reaped" "00" \
  "$(grep -c 'acme/y' "$STUB_DIR/calls.log" || true)$(jira_mentions BM-30/)"
set_progress "BM-31|2026-11-06T01:00:00.000+0000|" "BM-20|2026-11-06T19:30:00.000+0800|gusdecool/x"
run_precheck
assert_eq "an unknown-repo In progress ticket is counted" "1" "$CODE"
assert_eq "an unknown-repo In progress ticket is never reaped" "00" "$(mutation_count)$(jira_mentions BM-31/)"

# Asserts the last precheck wrote exactly one stderr line. Arg: label.
assert_one_line() { assert_eq "$1 prints exactly one stderr line" "1" "$(printf '%s\n' "$ERR" | grep -c .)"; }
precheck_board
run_precheck
assert_one_line "limit reached"
precheck_board
set_todos
set_progress "BM-20|2026-11-06T19:30:00.123+0800|gusdecool/x"
run_precheck
assert_one_line "no Todo ticket"
precheck_board
set_progress "BM-20|2026-11-06T19:30:00.123+0800|gusdecool/x"
run_precheck pp-fail
assert_one_line "no provider"
cat >"$STUB_DIR/pp-broken" <<'STUB'
#!/usr/bin/env bash
echo "boom" >&2
exit 2
STUB
chmod +x "$STUB_DIR/pp-broken"
run_precheck pp-broken
assert_eq "an unreadable provider exits 2, not 1" "2" "$CODE"
assert_one_line "unreadable provider"
# Start the log empty so only this run is checked.
: >"$BOARD_PRECHECK_LOG"
run_precheck pp-broken
LOGGED="$(cat "$BOARD_PRECHECK_LOG")"
assert_eq "the log names the failing sub-script" "1" "$(grep -c 'pick-provider exited 2: boom' <<<"$LOGGED")"
assert_eq "the log records the final exit" "1" "$(grep -c 'exit 2: cannot read the provider' <<<"$LOGGED")"
route 00-search-fail 'GET *%22In%20progress%22*' '500|{}'
run_precheck
assert_eq "a Jira error while listing exits 2" "2" "$CODE"
assert_one_line "a Jira error"
precheck_board
route 00-search-fail 'GET *%22Todo%22*' '500|{}'
set_progress "BM-20|2026-11-06T19:30:00.123+0800|gusdecool/x"
run_precheck
assert_eq "an unreadable Todo list exits 2" "2" "$CODE"

# board-cleanup: only a clean worktree with a merged PR, or a Done ticket, is removed. Worktrees are named bm-<n>.
CLEANUP="$REPO/skills/gd-board-worker/scripts/board-cleanup"
# Creates a git repo at $STUB_DIR/<name> with an origin remote.
make_wt() {
  mkdir -p "$STUB_DIR/$1" && git -C "$STUB_DIR/$1" init -q
  git -C "$STUB_DIR/$1" remote add origin https://github.com/acme/app.git
}
make_wt bm-1; make_wt bm-2; echo x >"$STUB_DIR/bm-2/dirty"
jq -n --arg a "$STUB_DIR/bm-1" --arg b "$STUB_DIR/bm-2" '{result: {worktrees: [
  {path: $a, displayName: "bm-1", branch: "refs/heads/BM-1-a", isMainWorktree: false},
  {path: $b, displayName: "bm-2", branch: "refs/heads/BM-2-b", isMainWorktree: false},
  {path: "/main", displayName: "main", branch: "refs/heads/main", isMainWorktree: true}]}}' >"$STUB_DIR/orca-worktrees"
echo 1 >"$STUB_DIR/gh-pr-list"
# Answers the one Jira status search with the given "KEY|Status" pairs.
set_statuses() {
  local issues="[]" pair
  for pair in "$@"; do
    issues="$(jq -c --arg k "${pair%%|*}" --arg s "${pair#*|}" \
      '. + [{key: $k, fields: {status: {name: $s}}}]' <<<"$issues")"
  done
  reset_curl "200|$(jq -cn --argjson i "$issues" '{issues: $i, isLast: true}')"
}
set_statuses 'BM-1|In progress' 'BM-2|In progress'
: >"$STUB_DIR/calls.log"
OUT="$(bash "$CLEANUP")"
# Counts calls.log lines starting with the given text.
calls() { grep -c "^$1" "$STUB_DIR/calls.log"; }
assert_eq "cleanup removes a clean merged worktree" "1" "$(calls "orca worktree rm --worktree path:$STUB_DIR/bm-1")"
assert_eq "cleanup closes its terminals" "1" "$(calls "orca terminal close --worktree path:$STUB_DIR/bm-1 --all")"
assert_eq "cleanup deletes the remote branch" "1" "$(calls "api -X DELETE repos/acme/app/git/refs/heads/BM-1-a")"
assert_eq "cleanup skips a dirty worktree" "0" "$(calls "orca worktree rm --worktree path:$STUB_DIR/bm-2")"
assert_eq "cleanup asks Jira once for both keys" "1 1" \
  "$(wc -l <"$STUB_DIR/curl-calls" | tr -d ' ') $(grep -c 'key%20in%20%28BM-1%2CBM-2%29' "$STUB_DIR/curl-calls")"
assert_eq "cleanup never calls gh project" "0" "$(calls "project")"
echo 0 >"$STUB_DIR/gh-pr-list"
: >"$STUB_DIR/calls.log"
bash "$CLEANUP" >/dev/null
assert_eq "cleanup skips an unmerged PR whose ticket is not Done" "0" "$(calls "orca worktree rm")"
set_statuses 'BM-1|Done' 'BM-2|Done'
: >"$STUB_DIR/calls.log"
bash "$CLEANUP" >/dev/null
assert_eq "cleanup removes a Done ticket's worktree" "1" "$(calls "orca worktree rm --worktree path:$STUB_DIR/bm-1")"
assert_eq "cleanup keeps the remote branch when the PR is not merged" "0" "$(calls "api -X DELETE")"
assert_eq "cleanup still skips a dirty Done worktree" "0" \
  "$(calls "orca worktree rm --worktree path:$STUB_DIR/bm-2")"
set_statuses 'BM-1|Done (old)'
: >"$STUB_DIR/calls.log"
bash "$CLEANUP" >/dev/null
assert_eq "cleanup needs the status name to be exactly Done" "0" "$(calls "orca worktree rm")"
reset_curl '500|{}'
: >"$STUB_DIR/calls.log"
OUT="$(bash "$CLEANUP")"
assert_eq "a Jira failure does not clean an unmerged worktree" "0" "$(calls "orca worktree rm")"
assert_eq "a Jira failure prints one warn line" "1" "$(grep -c '^warn: could not read ticket statuses' <<<"$OUT")"
echo 1 >"$STUB_DIR/gh-pr-list"
reset_curl '500|{}'
: >"$STUB_DIR/calls.log"
bash "$CLEANUP" >/dev/null
assert_eq "a Jira failure still cleans a merged PR" "1" "$(calls "orca worktree rm --worktree path:$STUB_DIR/bm-1")"
# A worktree named for another project is not swept.
make_wt issue-9
jq -n --arg a "$STUB_DIR/issue-9" '{result: {worktrees: [
  {path: $a, displayName: "issue-9", branch: "refs/heads/old", isMainWorktree: false}]}}' >"$STUB_DIR/orca-worktrees"
: >"$STUB_DIR/calls.log"
bash "$CLEANUP" >/dev/null
assert_eq "cleanup ignores worktrees not named bm-<n>" "0" "$(calls "orca worktree rm")"

# --- board-run-stats, board-ticket-cli stats and board-setup --stats-fields ---
RUNSTATS="$REPO/skills/gd-board-worker/scripts/board-run-stats"
TICKET="$REPO/skills/gd-board-worker/scripts/board-ticket-cli"
export BOARD_CLAUDE_PROJECTS="$FIX/claude-logs"
OUT="$(bash "$RUNSTATS" /wt/bm-1)"
assert_eq "stats counts a streamed message once and prices known models" "0.0048" \
  "$(jq -r '.models[] | select(.model == "claude-sonnet-5-5") | .costUsd' <<<"$OUT")"
assert_eq "stats sums every token kind" "3470" "$(jq -r '.tokens' <<<"$OUT")"
assert_eq "stats measures minutes from first to last message" "39.9" "$(jq -r '.minutes' <<<"$OUT")"
assert_eq "stats lists an unpriced model" "claude-mystery-9" "$(jq -r '.unpriced[0]' <<<"$OUT")"
OUT="$(bash "$RUNSTATS" /wt/bm-1 --since 2026-11-10T05:20:00Z)"
assert_eq "stats --since drops older messages" "2320" "$(jq -r '.tokens' <<<"$OUT")"
OUT="$(bash "$RUNSTATS" /wt/none 2>/dev/null)"; CODE=$?
assert_eq "stats with no logs exits 0 with zeros" "0 0" "$CODE $(jq -r '.tokens' <<<"$OUT")"
bash "$RUNSTATS" /wt/bm-1 --since yesterday >/dev/null 2>&1
assert_eq "stats rejects a bad --since" "2" "$?"
OUT="$(bash "$RUNSTATS" /wt/bm-2)"
assert_eq "stats labels each model as provider:model" "claude:haiku-5.5 claude:sonnet-5.5" \
  "$(jq -r '[.models[] | select(.label != "claude:claude-brand-new-1") | .label] | sort | join(" ")' <<<"$OUT")"
assert_eq "stats counts the subagent logs" "1665" "$(jq -r '.tokens' <<<"$OUT")"
assert_eq "stats labels an unpriced model provider:<raw id>" "claude:claude-brand-new-1" \
  "$(jq -r '.models[] | select(.model == "claude-brand-new-1") | .label' <<<"$OUT")"
assert_eq "stats reports when the run started" "2026-11-10T06:00:00.000Z" "$(jq -r '.startedAt' <<<"$OUT")"
OUT="$(bash "$RUNSTATS" /wt/bm-2 --provider opencode)"
assert_eq "stats --provider is the fallback label prefix" "opencode:claude-brand-new-1" \
  "$(jq -r '.models[] | select(.model == "claude-brand-new-1") | .label' <<<"$OUT")"

# Codex logs: one worker log and one child-agent log for the same worktree, plus a log of another worktree.
export BOARD_CODEX_SESSIONS="$FIX/codex-logs"
mkdir -p "$BOARD_CODEX_SESSIONS/2026/11/15"
# Writes a fake Codex log: $1 file, $2 cwd, $3 model, $4 input, $5 cached, $6 output, $7 start time, $8 end time.
write_codex_log() {
  {
    printf '{"timestamp":"%s","type":"session_meta","payload":{"cwd":"%s"}}\n' "$7" "$2"
    printf '{"timestamp":"%s","type":"turn_context","payload":{"cwd":"%s","model":"%s"}}\n' "$7" "$2" "$3"
    printf '{"timestamp":"%s","type":"event_msg","payload":{"type":"token_count","info":null}}\n' "$7"
    printf '{"timestamp":"%s","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":' "$8"
    printf '{"input_tokens":%s,"cached_input_tokens":%s,"output_tokens":%s}}}}\n' "$4" "$5" "$6"
  } >"$BOARD_CODEX_SESSIONS/2026/11/15/$1"
}
write_codex_log rollout-a.jsonl /wt/cx gpt-x 1000 900 50 2026-11-15T00:00:00.000Z 2026-11-15T00:12:00.000Z
write_codex_log rollout-b.jsonl /wt/cx codex-auto-review 400 300 10 2026-11-15T00:01:00.000Z 2026-11-15T00:11:00.000Z
write_codex_log rollout-c.jsonl /wt/other gpt-x 5000 0 5 2026-11-15T00:00:00.000Z 2026-11-15T00:05:00.000Z
OUT="$(bash "$RUNSTATS" /wt/cx --provider codex)"
assert_eq "codex stats has one entry per agent" "codex:codex-auto-review codex:gpt-x" \
  "$(jq -r '[.models[].label] | sort | join(" ")' <<<"$OUT")"
assert_eq "codex stats splits cached input from input" "100 900 50" \
  "$(jq -r '.models[] | select(.model == "gpt-x") | "\(.input) \(.cacheRead) \(.output)"' <<<"$OUT")"
assert_eq "codex stats ignores other worktrees and sums tokens" "1460" "$(jq -r '.tokens' <<<"$OUT")"
assert_eq "codex stats measures minutes over all agents" "12" "$(jq -r '.minutes' <<<"$OUT")"
assert_eq "codex stats marks unpriced models" "2" "$(jq -r '.unpriced | length' <<<"$OUT")"
assert_eq "codex stats table says price unknown" "2" "$(jq -r '.markdown' <<<"$OUT" | grep -c 'price unknown')"
OUT="$(bash "$RUNSTATS" /wt/none --provider codex 2>/dev/null)"
assert_eq "codex stats with no logs exits 0 with zeros" "0" "$(jq -r '.tokens' <<<"$OUT")"
export BOARD_CODEX_SESSIONS="$FIX/codex-none"

# Antigravity transcripts: one worker transcript (matched by its task id), one of another task.
export BOARD_ANTIGRAVITY_BRAIN="$FIX/agy-brain"
# Writes a fake Antigravity transcript: $1 conversation id, $2 task id in the first message, $3 input, $4 cache read,
# $5 output.
write_agy_log() {
  local d="$BOARD_ANTIGRAVITY_BRAIN/$1/.system_generated/logs"
  mkdir -p "$d"
  {
    printf '{"step_index":0,"type":"USER_INPUT","content":"Your task ID is: %s",' "$2"
    printf '"created_at":"2026-11-15T01:00:00Z"}\n'
    printf '{"step_index":1,"type":"MODEL","model":"gemini-3.8-flash-medium","input_tokens":%s,' "$3"
    printf '"output_tokens":%s,"cache_read_tokens":%s,"created_at":"2026-11-15T01:10:00Z"}\n' "$5" "$4"
    printf '{"step_index":2,"type":"TOOL","created_at":"2026-11-15T01:11:00Z"}\n'
    printf '{"step_index":3,"type":"MODEL","model":"gemini-x","input_tokens":10,"output_tokens":1,'
    printf '"cache_read_tokens":0,"created_at":"2026-11-15T01:12:00Z"}\n'
  } >"$d/transcript_full.jsonl"
}
write_agy_log conv-a task_aaa 1000000 2000000 100000
write_agy_log conv-b task_bbb 5000 0 5
OUT="$(bash "$RUNSTATS" . --provider antigravity --match task_aaa)"
assert_eq "antigravity stats reads tokens of the matching task only" "1000000 100000 2000000" \
  "$(jq -r '.models[] | select(.model == "gemini-3.8-flash-medium") | "\(.input) \(.output) \(.cacheRead)"' <<<"$OUT")"
assert_eq "antigravity stats cost is tokens times list price" "1.275" \
  "$(jq -r '.models[] | select(.priced) | .costUsd' <<<"$OUT")"
assert_eq "antigravity stats marks an unlisted model unpriced" "gemini-x" "$(jq -r '.unpriced | join(",")' <<<"$OUT")"
assert_eq "antigravity stats reports the start and minutes" "2026-11-15T01:10:00Z 2" \
  "$(jq -r '"\(.startedAt) \(.minutes)"' <<<"$OUT")"
OUT="$(bash "$RUNSTATS" . --provider antigravity --match task_missing)"
assert_eq "antigravity stats with no transcript exits 0 with zeros" "0" "$(jq -r '.tokens' <<<"$OUT")"
assert_eq "stats with no log says unknown instead of zero" "1 0" \
  "$(jq -r '.markdown' <<<"$OUT" | grep -c 'cost are unknown') $(jq -r '.markdown' <<<"$OUT" | grep -c 'Tokens |')"
OUT="$(bash "$RUNSTATS" . --provider antigravity --match task_aaa | jq -r '.markdown')"
assert_eq "stats comment is a Jira table with no markdown separator row" "1 0" \
  "$(grep -cxF '||Item||Value||' <<<"$OUT") $(grep -c -- '---' <<<"$OUT")"
# Without the override the script also reads the data folder Orca gives each worker.
AGY_HOME="$STUB_DIR/agy-home"
mkdir -p "$AGY_HOME/Library/Application Support/orca/agy-sessions/s1"
cp -R "$BOARD_ANTIGRAVITY_BRAIN" "$AGY_HOME/Library/Application Support/orca/agy-sessions/s1/brain"
OUT="$(env -u BOARD_ANTIGRAVITY_BRAIN HOME="$AGY_HOME" bash "$RUNSTATS" . --provider antigravity --match task_bbb)"
assert_eq "antigravity stats reads the folder Orca gives each worker" "5016" "$(jq -r '.tokens' <<<"$OUT")"
bash "$RUNSTATS" . --provider antigravity >/dev/null 2>&1; CODE=$?
assert_eq "antigravity stats without --match exits 2" "2" "$CODE"
export BOARD_ANTIGRAVITY_BRAIN="$FIX/agy-none"

FIELDS='[{"id":"customfield_1","name":"Agent minutes","custom":true},
  {"id":"customfield_2","name":"Agent tokens","custom":true},
  {"id":"customfield_3","name":"Agent cost USD","custom":true}]'
FIELDS="$(jq -c . <<<"$FIELDS")"
RUN='{"minutes":10,"tokens":100,"costUsd":1.5,"markdown":"Agent run table"}'
reset_curl "200|$FIELDS" '200|{"fields":{"customfield_1":5}}' '200|{"fields":{"customfield_2":null}}' \
  '200|{"fields":{}}' '204|' '404|{}' '204|' '201|{}'
printf '%s' "$RUN" | bash "$TICKET" stats BM-1; CODE=$?
assert_eq "ticket stats succeeds" "0" "$CODE"
assert_eq "ticket stats adds to the existing field values" \
  '{"fields":{"customfield_1":15,"customfield_2":100,"customfield_3":1.5}}' \
  "$(grep '^PUT .*issue/BM-1 ' "$STUB_DIR/curl-calls" | sed 's/^PUT [^ ]* //')"
assert_eq "ticket stats posts the markdown comment" "1" "$(grep -c 'comment .*Agent run table' "$STUB_DIR/curl-calls")"
reset_curl '200|[]' '404|{}' '204|' '201|{}'
OUT="$(printf '%s' "$RUN" | bash "$TICKET" stats BM-1 2>&1)"; CODE=$?
assert_eq "ticket stats with no fields still comments and warns" "0 1 0" \
  "$CODE $(grep -c 'board-setup --stats-fields' <<<"$OUT") $(grep -c '^PUT .*issue/BM-1 ' "$STUB_DIR/curl-calls")"
reset_curl '200|[]'
printf 'nope' | bash "$TICKET" stats BM-1 >/dev/null 2>&1
assert_eq "ticket stats rejects input that is not run stats" "2" "$?"

# Agent models field, the agent.runs property, --model and runs.
FIELDS4="$(jq -c '. + [{"id":"customfield_4","name":"Agent models","custom":true}]' <<<"$FIELDS")"
RUN2='{"startedAt":"2026-11-10T06:00:00.000Z","provider":"claude","minutes":10,"tokens":100,"costUsd":1.5,
  "markdown":"Agent run table","models":[
  {"model":"claude-sonnet-5-5","label":"claude:sonnet-5.5","input":60,"output":30,"cacheRead":10,"cacheWrite":0,
   "costUsd":1.2,"priced":true},
  {"model":"<synthetic>","label":"claude:-synthetic-","input":0,"output":0,"cacheRead":0,"cacheWrite":0,
   "costUsd":0,"priced":false}]}'
reset_curl "200|$FIELDS4" '200|{"fields":{"customfield_1":5}}' '200|{"fields":{}}' '200|{"fields":{}}' '204|' \
  '200|{"fields":{"customfield_4":["claude:haiku-5.5","claude:sonnet-5.5"]}}' '204|' \
  '200|{"key":"agent.runs","value":[{"old":1}]}' '204|' '201|{}'
printf '%s' "$RUN2" | bash "$TICKET" stats BM-1 >/dev/null 2>&1; CODE=$?
assert_eq "ticket stats succeeds with the models field" "0" "$CODE"
assert_eq "ticket stats merges model labels without duplicates" \
  '{"fields":{"customfield_4":["claude:haiku-5.5","claude:sonnet-5.5"]}}' \
  "$(grep '^PUT .*issue/BM-1 ' "$STUB_DIR/curl-calls" | tail -n 1 | sed 's/^PUT [^ ]* //')"
PROP="$(grep '^PUT .*properties/agent.runs' "$STUB_DIR/curl-calls" | sed 's/^PUT [^ ]* //')"
assert_eq "ticket stats keeps old runs and appends the new one" "2 claude:sonnet-5.5 1.5" \
  "$(jq -r '"\(length) \(.[-1].models[0].label) \(.[-1].costUsd)"' <<<"$PROP")"
assert_eq "ticket stats drops zero-usage models from the run" "1" "$(jq -r '.[-1].models | length' <<<"$PROP")"
assert_eq "ticket stats stores the run start" "2026-11-10T06:00:00.000Z" "$(jq -r '.[-1].startedAt' <<<"$PROP")"

BIG="$(jq -nc '[range(0; 40) | {n: ., pad: ("x" * 1000)}]')"
reset_curl "200|$FIELDS" '200|{"fields":{}}' '200|{"fields":{}}' '200|{"fields":{}}' '204|' \
  "200|{\"key\":\"agent.runs\",\"value\":$BIG}" '204|' '201|{}'
printf '%s' "$RUN" | bash "$TICKET" stats BM-1 >/dev/null 2>&1
PROP="$(grep '^PUT .*properties/agent.runs' "$STUB_DIR/curl-calls" | sed 's/^PUT [^ ]* //')"
assert_eq "ticket stats trims old runs under 30 KB and marks it" "true 1" \
  "$(jq -r '"\(.[0].truncated) \(if (tojson | length) <= 30000 then 1 else 0 end)"' <<<"$PROP")"

reset_curl "200|$FIELDS" '200|{"fields":{}}' '200|{"fields":{}}' '200|{"fields":{}}' '204|' '500|{}' '201|{}'
OUT="$(printf '%s' "$RUN" | bash "$TICKET" stats BM-1 2>&1)"; CODE=$?
assert_eq "an unreadable agent.runs never fails stats and is not overwritten" "0 0 1" \
  "$CODE $(grep -c '^PUT .*properties/agent.runs' "$STUB_DIR/curl-calls") $(grep -c 'comment' "$STUB_DIR/curl-calls")"

reset_curl "200|$FIELDS4" '200|{"fields":{"customfield_4":null}}' '204|' '404|{}' '204|'
OUT="$(bash "$TICKET" stats BM-1 --model opencode:deepseek-v4.1-flash --model codex:sol </dev/null 2>&1)"; CODE=$?
assert_eq "stats --model succeeds without stdin" "0" "$CODE"
assert_eq "stats --model adds the labels" '{"fields":{"customfield_4":["codex:sol","opencode:deepseek-v4.1-flash"]}}' \
  "$(grep '^PUT .*issue/BM-1 ' "$STUB_DIR/curl-calls" | sed 's/^PUT [^ ]* //')"
PROP="$(grep '^PUT .*properties/agent.runs' "$STUB_DIR/curl-calls" | sed 's/^PUT [^ ]* //')"
assert_eq "stats --model writes a run with unknown numbers" "1 null null opencode:deepseek-v4.1-flash" \
  "$(jq -r '"\(length) \(.[0].minutes) \(.[0].costUsd) \(.[0].models[0].label)"' <<<"$PROP")"
assert_eq "stats --model posts no comment and no total" "0" "$(grep -c 'comment\|customfield_1' "$STUB_DIR/curl-calls")"
bash "$TICKET" stats BM-1 --model "bad model" </dev/null >/dev/null 2>&1
assert_eq "stats rejects a --model that is not provider:model" "2" "$?"

reset_curl '404|{}'
assert_eq "runs prints [] when the ticket has none" "[]" "$(bash "$TICKET" runs BM-1)"
reset_curl '200|{"key":"agent.runs","value":[{"provider":"claude"}]}'
assert_eq "runs prints the stored runs" '[{"provider":"claude"}]' "$(bash "$TICKET" runs BM-1)"
reset_curl '500|{}'
bash "$TICKET" runs BM-1 >/dev/null 2>&1
assert_eq "runs fails on a Jira error" "2" "$?"

SETUP_FIELDS='[{"id":"customfield_9","name":"Auto merge","custom":true},
  {"id":"customfield_2","name":"Agent tokens","custom":true},
  {"id":"customfield_3","name":"Agent cost USD","custom":true}]'
reset_curl "200|$(jq -c . <<<"$SETUP_FIELDS")" '200|{"values":[{"id":10068}]}' \
  '201|{"id":"customfield_11"}' '200|[{"id":7}]' '200|{}' '200|[{"id":7}]' '200|{}' '200|[{"id":7}]' '200|{}' \
  '201|{"id":"customfield_12"}' '200|[{"id":7}]' '200|{}'
OUT="$(bash "$SETUP" --stats-fields 2>&1)"; CODE=$?
assert_eq "setup --stats-fields creates the missing fields and adds all four to the screen" "0 1 1 4" \
  "$CODE $(grep -c 'created field Agent minutes' <<<"$OUT") $(grep -c 'created field Agent models' <<<"$OUT") \
$(grep -c 'POST .*screens/10068/tabs/7/fields' "$STUB_DIR/curl-calls")"
assert_eq "setup creates Agent models as a searchable Labels field" "1" \
  "$(grep -c 'POST .*/rest/api/2/field {.*Agent models.*customfieldtypes:labels.*labelsearcher' "$STUB_DIR/curl-calls")"

# The plan gate uses an isolated working directory and fake Jira comments.
PLAN_GATE="$REPO/skills/gd-board-worker/scripts/board-plan-check"
PLAN_DIR="$STUB_DIR/work/docs/plans"
mkdir -p "$PLAN_DIR"
# A pick-provider score table (JSON-escaped newlines) that a dispatch comment must hold.
SCORE_TABLE='| Provider | Score | Result |\n|---|---|---|\n| codex | 2 | chosen |'
# Runs the gate from the fake repository and captures its result and one-line diagnostic.
run_plan_gate() {
  ERR="$(cd "$STUB_DIR/work" && bash "$PLAN_GATE" BM-1 2>&1)"; CODE=$?
}
run_plan_gate
assert_eq "missing plan blocks" "1 1" "$CODE $(grep -c . <<<"$ERR")"
printf 'Ticket: BM-12\n### Task 1: One (mechanical)\n' >"$PLAN_DIR/test.md"
run_plan_gate
assert_eq "another ticket's plan blocks" "1" "$CODE"
printf 'Ticket: BM-1\n### Task 1: One\n' >"$PLAN_DIR/test.md"
run_plan_gate
assert_eq "untagged task blocks" "1" "$CODE"
printf 'Ticket: BM-1\n### Task 1: One (mechanical)\n' >"$PLAN_DIR/test.md"
run_plan_gate
assert_eq "one tagged task needs no comment" "0" "$CODE"
printf '### Task 2: Two (judgment)\n' >>"$PLAN_DIR/test.md"
reset_curl '200|{"comments":[],"startAt":0,"maxResults":100,"total":0}'
run_plan_gate
assert_eq "two tasks need a dispatch comment" "1" "$CODE"
reset_curl '200|{"comments":[{"body":"Dispatch: selected"}],"total":1}'
run_plan_gate
assert_eq "dispatch comment without the score table blocks" "1" "$CODE"
reset_curl "200|{\"comments\":[{\"body\":\"Dispatch: selected\\n$SCORE_TABLE\"}],\"total\":1}"
run_plan_gate
assert_eq "dispatch comment with the score table passes" "0" "$CODE"
reset_curl '200|{"comments":[{"body":"other"}],"startAt":0,"maxResults":1,"total":2}' \
  "200|{\"comments\":[{\"body\":\"Dispatch: selected\\n$SCORE_TABLE\"}],\"startAt\":1,\"maxResults\":1,\"total\":2}"
run_plan_gate
assert_eq "later comment pages are checked" "0" "$CODE"
reset_curl '500|{}'
run_plan_gate
assert_eq "unreadable comments block with one line" "1 1" "$CODE $(grep -c . <<<"$ERR")"
printf '### Task 3: Three\n' >>"$PLAN_DIR/test.md"
run_plan_gate
assert_eq "any untagged task blocks" "1" "$CODE"

if [ "$FAILS" -eq 0 ]; then echo "All gd-board-worker tests passed"; fi
exit "$FAILS"

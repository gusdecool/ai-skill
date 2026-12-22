#!/usr/bin/env bash
# Tests for skills/gd-load-balancer/scripts/pick-provider, against a stub orca and a fixed clock.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PICK="$REPO/skills/gd-load-balancer/scripts/pick-provider"
STUB_DIR="$(mktemp -d)"
FAILS=0
NOW=1000000000000
MIN=60000

# Removes the stub output directory.
# shellcheck disable=SC2317,SC2329 # invoked by the EXIT trap
cleanup() { rm -rf "$STUB_DIR"; }
trap cleanup EXIT

# Records a failure when two values differ.
assert_eq() {
  if [ "$2" != "$3" ]; then echo "FAIL: $1 (expected '$2', got '$3')"; FAILS=$((FAILS + 1)); else echo "ok: $1"; fi
}

cat >"$STUB_DIR/orca" <<'STUB'
#!/usr/bin/env bash
# Test stub for orca: "account list" prints $ACCOUNTS_FIXTURE.
[ "$1 $2" = "account list" ] && cat "$ACCOUNTS_FIXTURE"
STUB
chmod +x "$STUB_DIR/orca"

# Prints one quota window as JSON. Args: usedPercent, windowMinutes, minutes left.
win() { echo "{\"usedPercent\":$1,\"windowMinutes\":$2,\"resetsAt\":$((NOW + $3 * MIN))}"; }

# The BM-55 case: claude weekly 79 (reserved), codex 62 / 58, opencodeGo 0 / 0 / 0, antigravity weekly 6.
# Scores use the weekly window only: codex about 207, antigravity about 158, OpenCode Go about 105.
cat >"$STUB_DIR/bm55.json" <<JSON
{"result":{"rateLimits":{
  "claude":{"status":"ok","session":$(win 20 300 120),"weekly":$(win 79 10080 6000)},
  "codex":{"status":"ok","session":$(win 62 300 90),"weekly":$(win 58 10080 2040)},
  "antigravity":{"status":"ok","session":$(win 0 300 100),"weekly":$(win 6 10080 6000)},
  "opencodeGo":{"status":"ok","session":$(win 0 300 240),"weekly":$(win 0 10080 9600),"monthly":$(win 0 43200 14700)}}}}
JSON

cat >"$STUB_DIR/models.md" <<'TABLE'
# Fixture

| Provider | Low | Mid | High | Ultra |
|---|---|---|---|---|
| Claude | Haiku 5.5 | Sonnet 5.5 | Opus 5.5 | Fable 5.2 |
| Claude (via Antigravity) | none | Sonnet 5.5 | Opus 5.5 | none |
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
| antigravity3p | antigravity | Claude (via Antigravity) |
| opencodeGo | opencode | DeepSeek, Kimi |

## Launch IDs

| Provider | Model | Launch id |
|---|---|---|
| Claude | Haiku 5.5 | `claude-haiku-5-5` |
| Claude | Sonnet 5.5 | `claude-sonnet-5-5` |
| Claude | Opus 5.5 | `claude-opus-5-5` |
| Claude | Fable 5.2 | `claude-fable-5-2` |
| Claude (via Antigravity) | Sonnet 5.5 | `claude-sonnet-5-5` |
| Claude (via Antigravity) | Opus 5.5 | `claude-opus-5-5` |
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
export MODELS_FILE="$STUB_DIR/models.md"

# Runs pick-provider against a fixture, storing stdout in OUT and the exit code in CODE.
run() {
  OUT="$(HOME="$STUB_DIR/home" ACCOUNTS_FIXTURE="$1" ORCA_BIN="$STUB_DIR/orca" NOW_MS=$NOW \
    bash "$PICK" "${@:2}" 2>"$STUB_DIR/stderr")"
  CODE=$?
}

run "$STUB_DIR/bm55.json" --reserved claude
assert_eq "BM-55 chooses codex by weekly urgency" "codex" "$(jq -r .chosen <<<"$OUT")"
assert_eq "BM-55 exits 0" "0" "$CODE"
assert_eq "claude weekly 79 is skipped as reserved" "weekly 79 >= 50 (reserved)" \
  "$(jq -r '.providers[] | select(.provider == "claude") | .reason' <<<"$OUT")"
assert_eq "opencodeGo is eligible but scores below codex" "true" \
  "$(jq '([.providers[] | select(.provider == "opencodeGo")][0].score)
    < ([.providers[] | select(.provider == "codex")][0].score)' <<<"$OUT")"
assert_eq "the score is the weekly urgency, not the higher session urgency" "true" \
  "$(jq '[.providers[] | select(.provider == "antigravity")][0] | .score == .windows[1].urgency
    and .windows[0].urgency > .windows[1].urgency' <<<"$OUT")"
assert_eq "the table has a row per provider" "7" "$(jq -r .table <<<"$OUT" | wc -l | tr -d ' ')"
assert_eq "missing 3p bucket on old Orca is skipped" "no 3p bucket" \
  "$(jq -r '.providers[] | select(.provider == "antigravity3p") | .reason' <<<"$OUT")"
assert_eq "the table marks the chosen row" "1" "$(jq -r .table <<<"$OUT" | grep -c '| chosen |')"

run "$STUB_DIR/bm55.json" --reserved none
assert_eq "without a reserved provider claude weekly 79 is under 90" "false" \
  "$(jq '[.providers[] | select(.provider == "claude")][0].skipped' <<<"$OUT")"

# Parallel tasks: each --bump adds 5 session points to that provider.
run "$STUB_DIR/bm55.json" --reserved claude --bump opencodeGo --bump opencodeGo
assert_eq "two bumps move opencodeGo session to 10" "10" \
  "$(jq '[.providers[] | select(.provider == "opencodeGo")][0].windows[0].usedPercent' <<<"$OUT")"

assert_eq "two bumps move opencodeGo weekly to 10" "10" \
  "$(jq '[.providers[] | select(.provider == "opencodeGo")][0].windows[1].usedPercent' <<<"$OUT")"

run "$STUB_DIR/bm55.json" --reserved claude --exclude codex
assert_eq "an excluded provider is skipped, the next best wins" "antigravity excluded" \
  "$(jq -r '.chosen' <<<"$OUT") $(jq -r '[.providers[] | select(.provider == "codex")][0].reason' <<<"$OUT")"

# A worker whose session is at 90 is not eligible, even with the best weekly score.
jq '.result.rateLimits.codex.session.usedPercent = 90' "$STUB_DIR/bm55.json" >"$STUB_DIR/session90.json"
run "$STUB_DIR/session90.json" --reserved claude
assert_eq "worker session 90 is skipped, antigravity wins" "antigravity session 90 >= 90" \
  "$(jq -r '.chosen' <<<"$OUT") $(jq -r '[.providers[] | select(.provider == "codex")][0].reason' <<<"$OUT")"

# timeLeftFraction never goes below 0.05: a window about to reset does not give an unbounded score.
jq '.result.rateLimits.codex.session.resetsAt = 1000000001000' "$STUB_DIR/bm55.json" >"$STUB_DIR/floor.json"
run "$STUB_DIR/floor.json" --reserved claude
assert_eq "the time fraction has a floor of 0.05" "0.05" \
  "$(jq '[.providers[] | select(.provider == "codex")][0].windows[0].timeLeftFraction' <<<"$OUT")"

# A window with resetsAt null (e.g. an unused 0% session window) uses a full time fraction of 1 instead of failing.
jq '.result.rateLimits.claude.session = {"usedPercent":0,"windowMinutes":300,"resetsAt":null}' \
  "$STUB_DIR/bm55.json" >"$STUB_DIR/null-reset.json"
run "$STUB_DIR/null-reset.json" --reserved claude
null_tlf="$(jq '[.providers[] | select(.provider == "claude")][0].windows[0].timeLeftFraction' <<<"$OUT")"
assert_eq "null resetsAt succeeds and uses timeLeftFraction 1" "0 codex 1" \
  "$CODE $(jq -r '.chosen' <<<"$OUT") $null_tlf"

# A provider with no weekly window cannot be scored.
jq 'del(.result.rateLimits.antigravity.weekly)' "$STUB_DIR/bm55.json" >"$STUB_DIR/noweekly.json"
run "$STUB_DIR/noweekly.json" --reserved claude
assert_eq "no weekly window is skipped" "no weekly window" \
  "$(jq -r '[.providers[] | select(.provider == "antigravity")][0].reason' <<<"$OUT")"

# Scores within 5 percent tie and go to the reserved provider.
cat >"$STUB_DIR/tie.json" <<JSON
{"result":{"rateLimits":{
  "claude":{"status":"ok","session":$(win 40 300 150),"weekly":$(win 10 10080 5040)},
  "codex":{"status":"ok","session":$(win 50 300 150),"weekly":$(win 11 10080 5040)}}}}
JSON
run "$STUB_DIR/tie.json" --reserved claude
assert_eq "a tie goes to the reserved provider" "claude" "$(jq -r .chosen <<<"$OUT")"

# No worker eligible: the reserved provider takes the task while it is under 90 in every window.
jq '.result.rateLimits.claude.weekly.usedPercent = 80
  | .result.rateLimits.codex.session.usedPercent = 100
  | .result.rateLimits.antigravity.weekly.usedPercent = 100
  | .result.rateLimits.opencodeGo.weekly.usedPercent = 100' "$STUB_DIR/bm55.json" >"$STUB_DIR/fallback.json"
run "$STUB_DIR/fallback.json" --reserved claude --tier Mid
assert_eq "no worker eligible falls back to the reserved provider" "0 claude true claude-sonnet-5-5" \
  "$CODE $(jq -r '[.chosen, .fallback, .model] | join(" ")' <<<"$OUT")"
assert_eq "the table marks the fallback" "1" "$(jq -r .table <<<"$OUT" | grep -c 'chosen (fallback')"
jq '.result.rateLimits.claude.weekly.usedPercent = 92' "$STUB_DIR/fallback.json" >"$STUB_DIR/fallback92.json"
run "$STUB_DIR/fallback92.json" --reserved claude
assert_eq "no fallback when the reserved provider is at 90 or more" "1 null" "$CODE $(jq -r .chosen <<<"$OUT")"
run "$STUB_DIR/bm55.json" --reserved claude
assert_eq "no fallback while a worker is eligible" "false" "$(jq .fallback <<<"$OUT")"

# Nothing eligible exits 1 and reports the earliest reset.
jq '.result.rateLimits |= with_entries(.value.status = "error")' "$STUB_DIR/bm55.json" >"$STUB_DIR/none.json"
run "$STUB_DIR/none.json" --reserved claude
assert_eq "no eligible provider exits 1" "1 null" "$CODE $(jq -r .chosen <<<"$OUT")"

# The orchestrator check looks only at the reserved provider with 90 in every window.
run "$STUB_DIR/bm55.json" --reserved claude --orchestrator
assert_eq "orchestrator mode picks claude at weekly 79 (pause check is 90)" "claude" "$(jq -r .chosen <<<"$OUT")"

# A missing --reserved is a usage error, so the caller cannot skip naming its provider.
run "$STUB_DIR/bm55.json"
assert_eq "missing --reserved exits 2" "2" "$CODE"

# Tier resolution adds launch details while preserving quota selection.
run "$STUB_DIR/bm55.json" --reserved claude --tier Mid
assert_eq "Mid picks the scored provider and its launch details" \
  "0 codex gpt-6.1-sol codex Mid" \
  "$CODE $(jq -r '[.chosen, .model, .agent, .tier] | join(" ")' <<<"$OUT")"
run "$STUB_DIR/bm55.json" --reserved claude --tier Low
assert_eq "Low skips antigravity without a usable model" "no Low model" \
  "$(jq -r '.providers[] | select(.provider == "antigravity") | .reason' <<<"$OUT")"
run "$STUB_DIR/bm55.json" --reserved claude --tier High
assert_eq "High requires approval" "2" "$CODE"
assert_eq "High refusal asks for the user's OK" "1" "$(grep -c "needs the user's OK" "$STUB_DIR/stderr")"
run "$STUB_DIR/bm55.json" --reserved claude --tier High --allow-high
assert_eq "approved High resolves its model, workers have none so the reserved provider falls back" \
  "0 no High model claude-opus-5-5" \
  "$CODE $(jq -r '.providers[] | select(.provider == "codex") | .reason' <<<"$OUT") $(jq -r .model <<<"$OUT")"
run "$STUB_DIR/bm55.json" --reserved claude
assert_eq "without a tier no model is added" "false" "$(jq 'has("model")' <<<"$OUT")"
run "$STUB_DIR/bm55.json" --reserved claude --tier bogus
assert_eq "unknown tier exits 2" "2" "$CODE"
run "$STUB_DIR/bm55.json" --reserved claude --tier High --orchestrator
assert_eq "orchestrator ignores the tier" "0 claude false" \
  "$CODE $(jq -r '.chosen + " " + (has("model") | tostring)' <<<"$OUT")"
MODELS_FILE="$STUB_DIR/missing.md" run "$STUB_DIR/bm55.json" --reserved claude --tier Mid
assert_eq "unreadable model table exits 2" "2" "$CODE"

# Config: user cutoffs (fractions of used quota, applied to every window).
cfg() { echo "$1" >"$STUB_DIR/cfg.json"; }
reason() { jq -r --arg p "$1" '.providers[] | select(.provider == $p) | .reason' <<<"$OUT"; }

cfg '{"main_cutoff":0.15}'
run "$STUB_DIR/bm55.json" --reserved claude --config "$STUB_DIR/cfg.json"
assert_eq "main_cutoff 0.15 skips claude at session 20" "session 20 >= 15, weekly 79 >= 15 (config)" "$(reason claude)"

run "$STUB_DIR/bm55.json" --reserved codex --config "$STUB_DIR/cfg.json"
assert_eq "main_cutoff 0.15 applies to whichever --reserved provider runs" \
  "session 62 >= 15, weekly 58 >= 15 (config)" "$(reason codex)"

run "$STUB_DIR/bm55.json" --reserved none --config "$STUB_DIR/cfg.json"
assert_eq "main_cutoff ignored when --reserved is none" "null" "$(reason claude)"

cfg '{"main_cutoff":0.9}'
run "$STUB_DIR/bm55.json" --reserved claude --config "$STUB_DIR/cfg.json"
assert_eq "main_cutoff 0.9 lifts the reserved 50 cutoff" "null" "$(reason claude)"

cfg '{"main_cutoff":0.15}'
run "$STUB_DIR/bm55.json" --reserved claude --orchestrator --config "$STUB_DIR/cfg.json"
assert_eq "main_cutoff does not change the 90 pause check" "claude" "$(jq -r .chosen <<<"$OUT")"

cfg '{"main_orchestrator":"claude","main_cutoff":0.15}'
run "$STUB_DIR/bm55.json" --reserved codex --config "$STUB_DIR/cfg.json"
assert_eq "legacy main_orchestrator emits deprecation warning" "1" "$(jq '.warnings | length' <<<"$OUT")"
assert_eq "legacy main_orchestrator still applies main_cutoff to --reserved" \
  "session 62 >= 15, weekly 58 >= 15 (config)" "$(reason codex)"

cfg '{"workers":[{"provider":"opencodeGo","cutoff":0},{"provider":"codex","cutoff":0.6,"reason":"x"}]}'
run "$STUB_DIR/bm55.json" --reserved claude --config "$STUB_DIR/cfg.json"
assert_eq "worker cutoff 0 skips even an unused provider" "session 0 >= 0, weekly 0 >= 0, monthly 0 >= 0 (config)" \
  "$(reason opencodeGo)"
assert_eq "worker cutoff 0.6 skips codex session 62" "session 62 >= 60 (config)" "$(reason codex)"
assert_eq "an unlisted worker keeps the defaults" "null" "$(reason antigravity)"

cfg '{"workers":[{"provider":"claude","cutoff":0.07}]}'
run "$STUB_DIR/bm55.json" --reserved none --config "$STUB_DIR/cfg.json"
assert_eq "a fraction like 0.07 becomes 7 exactly" "session 20 >= 7, weekly 79 >= 7 (config)" "$(reason claude)"

run "$STUB_DIR/bm55.json" --reserved claude
assert_eq "no default config file means defaults" "0" "$CODE"

mkdir -p "$STUB_DIR/home/.config/load-balancer"
echo '{"workers":[{"provider":"codex","cutoff":0.5}]}' >"$STUB_DIR/home/.config/load-balancer/config.json"
run "$STUB_DIR/bm55.json" --reserved claude
assert_eq "the default path config is read" "session 62 >= 50, weekly 58 >= 50 (config)" "$(reason codex)"
rm -r "${STUB_DIR:?}/home"

for bad in '{not json' '{"workers":[{"provider":"opencode","cutoff":0.5}]}' \
  '{"workers":[{"provider":"codex","cutoff":50}]}' '{"main_cutoff":50}' '{"workers":{}}'; do
  cfg "$bad"
  run "$STUB_DIR/bm55.json" --reserved claude --config "$STUB_DIR/cfg.json"
  assert_eq "bad config exits 2: $bad" "2" "$CODE"
done
run "$STUB_DIR/bm55.json" --reserved claude --config "$STUB_DIR/missing.json"
assert_eq "an explicit missing config path exits 2" "2" "$CODE"

# Antigravity 3p ("Claude and GPT models") bucket tests.
# Prints one bucket object. Args: id, usedPercent, windowMinutes, minutesLeft (or "null" for resetsAt null).
bucket() {
  local reset="null"
  [ "$4" = "null" ] || reset="$((NOW + $4 * MIN))"
  echo "{\"id\":\"$1\",\"usedPercent\":$2,\"windowMinutes\":$3,\"resetsAt\":$reset}"
}

# Gemini 99% + 3p 0% (resetsAt null) -> picks antigravity3p for Mid with agent=antigravity, model=claude-sonnet-5-5.
cat >"$STUB_DIR/agy3p.json" <<JSON
{"result":{"rateLimits":{
  "claude":{"status":"ok","session":$(win 20 300 120),"weekly":$(win 79 10080 6000)},
  "codex":{"status":"ok","session":$(win 95 300 90),"weekly":$(win 58 10080 2040)},
  "antigravity":{"status":"ok","session":$(win 32 300 100),"weekly":$(win 99 10080 6000),
    "buckets":[$(bucket gemini-weekly 99 10080 6000),$(bucket gemini-5h 32 300 100),
      $(bucket 3p-weekly 0 10080 null),$(bucket 3p-5h 0 300 null)]},
  "opencodeGo":{"status":"ok","session":$(win 95 300 240),"weekly":$(win 0 10080 9600),
    "monthly":$(win 0 43200 14700)}}}}
JSON
run "$STUB_DIR/agy3p.json" --reserved claude --tier Mid
assert_eq "Gemini 99% + 3p 0% picks antigravity3p for Mid" \
  "0 antigravity3p antigravity claude-sonnet-5-5 100 1" \
  "$CODE $(jq -r '[.chosen, .agent, .model] | join(" ")' <<<"$OUT") \
$(jq -r '[.providers[] | select(.provider == "antigravity3p")][0] | "\(.score) \(.windows[1].timeLeftFraction)"' \
<<<"$OUT")"
assert_eq "Gemini 99% is skipped while 3p is chosen" "weekly 99 >= 90" "$(reason antigravity)"

# Both Gemini and 3p ok -> higher weekly urgency score wins.
cat >"$STUB_DIR/agy-both.json" <<JSON
{"result":{"rateLimits":{
  "claude":{"status":"ok","session":$(win 20 300 120),"weekly":$(win 79 10080 6000)},
  "antigravity":{"status":"ok","session":$(win 5 300 100),"weekly":$(win 10 10080 5040),
    "buckets":[$(bucket gemini-weekly 10 10080 5040),$(bucket gemini-5h 5 300 100),
      $(bucket 3p-weekly 20 10080 2520),$(bucket 3p-5h 10 300 150)]}}}}
JSON
run "$STUB_DIR/agy-both.json" --reserved claude --tier Mid
# Gemini: 90 / 0.5 = 180; 3p: 80 / 0.25 = 320 -> antigravity3p wins.
assert_eq "both ok: higher score wins (antigravity3p 320 > antigravity 180)" "0 antigravity3p" \
  "$CODE $(jq -r .chosen <<<"$OUT")"

jq '.result.rateLimits.antigravity.buckets = [
    {"id":"gemini-weekly","usedPercent":10,"windowMinutes":10080,"resetsAt":'"$((NOW + 5040 * MIN))"'},
    {"id":"gemini-5h","usedPercent":5,"windowMinutes":300,"resetsAt":'"$((NOW + 100 * MIN))"'},
    {"id":"3p-weekly","usedPercent":50,"windowMinutes":10080,"resetsAt":'"$((NOW + 9000 * MIN))"'},
    {"id":"3p-5h","usedPercent":10,"windowMinutes":300,"resetsAt":'"$((NOW + 150 * MIN))"'}]' \
  "$STUB_DIR/agy-both.json" >"$STUB_DIR/agy-gemini-wins.json"
run "$STUB_DIR/agy-gemini-wins.json" --reserved claude --tier Mid
assert_eq "both ok: higher score wins (antigravity 180 > antigravity3p)" "0 antigravity" \
  "$CODE $(jq -r .chosen <<<"$OUT")"

# 3p buckets missing (buckets array only has gemini) -> antigravity3p skipped, run succeeds.
jq '.result.rateLimits.antigravity.buckets |= map(select(.id | startswith("gemini")))' \
  "$STUB_DIR/agy-both.json" >"$STUB_DIR/agy-no3p.json"
run "$STUB_DIR/agy-no3p.json" --reserved claude --tier Mid
assert_eq "3p buckets missing is skipped and Gemini still wins" "0 antigravity no 3p bucket" \
  "$CODE $(jq -r .chosen <<<"$OUT") $(reason antigravity3p)"

# Low tier skips antigravity3p; approved High picks claude-opus-5-5; Ultra skips antigravity3p.
run "$STUB_DIR/agy3p.json" --reserved claude --tier Low
assert_eq "Low tier skips antigravity3p" "no Low model" "$(reason antigravity3p)"
run "$STUB_DIR/agy3p.json" --reserved claude --tier High --allow-high
assert_eq "approved High picks antigravity3p with claude-opus-5-5" "0 antigravity3p antigravity claude-opus-5-5" \
  "$CODE $(jq -r '[.chosen, .agent, .model] | join(" ")' <<<"$OUT")"
run "$STUB_DIR/agy3p.json" --reserved claude --tier Ultra --allow-high
assert_eq "Ultra tier skips antigravity3p" "no Ultra model" "$(reason antigravity3p)"

# --bump antigravity3p adds 5 points to both 3p-5h (session) and 3p-weekly (weekly).
run "$STUB_DIR/agy3p.json" --reserved claude --bump antigravity3p --bump antigravity3p
assert_eq "two bumps move antigravity3p session and weekly to 10" "10 10" \
  "$(jq -r '[.providers[] | select(.provider == "antigravity3p")][0] |
    "\(.windows[0].usedPercent) \(.windows[1].usedPercent)"' <<<"$OUT")"

# --exclude and --reserved accept antigravity3p.
run "$STUB_DIR/agy3p.json" --reserved claude --exclude antigravity3p
assert_eq "--exclude antigravity3p skips it" "excluded" "$(reason antigravity3p)"
run "$STUB_DIR/agy-gemini-wins.json" --reserved antigravity3p
assert_eq "--reserved antigravity3p applies 50% reserved cutoff" "weekly 50 >= 50 (reserved)" \
  "$(reason antigravity3p)"

# Config cutoff for antigravity3p and 3p-5h session gating.
cfg '{"workers":[{"provider":"antigravity3p","cutoff":0.15}]}'
run "$STUB_DIR/agy-both.json" --reserved claude --config "$STUB_DIR/cfg.json"
assert_eq "config cutoff 0.15 skips antigravity3p at weekly 20" "weekly 20 >= 15 (config)" \
  "$(reason antigravity3p)"
jq '.result.rateLimits.antigravity.buckets |= map(if .id == "3p-5h" then .usedPercent = 90 else . end)' \
  "$STUB_DIR/agy3p.json" >"$STUB_DIR/agy3p-5h90.json"
run "$STUB_DIR/agy3p-5h90.json" --reserved claude --tier Mid
assert_eq "3p-5h at 90 gates antigravity3p" "session 90 >= 90" "$(reason antigravity3p)"

[ "$FAILS" -eq 0 ] && echo "Load balancer tests passed"
exit "$FAILS"

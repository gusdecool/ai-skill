#!/usr/bin/env bash
# Tests for gd-git-workflow's git-cleanup against throwaway git repos, with gh and board-ticket-cli replaced by fakes
# that read files, so no live GitHub or Jira API is called.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO/skills/gd-git-workflow/scripts/git-cleanup"
WORK="$(cd "$(mktemp -d)" && pwd -P)"
FAILS=0

# Removes the temp directory.
# shellcheck disable=SC2317,SC2329 # invoked by the EXIT trap
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

# Records a failure when two values differ.
assert_eq() {
  if [ "$2" != "$3" ]; then echo "FAIL: $1 (expected '$2', got '$3')"; FAILS=$((FAILS + 1)); else echo "ok: $1"; fi
}

# Fake gh: `gh pr list --head <b>` prints $WORK/pr/<b with / as _>, or fails when that file is missing.
# Fake board-ticket-cli: `status <key>` prints the status from $JIRA_DIR/<key>, or fails when the file is missing.
mkdir -p "$WORK/bin" "$WORK/pr" "$WORK/jira"
cat >"$WORK/bin/gh" <<'GH'
#!/usr/bin/env bash
b=""; while [ $# -gt 0 ]; do [ "$1" = --head ] && b="$2"; shift; done
f="$PWD_PR/${b//\//_}"
[ -f "$f" ] && cat "$f" || echo '[]'
GH
cat >"$WORK/bin/board-ticket-cli" <<'BT'
#!/usr/bin/env bash
[ "$1" = status ] || { echo "fake board-ticket-cli: bad args" >&2; exit 2; }
[ -f "$JIRA_DIR/$2" ] && cat "$JIRA_DIR/$2" || { echo "fake jira down" >&2; exit 2; }
BT
chmod +x "$WORK/bin/gh" "$WORK/bin/board-ticket-cli"
export PATH="$WORK/bin:$PATH" PWD_PR="$WORK/pr" ORCA_BIN="" JIRA_DIR="$WORK/jira"
export BOARD_TICKET_CLI="$WORK/bin/board-ticket-cli"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t

# Sets the fake PR list for a branch: state and head sha.
set_pr() { printf '[{"state":"%s","headRefOid":"%s"}]\n' "$2" "$3" >"$PWD_PR/${1//\//_}"; }
# Sets the fake Jira status for a ticket key.
set_jira() { printf '%s\n' "$2" >"$JIRA_DIR/$1"; }
# Commits a file on the checked-out branch of the given checkout.
commit() { echo "$2" >"$1/${2//\//_}"; git -C "$1" add -A; git -C "$1" commit -qm "$2"; }
# Prints "yes" when the local branch exists in the main checkout.
has_local() { git -C "$WORK/main" show-ref --verify -q "refs/heads/$1" && echo yes || echo no; }
# Prints "yes" when the branch exists on the origin.
has_remote() { git -C "$WORK/origin.git" show-ref --verify -q "refs/heads/$1" && echo yes || echo no; }

git init -q --bare -b main "$WORK/origin.git"
git clone -q "$WORK/origin.git" "$WORK/main" 2>/dev/null
commit "$WORK/main" base
git -C "$WORK/main" push -q origin main
git -C "$WORK/main" remote set-head origin main

# Makes a pushed branch with one commit, in its own worktree; prints nothing.
mk() {
  git -C "$WORK/main" worktree add -q -b "$1" "$WORK/wt-${1//\//_}" main
  commit "$WORK/wt-${1//\//_}" "$1-file"
  git -C "$WORK/wt-${1//\//_}" push -q -u origin "$1"
}
tip() { git -C "$WORK/main" rev-parse "$1"; }

# Tickets Done: merged (bm-301, bm-315-fix-login), closed (bm-302), dirty (bm-303), extra commit (bm-304).
mk bm-301;        set_pr bm-301 MERGED "$(tip bm-301)"; set_jira BM-301 Done
mk bm-302;        set_pr bm-302 CLOSED "$(tip bm-302)"; set_jira BM-302 Done
mk bm-303;        set_pr bm-303 MERGED "$(tip bm-303)"; set_jira BM-303 Done
echo x >"$WORK/wt-bm-303/untracked"
mk bm-304;        set_pr bm-304 MERGED "$(tip bm-304)"; set_jira BM-304 Done
commit "$WORK/wt-bm-304" more
mk bm-315-fix-login; set_pr bm-315-fix-login MERGED "$(tip bm-315-fix-login)"; set_jira BM-315 Done
# Tickets not Done or unreadable: In progress (bm-311), Jira down (bm-313).
mk bm-311;        set_pr bm-311 MERGED "$(tip bm-311)"; set_jira BM-311 "In progress"
mk bm-313;        set_pr bm-313 MERGED "$(tip bm-313)"    # no Jira file: read fails
# Branches with no Jira key: merged (feat/merged), closed (feat/closed), open (feat/open), no PR (feat/nopr).
mk feat/merged;   set_pr feat/merged MERGED "$(tip feat/merged)"
mk feat/closed;   set_pr feat/closed CLOSED "$(tip feat/closed)"
mk feat/open;     set_pr feat/open OPEN "$(tip feat/open)"
mk feat/nopr
git -C "$WORK/main" worktree add -q -b feat/unpushed "$WORK/wt-feat_unpushed" main
commit "$WORK/wt-feat_unpushed" unpushed; set_pr feat/unpushed CLOSED "$(tip feat/unpushed)"

OUT="$(cd "$WORK/main" && bash "$SCRIPT" --dry-run)"
assert_eq "dry run deletes nothing" "yes" "$(has_local bm-301)"
assert_eq "dry run says would delete Done ticket" "would delete bm-301 (merged)" "$(grep 'bm-301' <<<"$OUT")"
assert_eq "dry run keeps not-Done ticket" "kept bm-311: ticket BM-311 is In progress" "$(grep 'bm-311' <<<"$OUT")"
assert_eq "dry run keeps no-key branch" "kept feat/merged: no Jira ticket in the branch name; cannot confirm Done" \
  "$(grep 'feat/merged' <<<"$OUT")"

OUT="$(cd "$WORK/main" && bash "$SCRIPT")"
assert_eq "Done merged: local branch gone" "no" "$(has_local bm-301)"
assert_eq "Done merged: remote branch gone" "no" "$(has_remote bm-301)"
assert_eq "Done merged: worktree gone" "no" "$([ -d "$WORK/wt-bm-301" ] && echo yes || echo no)"
assert_eq "Done merged with description: deleted" "no" "$(has_local bm-315-fix-login)"
assert_eq "Done closed: local branch gone" "no" "$(has_local bm-302)"
assert_eq "Done closed: remote branch kept" "yes" "$(has_remote bm-302)"
assert_eq "Done but dirty: kept" "yes" "$(has_local bm-303)"
assert_eq "Done but extra commit: kept" "yes" "$(has_local bm-304)"
assert_eq "not-Done ticket: kept" "yes" "$(has_local bm-311)"
assert_eq "not-Done line names ticket and status" "kept bm-311: ticket BM-311 is In progress" \
  "$(grep 'bm-311' <<<"$OUT")"
assert_eq "unreadable Jira: kept" "yes" "$(has_local bm-313)"
assert_eq "unreadable line says why" "kept bm-313: Jira status unreadable for BM-313 (fake jira down)" \
  "$(grep 'bm-313' <<<"$OUT")"
assert_eq "no key merged: kept" "yes" "$(has_local feat/merged)"
assert_eq "no key line says cannot confirm Done" \
  "kept feat/merged: no Jira ticket in the branch name; cannot confirm Done" "$(grep 'feat/merged' <<<"$OUT")"
assert_eq "no key closed: kept" "yes" "$(has_local feat/closed)"
assert_eq "open: kept" "yes" "$(has_local feat/open)"
assert_eq "no PR: kept" "yes" "$(has_local feat/nopr)"
assert_eq "closed and unpushed: kept" "yes" "$(has_local feat/unpushed)"
assert_eq "default branch untouched" "yes" "$(has_local main)"
assert_eq "dirty line gives the reason" "kept bm-303: uncommitted changes in $WORK/wt-bm-303" \
  "$(grep 'bm-303' <<<"$OUT")"

# A merged branch with a Done ticket checked out in the main checkout: the main checkout moves to the default branch.
git -C "$WORK/main" switch -q -c bm-305
commit "$WORK/main" inmain; git -C "$WORK/main" push -q -u origin bm-305
set_pr bm-305 MERGED "$(tip bm-305)"; set_jira BM-305 Done
(cd "$WORK/main" && bash "$SCRIPT" >/dev/null)
assert_eq "main checkout switched to default" "main" "$(git -C "$WORK/main" branch --show-current)"
assert_eq "main checkout branch deleted" "no" "$(has_local bm-305)"

# Run from inside a worktree whose ticket is Done and PR merged: it keeps that worktree and says so.
set_jira BM-306 Done
git -C "$WORK/main" worktree add -q -b bm-306 "$WORK/wt-bm-306" main
commit "$WORK/wt-bm-306" inwt; git -C "$WORK/wt-bm-306" push -q -u origin bm-306
set_pr bm-306 MERGED "$(tip bm-306)"
OUT="$(cd "$WORK/wt-bm-306" && bash "$SCRIPT")"
assert_eq "current worktree kept" "kept bm-306: current worktree, run from the main checkout" \
  "$(grep 'bm-306' <<<"$OUT")"

if [ "$FAILS" -ne 0 ]; then echo "$FAILS failure(s)"; exit 1; fi
echo "all passed"

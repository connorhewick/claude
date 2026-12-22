#!/usr/bin/env bash
# Run check-worktree-location.sh around real `git worktree add` calls in a throwaway repo.
set -euo pipefail

hook="$(cd "$(dirname "${BASH_SOURCE[0]}")/../claude-hooks" && pwd)/check-worktree-location.sh"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp"
main="$tmp/main repo"
inside="$main/.claude/worktrees/a"
git init -q "$main"
git -C "$main" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
git -C "$main" worktree add -q "$inside" -b a
failures=0
calls=0

payload() { jq -n --arg e "$1" --arg c "$2" --arg i "$calls" '{hook_event_name: $e, cwd: $c, tool_use_id: $i}'; }

check() { # expected(quiet|report) cwd command [event after]
  local out status=0 got=quiet
  calls=$((calls + 1))
  payload PreToolUse "$2" | "$hook"
  (cd "$2" && eval "$3") >/dev/null 2>&1 || true
  out="$(payload "${4:-PostToolUse}" "$2" | "$hook" 2>&1)" || status=$?
  ((status == 2)) && got=report
  ((status == 0 || status == 2)) || got="exit $status"
  [[ "$got" == "$1" ]] || { printf 'FAIL want %s, got %s: %s\n%s\n' "$1" "$got" "$3" "$out"; failures=$((failures + 1)); }
}

check quiet  "$main" 'git worktree add .claude/worktrees/b'
check quiet  "$inside" 'git worktree add ../c'
check quiet  "$main" 'ls'
check report "$inside" 'git worktree add .claude/worktrees/nested'
check quiet  "$inside" 'ls' # already there before the call, so not reported again
check report "$main" 'D=../outside; git worktree add "$D"'
check report "$main" 'echo "git worktree add ../scripted" >s.sh; bash s.sh'
check report "$main" 'git worktree add ../failed && false' PostToolUseFailure
check quiet  "$main" 'git worktree add ../gone && git worktree remove ../gone'
check quiet  "$tmp" 'ls'

# the printed command works in a repo that has no .claude/worktrees yet
fresh="$tmp/fresh"
git init -q "$fresh"
git -C "$fresh" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
calls=$((calls + 1))
payload PreToolUse "$fresh" | "$hook"
git -C "$fresh" worktree add -q "$tmp/stray"
repair="$(payload PostToolUse "$fresh" | "$hook" 2>&1 | sed -n 's/^Move it with: //p')" || true
repair="${repair/<path>/\"$tmp/stray\"}"
eval "${repair/<name>/stray}" || true
[[ -d "$fresh/.claude/worktrees/stray" ]] || { echo "FAIL repair command: $repair"; failures=$((failures + 1)); }

# a call that starts in one repo and ends in another reports nothing
calls=$((calls + 1))
payload PreToolUse "$fresh" | "$hook"
out="$(payload PostToolUse "$main" | "$hook" 2>&1)" || { echo "FAIL other repo reported: $out"; failures=$((failures + 1)); }

((failures == 0)) || exit 1
echo "test-check-worktree-location: ok"

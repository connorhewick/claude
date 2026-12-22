#!/usr/bin/env bash
# Report a worktree that a tool call created anywhere but <main checkout>/.claude/worktrees/<name>.
# Runs before the call to list the worktrees and after it to compare, so it reads what git did
# rather than guessing from the command text.
set -euo pipefail

input="$(cat)"
IFS=$'\t' read -r event call < <(jq -r '[.hook_event_name, .tool_use_id] | @tsv' <<<"$input")
cd "$(jq -r '.cwd' <<<"$input")" 2>/dev/null || exit 0
worktrees="$(git worktree list --porcelain 2>/dev/null | sed -n 's/^worktree //p')" || exit 0

before="${TMPDIR:-/tmp}/claude-worktrees-$call"
if [[ "$event" == PreToolUse ]]; then
  printf '%s\n' "$worktrees" >"$before"
  exit 0
fi
[[ -f "$before" ]] || exit 0

main="${worktrees%%$'\n'*}"
# A call that ends in another repo has nothing to compare against.
[[ "$(head -n 1 "$before")" == "$main" ]] || { rm -f "$before"; exit 0; }
misplaced=""
while IFS= read -r path; do
  [[ "${path%/*}" == "$main/.claude/worktrees" ]] || misplaced+="  $path"$'\n'
done < <(grep -vxFf "$before" <<<"$worktrees")
rm -f "$before"
[[ -n "$misplaced" ]] || exit 0

# Exit 2 hands stderr to Claude.
printf 'Worktree created outside %s/.claude/worktrees/:\n%sMove it with: mkdir -p "%s/.claude/worktrees" && git -C "%s" worktree move <path> "%s/.claude/worktrees/<name>"\nIf this call did not create it, leave it and tell the user.\n' \
  "$main" "$misplaced" "$main" "$main" "$main" >&2
exit 2

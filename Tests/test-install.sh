#!/usr/bin/env bash
# Run install.sh against throwaway home directories, never the real ones.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source_rules="$here/claude-rules/global-rules.md"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

export HOME="$tmp/home" CLAUDE_HOME="$tmp/claude dir" GEMINI_HOME="$tmp/gemini dir" GROK_HOME="$tmp/grok dir"
unset CLAUDE_CONFIG_DIR
gemini_rules="$GEMINI_HOME/GEMINI.md"
grok_rules="$GROK_HOME/AGENTS.md"

fail() { printf 'FAIL %s\n%s\n' "$1" "${out:-}"; exit 1; }
reset() { rm -rf "$HOME" "$CLAUDE_HOME" "$GEMINI_HOME" "$GROK_HOME"; mkdir -p "$HOME"; }
install() { out="$("$here/install.sh" "$@" </dev/null 2>&1)" || fail "exit $? from: install.sh $*"; }
refuses() { if out="$("$here/install.sh" "$@" </dev/null 2>&1)"; then fail "accepted: install.sh $*"; fi; }
reports() { grep -qF -- "$1" <<<"$out" || fail "missing: $1"; }
omits() { ! grep -qF -- "$1" <<<"$out" || fail "present: $1"; }
installed() { cmp -s "$source_rules" "$1" || fail "not installed: $1"; }
absent() { local path; for path in "$@"; do [[ ! -e "$path" && ! -L "$path" ]] || fail "exists: $path"; done; }
nothing_written() { absent "$CLAUDE_HOME" "$GEMINI_HOME" "$GROK_HOME"; [[ -z "$(ls -A "$HOME")" ]] || fail "wrote to HOME"; }

# no target and no terminal: claude alone, even where another tool is set up
reset; mkdir -p "$GEMINI_HOME" "$GROK_HOME"
install
installed "$CLAUDE_HOME/CLAUDE.md"
[[ -f "$CLAUDE_HOME/settings.json" && -d "$CLAUDE_HOME/skills/review-pr" && -x "$CLAUDE_HOME/statuslines/statusline.sh" ]] || fail "incomplete claude install"
absent "$gemini_rules" "$grok_rules"
omits 'install for which tool?'
install
reports 'no changes:'
# the installed hook command runs as written, from a directory with a space in its name
hook_command="$(jq -r '.hooks.PostToolUse[0].hooks[0].command' "$CLAUDE_HOME/settings.json")"
repo="$tmp/repo"; git init -q "$repo"; git -C "$repo" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
hook_input() { printf '{"hook_event_name":"%s","tool_use_id":"install-test","cwd":"%s"}' "$1" "$repo"; }
hook_input PreToolUse | TMPDIR="$tmp" sh -c "$hook_command" || fail "installed hook did not run"
git -C "$repo" worktree add -q "$tmp/misplaced"
status=0; out="$(hook_input PostToolUse | TMPDIR="$tmp" sh -c "$hook_command" 2>&1)" || status=$?
((status == 2)) || fail "installed hook did not report a misplaced worktree"
reports 'misplaced'

# bad arguments stop before anything is written
reset
for bad in '--bogus' '--target' '--target bogus' '--target claude,bogus' '--target all --bogus' '--target claude --target ,'; do
  # shellcheck disable=SC2086
  refuses $bad
  reports 'usage:'
  nothing_written
done
refuses --target ''
nothing_written

# rules-only targets need no claude directory and leave a broken one alone
for selection in antigravity grok; do
  reset; mkdir -p "$CLAUDE_HOME"; echo 'not json' > "$CLAUDE_HOME/settings.json"
  install --target "$selection"
  [[ "$(ls -A "$CLAUDE_HOME")" == settings.json && "$(cat "$CLAUDE_HOME/settings.json")" == 'not json' ]] || fail "$selection touched the claude directory"
  case "$selection" in
    antigravity) installed "$gemini_rules"; absent "$GROK_HOME" ;;
    grok) installed "$grok_rules"; absent "$GEMINI_HOME" ;;
  esac
  [[ "$(cat "$GEMINI_HOME"/* "$GROK_HOME"/* 2>/dev/null | wc -l)" -eq "$(wc -l < "$source_rules")" ]] || fail "$selection wrote more than its rules file"
done

# without the overrides, each lands in its own directory under HOME
reset
(unset GEMINI_HOME GROK_HOME; install --target antigravity,grok)
installed "$HOME/.gemini/GEMINI.md"
installed "$HOME/.grok/AGENTS.md"

# cursor writes nothing
reset
install --target cursor
reports 'User Rules'
nothing_written

# all, a comma list and a repeated flag
reset
install --target all
installed "$CLAUDE_HOME/CLAUDE.md"; installed "$gemini_rules"; installed "$grok_rules"
omits 'cursor:'
reset
install --target antigravity,cursor --target grok
installed "$gemini_rules"; installed "$grok_rules"; absent "$CLAUDE_HOME"
reports 'User Rules'

# a claude directory it cannot merge into stops the other targets too
reset; mkdir -p "$CLAUDE_HOME"; echo 'not json' > "$CLAUDE_HOME/settings.json"
refuses --target all
reports 'is not a JSON object'
absent "$GEMINI_HOME" "$GROK_HOME" "$CLAUDE_HOME/CLAUDE.md"

# a dry run writes nothing, whatever the target and wherever the flag
reset
for selection in claude antigravity grok cursor all; do
  install --dry-run --target "$selection"
  nothing_written
  install --target "$selection" --dry-run
  nothing_written
done
install --dry-run
nothing_written

# someone else's file or symlink is reported and kept; this bundle's own stale copy is updated
reset; mkdir -p "$GEMINI_HOME" "$GROK_HOME"
echo 'my own rules' > "$gemini_rules"
echo 'my dotfiles' > "$HOME/dotfile"
ln -s "$HOME/dotfile" "$grok_rules"
install --target antigravity,grok
reports "$gemini_rules is not from this bundle; left alone"
reports "$grok_rules is not from this bundle; left alone"
[[ "$(cat "$gemini_rules")" == 'my own rules' && -L "$grok_rules" && "$(cat "$HOME/dotfile")" == 'my dotfiles' ]] || fail "overwrote a foreign file"
ln -sf "$HOME/missing" "$grok_rules"
install --target grok
[[ -L "$grok_rules" ]] || fail "replaced a dangling symlink"
absent "$HOME/missing"
{ head -1 "$source_rules"; echo 'stale'; } > "$gemini_rules"
install --target antigravity
installed "$gemini_rules"
grep -qx stale "$gemini_rules.bak" || fail "no backup of the replaced copy"

# upgrading removes what an earlier install placed and nothing else
reset; mkdir -p "$CLAUDE_HOME/rules"
echo old > "$CLAUDE_HOME/rules/dropped.md"; echo mine > "$CLAUDE_HOME/rules/own.md"
echo rules/dropped.md > "$CLAUDE_HOME/.claude-config-manifest"
install --target claude
absent "$CLAUDE_HOME/rules/dropped.md"
[[ "$(cat "$CLAUDE_HOME/rules/own.md")" == mine ]] || fail "removed a file the bundle does not own"
cat "$CLAUDE_HOME"/.backups/*/rules/dropped.md | grep -qx old || fail "pruned file not backed up"

reset; mkdir -p "$CLAUDE_HOME"
echo '{"permissions":{"allow":["Read"],"defaultMode":"plan","deny":["Bash(mine)","Bash(git stash*)"],"ask":["Bash(my ask)"]}}' > "$CLAUDE_HOME/settings.json"
install
jq -e --slurpfile bundle "$here/claude-settings/settings.json" '.permissions as $p | $bundle[0].permissions as $b
  | $p.allow == ["Read"] and $p.defaultMode == "plan"
    and $p.deny[0:2] == ["Bash(mine)","Bash(git stash*)"] and $p.ask[0] == "Bash(my ask)"
    and ($b.deny - $p.deny) == [] and ($b.ask - $p.ask) == []
    and ($p.deny | length) == ($p.deny | unique | length) and ($p.ask | length) == ($p.ask | unique | length)' \
  "$CLAUDE_HOME/settings.json" >/dev/null || fail "permissions not merged"
! grep -qx permissions "$CLAUDE_HOME/.claude-config-settings-keys" || fail "permissions recorded as a key the bundle may delete"
install
reports 'no changes:'
reset; mkdir -p "$CLAUDE_HOME"; echo '{"permissions":{"deny":"Bash(mine)"}}' > "$CLAUDE_HOME/settings.json"
refuses --target claude
reports 'is not a JSON object'
absent "$CLAUDE_HOME/CLAUDE.md"

reset; mkdir -p "$CLAUDE_HOME"
echo '{"env":{"KEY":"env-canary"},"permissions":{"allow":["Bash(allow-canary)"]}}' > "$CLAUDE_HOME/settings.json"
shim="$tmp/shim"; mkdir "$shim"
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s/jq-arguments"\nexec "%s" "$@"\n' "$tmp" "$(command -v jq)" > "$shim/jq"; chmod +x "$shim/jq"
PATH="$shim:$PATH" install
omits 'allow-canary'
reports 'settings.json: added permissions.deny Bash(git stash*)'
! grep -q canary "$tmp/jq-arguments" || fail "device settings passed on a command line"

bundle="$tmp/bundle"; mkdir "$bundle"; cp -R "$here/check.sh" "$here/install.sh" "$here/README.md" "$here/CLAUDE.md" "$here/.claude" "$here/Tests" "$here/USAGE.md" "$here"/claude-* "$bundle/"
set_bundle() { jq "$1" "$here/claude-settings/settings.json" > "$bundle/claude-settings/settings.json"; }
for bad in '.permissions.deny = [1]' '.permissions.deny = "x"' '.permissions = []' '.permissions.allow = []'; do
  set_bundle "$bad"
  if out="$("$bundle/check.sh" 2>&1)"; then fail "check.sh accepted $bad"; fi
  reports 'permissions may hold only'
done
reset; mkdir -p "$CLAUDE_HOME"
echo '{"permissions":{"deny":["Bash(mine)"]}}' > "$CLAUDE_HOME/settings.json"
echo permissions > "$CLAUDE_HOME/.claude-config-settings-keys"
set_bundle 'del(.permissions)'
out="$("$bundle/install.sh" </dev/null 2>&1)" || fail "install without permissions"
jq -e '.permissions.deny == ["Bash(mine)"]' "$CLAUDE_HOME/settings.json" >/dev/null || fail "removed the device's permissions"
reset
set_bundle '{permissions}'
out="$("$bundle/install.sh" </dev/null 2>&1)" || fail "install of permissions alone"

# jq is needed for claude only
no_jq="$tmp/bin"; mkdir "$no_jq"
for tool in bash env dirname basename git awk sed grep head tr sort cat cmp cp mkdir; do ln -s "$(command -v "$tool")" "$no_jq/$tool"; done
reset
PATH="$no_jq" install --target antigravity,grok
installed "$gemini_rules"; installed "$grok_rules"
reset
PATH="$no_jq" refuses --target claude
reports 'jq is required'
nothing_written

# the menu, on a real terminal
if ! command -v expect >/dev/null 2>&1; then
  echo "test-install: ok, menu NOT tested (expect is not installed)"
  exit 0
fi
answer_menu() {
  out="$(KEYS="$1" INSTALL="$here/install.sh" expect -c '
    set timeout 60
    spawn $env(INSTALL)
    expect "number, or several" { send -- $env(KEYS) } timeout { exit 97 } eof { exit 98 }
    expect eof {} timeout { exit 99 }
    exit [lindex [wait] 3]
  ' 2>&1)"
}
chooses() { answer_menu "$1" || fail "exit $? from the menu"; reports '1) claude'; }
menu_refuses() { if answer_menu "$1"; then fail "the menu accepted a bad answer"; fi; reports "$2"; nothing_written; }

reset
chooses $'\r'
installed "$CLAUDE_HOME/CLAUDE.md"; absent "$GEMINI_HOME" "$GROK_HOME"
reset
chooses $'2, 3\r'
installed "$gemini_rules"; installed "$grok_rules"; absent "$CLAUDE_HOME"
reset
chooses $'5\r'
installed "$CLAUDE_HOME/CLAUDE.md"; installed "$gemini_rules"; installed "$grok_rules"
reset
menu_refuses $'12\r' "'12' is not on the menu"
menu_refuses $'\004' 'no target chosen'

echo "test-install: ok"

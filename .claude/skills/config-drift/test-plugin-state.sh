#!/usr/bin/env bash
# Run plugin-state.sh against a throwaway repo and device directory.
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/plugin-state.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

repo="$tmp/repo"; dest="$tmp/home with space"
mkdir -p "$repo/.claude/skills/config-drift" "$repo/claude-settings" "$dest/plugins/cache/my mk/p q/v1" "$dest/plugins/cache/mk/empty"
cp "$script" "$repo/.claude/skills/config-drift/"
run() { HOME="$tmp" CLAUDE_HOME="$dest" CLAUDE_JSON= "$repo/.claude/skills/config-drift/plugin-state.sh" 2>&1; }
expect() { grep -qF -- "$1" <<<"$out" || { printf 'FAIL missing: %s\n%s\n' "$1" "$out"; exit 1; }; }
refuse() { ! grep -qF -- "$1" <<<"$out" || { printf 'FAIL present: %s\n%s\n' "$1" "$out"; exit 1; }; }

echo '{"enabledPlugins":{"gone@mk":true,"same@mk":false}}' > "$repo/claude-settings/settings.json"
echo '{"enabledPlugins":{"same@mk":false,"p q@my mk":true,"empty@mk":true}}' > "$dest/settings.json"
echo '{"declinedPlugins":["gone@mk"]}' > "$dest/.claude.json"
echo '{"declinedPlugins":["real-home@mk"]}' > "$tmp/.claude.json"
out="$(run)"
expect $'gone@mk\ttrue\t-\tfalse\ttrue\t-'
expect $'p q@my mk\t-\ttrue\tfalse\tfalse\tlive'
expect $'empty@mk\t-\ttrue\tfalse\tfalse\t-'
refuse 'same@mk'
refuse 'real-home@mk'

for bad in '{"enabledPlugins":["SECRET"]}' '{"enabledPlugins":{"a@mk":SECRET' ; do
  echo "$bad" > "$dest/settings.json"
  if out="$(run)"; then echo "FAIL accepted: $bad"; exit 1; fi
  expect 'settings.json: not the expected JSON shape'
  refuse 'SECRET'
done
echo "test-plugin-state: ok"

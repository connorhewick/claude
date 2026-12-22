#!/usr/bin/env bash
# Run plugin-state.sh against a throwaway repo and device directory.
set -euo pipefail

script="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.claude/skills/config-drift" && pwd)/plugin-state.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

repo="$tmp/repo"; dest="$tmp/home with space"
mkdir -p "$repo/.claude/skills/config-drift" "$repo/claude-settings" "$dest/plugins/cache/my mk/p q/v1" "$dest/plugins/cache/mk/empty"
cp "$script" "$repo/.claude/skills/config-drift/"
run() { HOME="$tmp" CLAUDE_HOME="$dest" CLAUDE_CONFIG_DIR="${config_dir:-}" CLAUDE_JSON= "$repo/.claude/skills/config-drift/plugin-state.sh" 2>&1; }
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
# every plugin agreeing, with an installed list
echo '{"enabledPlugins":{"same@mk":true}}' > "$repo/claude-settings/settings.json"
echo '{"enabledPlugins":{"same@mk":true}}' > "$dest/settings.json"
echo '{"plugins":{"same@mk":[{"scope":"user"}]}}' > "$dest/plugins/installed_plugins.json"
echo '{}' > "$dest/.claude.json"
out="$(run)"
expect 'no plugin drift'

# installed but unlisted, every cached version orphaned, a non-boolean value
mkdir -p "$dest/plugins/cache/mk/old/v1" && touch "$dest/plugins/cache/mk/old/v1/.orphaned_at"
echo '{"enabledPlugins":{"same@mk":true,"old@mk":["1.0"]}}' > "$dest/settings.json"
echo '{"plugins":{"same@mk":[{"scope":"user"}],"old@mk":[{"scope":"user"}]}}' > "$dest/plugins/installed_plugins.json"
out="$(run)"
expect $'old@mk\t-\tcustom\ttrue\tfalse\torphaned'

for file in .claude.json plugins/installed_plugins.json; do
  cp "$dest/$file" "$tmp/good"
  echo '{} {"x":"SECRET"}' > "$dest/$file"
  if out="$(run)"; then echo "FAIL accepted two documents: $file"; exit 1; fi
  expect "$file: not the expected JSON shape"
  refuse 'SECRET'
  cp "$tmp/good" "$dest/$file"
done

# the default directory reads $HOME/.claude.json, a configured one reads its own
dest="$tmp/.claude"; mkdir -p "$dest"
echo '{"enabledPlugins":{"same@mk":true}}' > "$dest/settings.json"
echo '{"declinedPlugins":["same@mk"]}' > "$tmp/.claude.json"
out="$(run)"
expect $'same@mk\ttrue\ttrue\tfalse\ttrue\t-'
if out="$(config_dir="$dest" run)"; then echo "FAIL accepted a missing state file"; exit 1; fi
expect "$dest/.claude.json: not found"
# no ~/.claude yet, as on a fresh device
rm -rf "$dest"
out="$(run)"
expect $'same@mk\ttrue\t-\tfalse\ttrue\t-'
echo "test-plugin-state: ok"

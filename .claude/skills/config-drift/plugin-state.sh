#!/usr/bin/env bash
# Print each plugin whose repo, device and install state disagree. Read-only; prints plugin ids
# and states, never option values or file contents, including when a file is malformed.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
dest="${CLAUDE_HOME:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}}"
# Claude Code keeps .claude.json in $HOME for an unconfigured ~/.claude and inside the
# directory otherwise (seen on 2.1.347).
# The string comparison covers a device where ~/.claude does not exist yet.
if [[ -z "${CLAUDE_CONFIG_DIR:-}" ]] && [[ "$dest" == "$HOME/.claude" || "$dest" -ef "$HOME/.claude" ]]; then
  default_state="$HOME/.claude.json"
else
  default_state="$dest/.claude.json"
fi
state="${CLAUDE_JSON:-$default_state}"

# $1 file, $2 jq filter that yields nothing or errors on a wrong shape, $3 value when absent
pick() {
  if [[ ! -e "$1" ]]; then
    printf '%s' "$3"
  elif ! jq -ces "if length == 1 then .[0] | ($2) else error end" "$1" 2>/dev/null; then
    printf '%s: not the expected JSON shape\n' "$1" >&2
    return 1
  fi
}

# Claude Code always writes this file, so its absence means the path is wrong.
[[ -e "$state" ]] || { printf '%s: not found; set CLAUDE_JSON\n' "$state" >&2; exit 1; }

repo="$(pick "$here/claude-settings/settings.json" '(.enabledPlugins // {}) | objects' '{}')"
device="$(pick "$dest/settings.json" '(.enabledPlugins // {}) | objects' '{}')"
installed="$(pick "$dest/plugins/installed_plugins.json" \
  '(.plugins // {}) | objects | [to_entries[] | select(any(.value[]; .scope == "user")) | .key]' '[]')"
declined="$(pick "$state" '(.declinedPlugins // []) | arrays | map(strings)' '[]')"

# A plugin is orphaned only when every cached version is; an update orphans just the old one.
cache="$(for plugin in "$dest/plugins/cache/"*/*/; do
  plugin="${plugin%/}"
  status=
  for version in "$plugin/"*/; do
    [[ -d "$version" ]] || continue
    if [[ -e "$version.orphaned_at" ]]; then status=orphaned; else status=live; break; fi
  done
  if [[ -n "$status" ]]; then
    printf '%s@%s\t%s\n' "$(basename "$plugin")" "$(basename "$(dirname "$plugin")")" "$status"
  fi
done | jq -Rnc '[inputs | split("\t") | {(.[0]): .[1]}] | add // {}')"

jq -rn --argjson repo "$repo" --argjson device "$device" --argjson installed "$installed" \
  --argjson declined "$declined" --argjson cache "$cache" '
  def enabled($map; $id):
    if $map | has($id) | not then "-"
    elif $map[$id] | type == "boolean" then $map[$id] | tostring
    else "custom" end;
  [ (($repo + $device | keys) + $installed + $declined | unique)[] as $id
    | { id: $id, repo: enabled($repo; $id), device: enabled($device; $id),
        installed: any($installed[]; . == $id), declined: any($declined[]; . == $id),
        cache: ($cache[$id] // "-") }
    | select(.repo != .device
             or (.device == "true" and (.installed | not))
             or (.repo == "true" and .declined)
             or (.installed and .device == "-")) ]
  | if length == 0 then "no plugin drift"
    else (["plugin", "repo", "device", "installed", "declined", "cache"] | @tsv),
         (.[] | [.id, .repo, .device, .installed, .declined, .cache] | @tsv)
    end'

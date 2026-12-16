#!/usr/bin/env bash
# Print each plugin whose repo, device and install state disagree. Read-only; prints ids only.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
dest="${CLAUDE_HOME:-$HOME/.claude}"
state="${CLAUDE_JSON:-$HOME/.claude.json}"

# $1 file, $2 jq filter, $3 value when the file is absent
pick() { if [[ -e "$1" ]]; then jq -c "$2" "$1"; else printf '%s' "$3"; fi; }

repo="$(pick "$here/claude-settings/settings.json" '.enabledPlugins // {}' '{}')"
device="$(pick "$dest/settings.json" '.enabledPlugins // {}' '{}')"
installed="$(pick "$dest/plugins/installed_plugins.json" \
  '[.plugins // {} | to_entries[] | select(any(.value[]; .scope == "user")) | .key]' '[]')"
declined="$(pick "$state" '.declinedPlugins // []' '[]')"

# A plugin is orphaned only when every cached version is; an update orphans just the old one.
cache="$(for plugin in "$dest/plugins/cache/"*/*/; do
  [[ -d "$plugin" ]] || continue
  plugin="${plugin%/}"
  status=orphaned
  for version in "$plugin/"*/; do
    [[ -e "$version.orphaned_at" ]] || status=live
  done
  printf '%s@%s %s\n' "$(basename "$plugin")" "$(basename "$(dirname "$plugin")")" "$status"
done | jq -Rnc '[inputs | split(" ") | {(.[0]): .[1]}] | add // {}')"

jq -rn --argjson repo "$repo" --argjson device "$device" --argjson installed "$installed" \
  --argjson declined "$declined" --argjson cache "$cache" '
  def enabled($map; $id): if $map | has($id) then $map[$id] | tostring else "-" end;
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

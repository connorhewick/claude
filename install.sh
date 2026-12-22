#!/usr/bin/env bash
# Install this bundle for one or more tools.
#
#   --target claude        the whole bundle, into ~/.claude (the default)
#   --target antigravity   the global rules only, as ~/.gemini/GEMINI.md
#   --target grok          the global rules only, as ~/.grok/AGENTS.md
#   --target cursor        writes nothing; says where to paste the global rules
#   --target all           claude, antigravity and grok
#
# Targets combine: `--target claude,grok` or a repeated `--target`. With none given, a terminal
# gets a menu and anything else gets claude. A rules-only target never overwrites a file this
# bundle did not write.
#
# What this does that a plain `cp` does not, for every target:
#   - refuses to install a tree that fails check.sh;
#   - warns when the checkout is not on the default branch, since that installs unmerged config.
#
# And for the claude target:
#   - backs up whatever is already there, before writing anything;
#   - removes files a previous install of THIS bundle put there and this one no longer has,
#     so deleting a rule from the repo actually deletes it from the machine;
#   - replaces only the top-level keys of settings.json that claude-settings/settings.json
#     declares, leaving every other key alone, and removes a key a previous install owned;
#     permissions is the exception: its deny and ask entries are added to the device's own;
#   - lists every file it adds, edits or removes, and each settings key it changes, with the
#     device's value beside the bundle's, before it writes anything;
#   - reports rule files and skills it does not own, because two files disagreeing about the
#     same thing is worse than neither existing.
#
# Idempotent. `--dry-run` prints the plan and writes nothing.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
dest="${CLAUDE_HOME:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}}"
manifest="$dest/.claude-config-manifest"
# Lives beside the rules for editing, but installs as CLAUDE.md and never as a rule.
global_source="$here/claude-rules/global-rules.md"
settings_source="$here/claude-settings/settings.json"
statusline_source="$here/claude-settings/statusline.sh"
hook="hooks/check-worktree-location.sh"
live_settings="$dest/settings.json"
# Separate from $manifest, whose every line is a path the prune step may `rm -rf`.
settings_manifest="$dest/.claude-config-settings-keys"
dry_run=false
targets=()

say() { printf '%s\n' "$*"; }
run() { if $dry_run; then say "  would: $*"; else "$@"; fi; }
in_list() { local needle="$1" item; shift; for item in "$@"; do [[ "$item" == "$needle" ]] && return 0; done; return 1; }

refuse_arguments() {
  say "$1"
  say "usage: ./install.sh [--dry-run] [--target claude|antigravity|grok|cursor|all[,...]]..."
  exit 2
}

add_targets() {
  local names name
  IFS=', ' read -r -a names <<<"$1"
  ((${#names[@]})) || refuse_arguments "--target needs a name"
  for name in "${names[@]}"; do
    case "$name" in
      claude|antigravity|grok|cursor) targets+=("$name") ;;
      all) targets+=(claude antigravity grok) ;;
      *) refuse_arguments "unknown target '$name'" ;;
    esac
  done
}

choose_targets() {
  local menu=(claude antigravity grok cursor all) picks pick i
  say "install for which tool?"
  for i in "${!menu[@]}"; do say "  $((i + 1))) ${menu[i]}"; done
  if ! IFS=', ' read -r -p "number, or several separated by commas [1]: " -a picks; then
    say ""
    say "no target chosen; nothing written"
    exit 1
  fi
  for pick in "${picks[@]+"${picks[@]}"}"; do
    [[ "$pick" =~ ^[1-5]$ ]] || refuse_arguments "'$pick' is not on the menu"
    add_targets "${menu[pick - 1]}"
  done
}

while (($#)); do
  case "$1" in
    --dry-run) dry_run=true; shift ;;
    --target) (($# > 1)) || refuse_arguments "--target needs a name"; add_targets "$2"; shift 2 ;;
    *) refuse_arguments "unknown argument '$1'" ;;
  esac
done
if ((${#targets[@]} == 0)) && [[ -t 0 ]]; then choose_targets; fi
((${#targets[@]})) || targets=(claude)

# Claude Code reads only `paths` from a rule's frontmatter. A rule with frontmatter but no
# `paths` key, or with frontmatter that never closes, loads in every session.
has_paths() {
  awk 'NR == 1 { if ($0 != "---") exit; next }
       $0 == "---" { closed = 1; exit }
       /^paths:/ { found = 1 }
       END { exit !(found && closed) }' "$1"
}

# --- refuse a tree that fails its own checks ----------------------------------------------
check=("$here/check.sh")
in_list claude "${targets[@]}" || check+=(--skip-settings)
if ! "${check[@]}"; then
  say "check.sh failed; fix the bundle before installing"
  exit 1
fi

branch="$(git -C "$here" branch --show-current 2>/dev/null || true)"
default_branch="$(git -C "$here" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null || true)"
default_branch="${default_branch#origin/}"
default_branch="${default_branch:-main}"
if [[ -n "$branch" && "$branch" != "$default_branch" ]]; then
  say "warning: installing from '$branch', not '$default_branch' — every session gets unmerged config"
fi

# --- targets that take only the global rules ----------------------------------------------
rules_copies=()
for target in antigravity grok; do
  in_list "$target" "${targets[@]}" || continue
  case "$target" in
    antigravity) rules_copy="${GEMINI_HOME:-$HOME/.gemini}/GEMINI.md" ;;
    grok) rules_copy="${GROK_HOME:-$HOME/.grok}/AGENTS.md" ;;
  esac
  if [[ -e "$rules_copy" || -L "$rules_copy" ]] && ! head -1 "$rules_copy" 2>/dev/null | grep -q 'claude-config bundle'; then
    say "$target: $rules_copy is not from this bundle; left alone"
  elif cmp -s "$global_source" "$rules_copy"; then
    say "$target: no changes, $rules_copy already matches this bundle"
  else
    say "$target: to write $rules_copy"
    rules_copies+=("$rules_copy")
  fi
done

if in_list cursor "${targets[@]}"; then
  say "cursor: it has no global rules file; paste $global_source into User Rules"
fi

write_rules_copies() {
  local rules_copy
  for rules_copy in "${rules_copies[@]+"${rules_copies[@]}"}"; do
    run mkdir -p "$(dirname "$rules_copy")"
    [[ ! -e "$rules_copy" ]] || run cp "$rules_copy" "$rules_copy.bak"
    run cp "$global_source" "$rules_copy"
    $dry_run || say "wrote $rules_copy"
  done
}

if ! in_list claude "${targets[@]}"; then
  write_rules_copies
  if $dry_run; then say "dry run: nothing written"; fi
  exit 0
fi

# --- what this install will place, as paths relative to $dest -----------------------------
planned=("CLAUDE.md")
for d in "$here/claude-skills/"*/; do planned+=("skills/$(basename "$d")"); done
planned+=("statuslines/statusline.sh" "$hook")

source_of() {
  case "$1" in
    CLAUDE.md) printf '%s' "$global_source" ;;
    skills/*) printf '%s' "$here/claude-skills/${1#skills/}" ;;
    statuslines/statusline.sh) printf '%s' "$statusline_source" ;;
    "$hook") printf '%s' "$here/claude-$hook" ;;
  esac
}

added=()
edited=()
for path in "${planned[@]}"; do
  if [[ ! -e "$dest/$path" ]]; then
    added+=("$path")
  elif ! diff -rq "$(source_of "$path")" "$dest/$path" >/dev/null 2>&1; then
    edited+=("$path")
  fi
done

pruned=()
if [[ -f "$manifest" ]]; then
  while IFS= read -r old; do
    [[ -z "$old" ]] && continue
    in_list "$old" "${planned[@]}" && continue
    [[ -e "$dest/$old" ]] || continue
    pruned+=("$old")
  done < "$manifest"
fi

# --- settings.json: the keys this bundle owns ---------------------------------------------
# Each owned top-level key but permissions is replaced whole, so an entry added on the device and never
# committed here is dropped; the report below shows it before anything is written.
if ! command -v jq >/dev/null 2>&1; then
  say "jq is required to merge claude-settings/settings.json into $live_settings; install it and rerun"
  exit 1
fi

current='{}'
# A symlinked file (a dotfiles setup) would be replaced by a regular one on write, and `cp -p`
# would back up the link rather than its content.
for linked in "$live_settings" "$dest/statuslines/statusline.sh" "$dest/$hook"; do
  if [[ -L "$linked" ]]; then
    say "$linked is a symlink; point CLAUDE_HOME at the real directory or replace the link, then rerun"
    exit 1
  fi
done
if [[ -e "$live_settings" ]]; then
  if ! current="$(jq -c . "$live_settings" 2>/dev/null)" || ! jq -e 'type == "object"
      and (.permissions // {} | type == "object" and all(.deny, .ask; type == "array" or . == null))' <<<"$current" >/dev/null 2>&1; then
    say "$live_settings is not a JSON object with list-valued permissions; fix it by hand before installing"
    exit 1
  fi
fi

# statusLine and hook commands are stored relative to the config directory, so the repo names no home
# directory and the same file installs for any user, CLAUDE_HOME included. Claude Code runs these
# commands through a shell, so the absolute path is quoted.
quoted_dest="$(printf '%q' "$dest")"
bundle_permissions="$(jq -c '.permissions // {}' "$settings_source")"
want="$(jq -c --arg dest "$quoted_dest" \
  'del(.permissions)
   | if ((.statusLine? // {}) | .command? // "") != "" then .statusLine.command = ($dest + "/" + .statusLine.command) else . end
   | if has("hooks") then .hooks[][].hooks[].command |= ($dest + "/" + .) else . end' \
  "$settings_source")"

owned=()
while IFS= read -r key; do owned+=("$key"); done < <(jq -r 'keys_unsorted[]' <<<"$want")

dropped=()
if [[ -f "$settings_manifest" ]]; then
  while IFS= read -r key; do
    [[ -z "$key" || "$key" == permissions ]] && continue
    in_list "$key" "${owned[@]+"${owned[@]}"}" && continue
    jq -e --arg k "$key" 'has($k)' <<<"$current" >/dev/null && dropped+=("$key")
  done < "$settings_manifest"
fi

value_of() { jq -S --arg k "$2" '.[$k]' <<<"$1"; }

settings_added=()
settings_edited=()
for key in "${owned[@]+"${owned[@]}"}"; do
  if ! jq -e --arg k "$key" 'has($k)' <<<"$current" >/dev/null; then
    settings_added+=("$key")
  elif [[ "$(value_of "$current" "$key")" != "$(value_of "$want" "$key")" ]]; then
    settings_edited+=("$key")
  fi
done

rules_added=()
while IFS= read -r rule; do rules_added+=("$rule"); done < <(jq -r --argjson bundle "$bundle_permissions" \
  '. as $current | ("deny", "ask") as $list
   | (($bundle[$list] // []) - ($current.permissions[$list] // []))[] | "permissions.\($list) \(.)"' <<<"$current")

merged="$(jq --argjson want "$want" --argjson bundle "$bundle_permissions" \
  '(reduce $ARGS.positional[] as $k (.; del(.[$k]))) + $want
   | reduce ("deny", "ask") as $list (.;
       (($bundle[$list] // []) - (.permissions[$list] // [])) as $new
       | if $new == [] then . else .permissions[$list] += $new end)' \
  --args "${dropped[@]+"${dropped[@]}"}" <<<"$current")"

changes=$((${#added[@]} + ${#edited[@]} + ${#pruned[@]} + ${#settings_added[@]} + ${#settings_edited[@]} + ${#dropped[@]} + ${#rules_added[@]}))

# --- report every change before making it -------------------------------------------------
indent() { sed 's/^/      /'; }

if ((changes == 0)); then
  say "no changes: $dest already matches this bundle"
else
  $dry_run && say "would change in $dest:" || say "changing in $dest:"
  for path in "${added[@]+"${added[@]}"}"; do say "  added:   $path"; done
  for path in "${edited[@]+"${edited[@]}"}"; do say "  edited:  $path"; done
  for path in "${pruned[@]+"${pruned[@]}"}"; do say "  removed: $path (dropped from the bundle)"; done
  for key in "${settings_added[@]+"${settings_added[@]}"}"; do say "  settings.json: added .$key"; done
  for rule in "${rules_added[@]+"${rules_added[@]}"}"; do say "  settings.json: added $rule"; done
  for key in "${settings_edited[@]+"${settings_edited[@]}"}"; do
    # pluginConfigs holds a plugin's options, which can include sensitive values; the report
    # lands in scrollback and logs, so it names the key without printing either side.
    if [[ "$key" == pluginConfigs ]]; then
      say "  settings.json: edited .$key (values not shown)"
      continue
    fi
    say "  settings.json: edited .$key (- device, + bundle)"
    diff -u <(value_of "$current" "$key") <(value_of "$want" "$key") | tail -n +3 | indent || true
  done
  for key in "${dropped[@]+"${dropped[@]}"}"; do
    if [[ "$key" == pluginConfigs ]]; then
      say "  settings.json: removed .$key (values not shown)"
      continue
    fi
    say "  settings.json: removed .$key (dropped from the bundle; was:)"
    value_of "$current" "$key" | indent
  done
fi

# --- back up whatever is about to change --------------------------------------------------
# A rerun that changes nothing backs nothing up, or ~/.claude/.backups grows on every run.
existing=()
for path in "CLAUDE.md" "rules" "skills" "statuslines" "hooks" "settings.json"; do
  [[ -e "$dest/$path" ]] && existing+=("$path")
done

if ((${#existing[@]})) && ((changes > 0)); then
  backup="$dest/.backups/$(date +%Y%m%d-%H%M%S)"
  say "backing up existing config to $backup"
  run mkdir -p "$backup"
  for path in "${existing[@]}"; do
    run cp -Rp "$dest/$path" "$backup/"
  done
fi

# --- install ------------------------------------------------------------------------------
for old in "${pruned[@]+"${pruned[@]}"}"; do run rm -rf "$dest/$old"; done

# A skill directory is replaced, not merged into: `cp -R` over an existing directory keeps
# any file the new version deleted.
run mkdir -p "$dest/skills" "$dest/statuslines" "$dest/hooks"
run cp "$global_source" "$dest/CLAUDE.md"
for d in "$here/claude-skills/"*/; do
  name="$(basename "$d")"
  run rm -rf "$dest/skills/$name"
  run cp -R "${d%/}" "$dest/skills/$name"
done
run cp "$statusline_source" "$dest/statuslines/statusline.sh"
run chmod +x "$dest/statuslines/statusline.sh"
run cp "$here/claude-$hook" "$dest/$hook"
run chmod +x "$dest/$hook"

# Written beside the target and renamed over it, so an interrupted run never leaves a
# truncated settings.json; 600 because the file also holds permissions and env.
if ((${#settings_added[@]} + ${#settings_edited[@]} + ${#dropped[@]} + ${#rules_added[@]})); then
  if $dry_run; then
    say "  would: write $live_settings"
  else
    tmp="$(mktemp "$dest/.settings.json.XXXXXX")"
    trap 'rm -f "$tmp"' EXIT
    printf '%s\n' "$merged" > "$tmp"
    chmod 600 "$tmp"
    mv "$tmp" "$live_settings"
  fi
fi

if ! $dry_run; then
  printf '%s\n' "${planned[@]}" > "$manifest"
  printf '%s\n' "${owned[@]+"${owned[@]}"}" > "$settings_manifest"
fi

write_rules_copies

if $dry_run; then
  say "dry run: nothing written"
else
  say "installed to $dest: CLAUDE.md, skills, the status line, the hook, ${#owned[@]} settings keys"
fi

# --- rule files and skills this bundle does not own ----------------------------------------
# A rule with no `paths:` front matter loads in every session. Two of those covering the same
# ground is a contradiction nothing detects at runtime: the model just picks one. A foreign
# skill whose description overlaps one of these competes for the same trigger the same way.
# Anything pruned above is this bundle's own, even while a dry run leaves it in place.
foreign=()
for f in "$dest/rules/"*.md; do
  [[ -e "$f" ]] || continue
  name="$(basename "$f")"
  in_list "rules/$name" "${planned[@]}" "${pruned[@]+"${pruned[@]}"}" && continue
  foreign+=("$name")
done

foreign_always_on=()
if ((${#foreign[@]})); then
  say ""
  say "rules in $dest/rules this bundle does not own — check for overlap and delete the loser:"
  for name in "${foreign[@]}"; do
    if has_paths "$dest/rules/$name"; then
      say "  $name (path-scoped)"
    else
      say "  $name (always-on)"
      foreign_always_on+=("$dest/rules/$name")
    fi
  done
fi

foreign_skills=()
for d in "$dest/skills/"*/; do
  [[ -d "$d" ]] || continue
  name="$(basename "$d")"
  in_list "skills/$name" "${planned[@]}" "${pruned[@]+"${pruned[@]}"}" && continue
  foreign_skills+=("$name")
done

if ((${#foreign_skills[@]})); then
  say ""
  say "skills in $dest/skills this bundle does not own — check each for overlap with this bundle's:"
  for name in "${foreign_skills[@]}"; do say "  $name"; done
fi

# --- the always-on budget, measured rather than written down -------------------------------
# CLAUDE.md and any rule without `paths:` front matter load in every session. This is the
# number worth watching, and README carries no copy of it, because a copy drifts. It counts
# what will load from $dest — including rules this bundle does not own, which is the case where
# a budget most often goes wrong.
always_on=("$global_source")
always_on+=("${foreign_always_on[@]+"${foreign_always_on[@]}"}")

say ""
say "always-on: $(cat "${always_on[@]}" | wc -l | tr -d ' ') lines, $(cat "${always_on[@]}" | wc -w | tr -d ' ') words across ${#always_on[@]} files\
$( ((${#foreign_always_on[@]})) && printf ', %s of them not from this bundle' "${#foreign_always_on[@]}" )"

# --- commands this bundle names ------------------------------------------------------------
# Slash commands live in the REPL, not in `claude --help`, so there is no way to check them
# from a shell. Printing the list is honest; a check that always reports every command missing
# is a check that gets ignored.
#
# Front matter is stripped first: a `paths:` glob like "**/api/**" is not a command, and
# reporting it as one trains the reader to skim this list.
say ""
say "commands this bundle names — confirm each with /help in a new session:"
find "$here/claude-rules" "$here/claude-skills" -name '*.md' -exec \
  awk 'FNR==1 { infm = ($0 == "---") } infm { if (FNR > 1 && $0 == "---") infm = 0; next } { print }' {} + \
  | grep -oE '(^|[^A-Za-z0-9_/*">])/[a-z][a-z-]+' \
  | grep -oE '/[a-z][a-z-]+' | sort -u | sed 's/^/  /'
say "Delete any line naming a command the CLI does not have; it fails at the moment it is needed."

say ""
say "next: open a NEW session, then /context and /doctor"

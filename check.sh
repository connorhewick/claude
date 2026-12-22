#!/usr/bin/env bash
# Check this bundle for the drift nothing catches at runtime.
#
# A rule that points at a file, a section or a skill that no longer exists still loads; it just
# sends the model somewhere empty. Frontmatter Claude Code can't use still loads too — as an
# always-on rule. Each check below turns one of those silent failures into a red line here.
#
# `--skip-settings` leaves out the settings.json checks, the only ones that need jq; install.sh
# passes it when no target it is installing for uses that file.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
rules_dir="$here/claude-rules"
skills_dir="$here/claude-skills"
global_source="$rules_dir/global-rules.md"

skip_settings=false
[[ "${1:-}" == "--skip-settings" ]] && skip_settings=true

failures=0
fail() { printf 'FAIL %s\n' "$*"; failures=$((failures + 1)); }
rel() { printf '%s' "${1#"$here/"}"; }

documents=("$here/README.md" "$here/CLAUDE.md" "$here/USAGE.md" "$rules_dir/"*.md "$skills_dir/"*/SKILL.md "$here/.claude/skills/"*/SKILL.md)

# A document as one line, so a reference wrapped across two lines is still one match.
flatten() { tr '\n' ' ' < "$1" | tr -s ' '; }

# --- file references ----------------------------------------------------------------------
# A bare name is a rule; a name with a directory is a repo path. These names belong to the
# platform or another project, not to this bundle.
external_names=" CLAUDE.md GEMINI.md AGENTS.md README.md CHANGELOG.md SKILL.md MEMORY.md "
for doc in "${documents[@]}"; do
  [[ -f "$doc" ]] || continue
  while IFS= read -r ref; do
    ref="${ref//\`/}"
    if [[ "$ref" == */* ]]; then
      [[ -e "$here/$ref" ]] || fail "$(rel "$doc"): \`$ref\` does not exist"
    elif [[ "$external_names" != *" $ref "* ]]; then
      [[ -f "$rules_dir/$ref" ]] || fail "$(rel "$doc"): \`$ref\` is not a rule in claude-rules/"
    fi
  done < <(grep -oE '`[A-Za-z0-9_./-]+\.md`' "$doc" || true)
done

# --- skill references ---------------------------------------------------------------------
for doc in "${documents[@]}"; do
  [[ -f "$doc" ]] || continue
  while IFS= read -r name; do
    [[ -f "$skills_dir/$name/SKILL.md" ]] || fail "$(rel "$doc"): skill \`$name\` does not exist"
  done < <(flatten "$doc" \
    | grep -oE '`[a-z][a-z-]*` skill|`claude-skills/[a-z][a-z-]*`|`[a-z][a-z-]*` §' \
    | sed -E 's/^`(claude-skills\/)?//; s/`.*$//' | sort -u || true)
done

# --- section references -------------------------------------------------------------------
# Written `file` §Heading text. A number names whichever section is in that position today,
# so after a reorder it still resolves — to the wrong section. Headings only.
resolve_target() {
  case "$1" in
    CLAUDE.md)       printf '%s' "$global_source" ;;
    */*.md)          printf '%s' "$here/$1" ;;
    *.md)            printf '%s' "$rules_dir/$1" ;;
    claude-skills/*) printf '%s' "$here/$1/SKILL.md" ;;
    *)               printf '%s' "$skills_dir/$1/SKILL.md" ;;
  esac
}

for doc in "${documents[@]}"; do
  [[ -f "$doc" ]] || continue
  while IFS= read -r match; do
    target="${match#\`}"
    target="${target%%\`*}"
    section="${match#*§}"
    section="${section# }"
    if [[ "$section" =~ ^[0-9] ]]; then
      fail "$(rel "$doc"): \`$target\` §${section%% *} refers to a section by number; use its heading"
      continue
    fi
    file="$(resolve_target "$target")"
    [[ -f "$file" ]] || { fail "$(rel "$doc"): \`$target\` in a section reference does not exist"; continue; }
    resolved=false
    while IFS= read -r heading; do
      [[ -n "$heading" && "$section" == "$heading"* ]] && { resolved=true; break; }
    done < <(grep -E '^#{2,3} ' "$file" | sed -E 's/^#+ //; s/^[0-9]+\. //')
    $resolved || fail "$(rel "$doc"): \`$target\` has no heading that starts \"${section:0:40}\""
  done < <(flatten "$doc" | grep -oE '`[^`]+` §[^`]{1,80}' || true)
done

# --- settings -----------------------------------------------------------------------------
# This repo is public. ~/.claude/settings.json beside these keys holds permissions.allow, autoMode
# and env, which can name private repos, hosts and tokens; a key joins the allowlist only
# after its values have been read for that.
settings="$here/claude-settings/settings.json"
allowed_keys=" enabledPlugins extraKnownMarketplaces pluginConfigs advisorModel worktree voice voiceEnabled inputNeededNotifEnabled agentPushNotifEnabled statusLine hooks permissions "
if $skip_settings; then
  printf 'check: settings.json skipped\n'
elif ! command -v jq >/dev/null 2>&1; then
  fail "jq is required to check $(rel "$settings")"
elif ! jq -e 'type == "object"' "$settings" >/dev/null 2>&1; then
  fail "$(rel "$settings"): not a JSON object"
else
  while IFS= read -r key; do
    case "$key" in
      *[[:space:]]*) fail "$(rel "$settings"): key \`$key\` contains whitespace" ;;
      *) [[ "$allowed_keys" == *" $key "* ]] \
           || fail "$(rel "$settings"): key \`$key\` is not on the allowlist in check.sh; this repo is public" ;;
    esac
  done < <(jq -r 'keys[]' "$settings")
  jq -e 'if has("permissions") then .permissions else {} end
    | type == "object" and keys - ["ask", "deny"] == []
      and all(.[]; type == "array" and all(.[]; type == "string"))' "$settings" >/dev/null 2>&1 \
    || fail "$(rel "$settings"): permissions may hold only \`deny\` and \`ask\` lists of strings"
  while IFS= read -r path; do
    fail "$(rel "$settings"): \`$path\` is named like a secret; set it on the device, not here"
  done < <(jq -r '[paths(scalars)][] | map(tostring) | join(".")' "$settings" \
    | grep -iE 'token|secret|password|passwd|api.?key|credential|webhook|auth|bearer|private.?key|signing|cookie|session|passphrase' || true)
  # Free-form keys (marketplaces, pluginConfigs) can carry a credential in a value under an
  # innocent name, so the values are scanned too.
  while IFS= read -r value; do
    fail "$(rel "$settings"): a value looks like a credential or a user home path: ${value:0:20}..."
  done < <(jq -r '.. | strings' "$settings" \
    | grep -E 'ghp_|github_pat_|sk-[A-Za-z0-9]|xox[bp]-|AKIA|://[^/ ]*@|Bearer |/Users/|/home/' || true)
  statusline="$(jq -r '(.statusLine? // {}) | (.command? // empty)' "$settings")"
  [[ -z "$statusline" || "$statusline" == "statuslines/statusline.sh" ]] \
    || fail "$(rel "$settings"): statusLine.command must be \`statuslines/statusline.sh\`, the path install.sh places"
  while IFS= read -r command; do
    [[ "$command" =~ ^hooks/[a-z-]+\.sh$ && -x "$here/claude-$command" ]] \
      || fail "$(rel "$settings"): hook command \`$command\` must be an executable script in claude-hooks/, written hooks/<name>.sh"
  done < <(jq -r '(.hooks? // {})[][].hooks[].command' "$settings")
fi
# The status line and hooks are code that runs on every device; nothing in it may name a home or a secret.
for script in "$here/claude-settings/statusline.sh" "$here/claude-hooks/"*.sh; do
  if grep -nE '/Users/|/home/[a-z]|ghp_|github_pat_|sk-[A-Za-z0-9]|xox[bp]-|AKIA|://[^/ ]*@' "$script" >/dev/null; then
    fail "$(rel "$script"): names a home path or looks like it holds a credential"
  fi
done

if ((failures)); then
  printf '\n%s check(s) failed\n' "$failures"
  exit 1
fi
printf 'check: ok (%s documents)\n' "${#documents[@]}"

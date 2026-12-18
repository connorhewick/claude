#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

baseline_file=".comment-baseline"
config_file=".comment-ratchet"

usage() {
  cat >&2 <<'EOF'
usage: comment-ratchet.sh <command> [path...]

  list [path...]      every counted comment line: path, line, full|trailing, text
  count [path...]     per file: comment lines, comment-only lines, path
  estimate [path...]  totals, including the lines deleting every comment would shed
  init-config         write .comment-ratchet with the default exemptions and skips
  baseline            write .comment-baseline from the current tree (first run only)
  check               fail if any file has more comments than its baseline, or the
                      baseline is higher than the tree (run tighten and commit it)
  tighten             lower the baseline to the current counts; never raises one

Run inside a git repository. Only tracked files count. Paths are pathspecs, relative to the
current directory. After moving or splitting a file, move its baseline row by hand in the same
commit: .comment-baseline is one "count<TAB>path" row per file.
EOF
  exit 2
}

default_config() {
  cat <<'EOF'
# One directive per line. exempt and license take an ERE matched against the comment text,
# marker included; skip takes an ERE matched against the repo-relative path.
# exempt: never counted. license: exempt only inside a file's leading comment block.
# Delete a line to stop exempting it.
exempt ^#!
exempt ^// MARK:
exempt (swiftlint|swiftformat|sourcery):
exempt (eslint|jshint|jscs)-(disable|enable)|prettier-ignore|@ts-(ignore|expect-error|nocheck|check)|istanbul ignore|c8 ignore|sourceMappingURL=
exempt noqa|type: *ignore|pylint: *(disable|enable)|mypy:|isort:|fmt: *(off|on|skip)|pragma: no cover
exempt rubocop:(disable|enable|todo)|frozen_string_literal|-\*- coding|coding[:=]
exempt nolint|NOLINT|clang-format (on|off)|^//go:|^// \+build|^/// <reference|@generated|shellcheck (disable|source|shell)=
license SPDX-License-Identifier|Licensed under|Permission is hereby granted|General Public License|Apache License
skip (^|/)(Pods|Carthage|vendor|third_party|node_modules|build|DerivedData|\.build)/
skip \.min\.js$|\.generated\.|\.pb\.(go|swift)$
EOF
}

config_source() {
  if [[ -f "$root/$config_file" ]]; then
    cat "$root/$config_file"
  else
    default_config
  fi
}

directive_values() {
  config_source | awk -v want="$1" '$1 == want { sub(/^[^ ]+ +/, ""); print }'
}

tracked_code_files() {
  local skip_pattern
  (($#)) || set -- ':/'
  skip_pattern="$(directive_values skip | paste -sd '|' -)"
  git ls-files --full-name -z -- "$@" \
    | tr '\0' '\n' \
    | { grep -E '\.(ts|tsx|mts|cts|js|jsx|mjs|cjs|py|swift|m|mm|go|rs|java|kt|kts|scala|rb|c|h|cc|cpp|cxx|hh|hpp|cs|php|dart|lua|zig|ex|exs|sh|bash|zsh|sql)$' || true; } \
    | { if [[ -n "$skip_pattern" ]]; then grep -vE "$skip_pattern" || true; else cat; fi; } \
    | while IFS= read -r path; do
        if [[ -f "$root/$path" ]]; then printf '%s\n' "$path"; fi
      done
}

list_comments() {
  exempt_list="$(mktemp)"
  license_list="$(mktemp)"
  trap 'rm -f "$exempt_list" "$license_list"' EXIT
  directive_values exempt > "$exempt_list"
  directive_values license > "$license_list"
  tracked_code_files ${1+"$@"} | tr '\n' '\0' \
    | (cd "$root" && xargs -0 awk -v exempt_list="$exempt_list" -v license_list="$license_list" "$scanner")
  rm -f "$exempt_list" "$license_list"
}

read -r -d '' scanner <<'AWK' || true
function load(file, patterns,    line, n) {
  n = 0
  while ((getline line < file) > 0) if (line != "") patterns[++n] = line
  close(file)
  return n
}
function family_of(path,    ext) {
  ext = path
  sub(/^.*\./, "", ext)
  if (ext ~ /^(py|rb|sh|bash|zsh|ex|exs)$/) return "hash"
  if (ext ~ /^(sql|lua)$/) return "dash"
  return "slash"
}
function extension_of(path,    ext) { ext = path; sub(/^.*\./, "", ext); return ext }
function matches_any(text, patterns, n,    i) {
  for (i = 1; i <= n; i++) if (text ~ patterns[i]) return 1
  return 0
}
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t\r]+$/, "", s); return s }
function emit(kind, text, inside_block) {
  text = trim(text)
  if ((text == "" && !inside_block) || matches_any(text, exempt, exempt_count)) return
  if (!code_seen) {
    held++
    held_line[held] = FNR; held_kind[held] = kind; held_text[held] = text
    if (matches_any(text, license, license_count)) held_is_license = 1
    return
  }
  printf "%s\t%d\t%s\t%s\n", FILENAME, FNR, kind, text
}
function release_header(    i) {
  if (!held_is_license)
    for (i = 1; i <= held; i++)
      printf "%s\t%d\t%s\t%s\n", current_file, held_line[i], held_kind[i], held_text[i]
  held = 0; held_is_license = 0
}
function start_file() {
  if (current_file != "") release_header()
  current_file = FILENAME
  family = family_of(FILENAME)
  ext = extension_of(FILENAME)
  has_triple = (ext ~ /^(swift|py|kt|kts|scala|java)$/)
  single_quoted = (ext ~ /^(py|rb|sh|bash|zsh|js|jsx|mjs|cjs|ts|tsx|mts|cts|php|lua|sql|dart|ex|exs)$/)
  char_literals = (family == "slash" && !single_quoted)
  backticks = (ext ~ /^(go|js|jsx|mjs|cjs|ts|tsx|mts|cts|sh|bash|zsh|rb)$/)
  in_block = 0; block_close = ""; in_triple = 0; triple = ""; code_seen = 0
  in_heredoc = 0; heredoc_end = ""; heredoc_tabs = 0
}
function note_heredoc(code,    marker) {
  if (ext !~ /^(sh|bash|zsh)$/ || index(code, "((")) return
  if (!match(code, /(^|[^<])<<-?[ \t]*["\047\\]?[A-Za-z_][A-Za-z0-9_]*/)) return
  marker = substr(code, RSTART, RLENGTH)
  sub(/^[^<]*<</, "", marker)
  heredoc_tabs = (substr(marker, 1, 1) == "-")
  sub(/^-?[ \t]*["\047\\]?/, "", marker)
  in_heredoc = 1; heredoc_end = marker
}
function skip_quoted(s, i, quote,    n, ch) {
  n = length(s)
  for (i = i + 1; i <= n; i++) {
    ch = substr(s, i, 1)
    if (ch == "\\") { i++; continue }
    if (ch == quote) return i + 1
  }
  return n + 1
}
function opens_comment(s, i, c,    before) {
  if (family == "slash") return substr(s, i, 2) == "//" || substr(s, i, 2) == "/*"
  if (family == "dash") return substr(s, i, 2) == "--"
  if (c != "#") return 0
  if (ext !~ /^(sh|bash|zsh)$/ || i == 1) return 1
  before = substr(s, i - 1, 1)
  return before == " " || before == "\t"
}
function find_comment(s,    i, n, c, delim, close_at) {
  n = length(s)
  i = 1
  while (i <= n) {
    delim = substr(s, i, 3)
    if (has_triple && (delim == "\"\"\"" || (ext == "py" && delim == "\047\047\047"))) {
      close_at = index(substr(s, i + 3), delim)
      if (!close_at) { in_triple = 1; triple = delim; return 0 }
      i += close_at + 5
      continue
    }
    c = substr(s, i, 1)
    if (c == "\"" || (c == "\047" && single_quoted) || (c == "`" && backticks)) { i = skip_quoted(s, i, c); continue }
    if (c == "\047" && char_literals) {
      if (substr(s, i + 2, 1) == "\047") { i += 3; continue }
      if (substr(s, i + 1, 1) == "\\" && substr(s, i + 3, 1) == "\047") { i += 4; continue }
    }
    if (opens_comment(s, i, c)) return i
    i++
  }
  return 0
}
function block_closer(text) {
  if (family == "slash" && substr(text, 1, 2) == "/*") return "*/"
  if (family == "dash" && substr(text, 1, 4) == "--[[") return "]]"
  return ""
}
function scan_code(line,    start, code, text, closer, close_at) {
  start = find_comment(line)
  if (!start) { if (trim(line) != "") code_seen = 1; note_heredoc(line); return }
  code = substr(line, 1, start - 1)
  note_heredoc(code)
  text = substr(line, start)
  closer = block_closer(text)
  if (closer != "") {
    close_at = index(substr(text, 3), closer)
    if (close_at) {
      code = code substr(text, close_at + 2 + length(closer))
      text = substr(text, 1, close_at + 1 + length(closer))
    } else {
      in_block = 1; block_close = closer
    }
  }
  if (trim(code) != "") code_seen = 1
  emit(trim(code) == "" ? "full" : "trailing", text)
}
BEGIN {
  exempt_count = load(exempt_list, exempt)
  license_count = load(license_list, license)
}
FNR == 1 { start_file() }
{
  line = $0
  if (in_heredoc) {
    ending = line
    if (heredoc_tabs) sub(/^\t+/, "", ending)
    if (ending == heredoc_end) in_heredoc = 0
    next
  }
  if (in_triple) {
    if (!index(line, triple)) next
    line = substr(line, index(line, triple) + 3); in_triple = 0
  }
  if (in_block) {
    close_at = index(line, block_close)
    if (!close_at) { emit("full", line, 1); next }
    rest = substr(line, close_at + length(block_close))
    in_block = 0
    emit(trim(rest) == "" ? "full" : "trailing", substr(line, 1, close_at + length(block_close) - 1))
    line = rest
  }
  scan_code(line)
}
END { if (current_file != "") release_header() }
AWK

count_comments() {
  list_comments ${1+"$@"} | awk -F'\t' '
    { total[$1]++; if ($3 == "full") full[$1]++ }
    END { for (p in total) printf "%d\t%d\t%s\n", total[p], full[p] + 0, p }' | sort -t $'\t' -k3
}

estimate() {
  count_comments ${1+"$@"} | awk -F'\t' '
    { files++; lines += $1; shed += $2 }
    END {
      printf "files with comments:      %d\n", files
      printf "comment lines:            %d\n", lines
      printf "lines shed (comment-only): %d\n", shed
      printf "lines shortened (trailing): %d\n", lines - shed
    }'
}

write_baseline() {
  [[ -f "$root/$baseline_file" ]] && { echo "$baseline_file exists; use tighten to lower it" >&2; exit 1; }
  count_comments | cut -f1,3 > "$root/$baseline_file"
  echo "wrote $baseline_file: $(awk -F'\t' '{ s += $1 } END { print s + 0 }' "$root/$baseline_file") comment lines in $(wc -l < "$root/$baseline_file" | tr -d ' ') files"
}

compare_to_baseline() {
  [[ -f "$root/$baseline_file" ]] || { echo "no $baseline_file; run baseline first" >&2; exit 1; }
  if [[ "$1" == "tighten" ]]; then : > "$root/$baseline_file.new"; fi
  count_comments | cut -f1,3 | awk -F'\t' -v mode="$1" -v base="$root/$baseline_file" -v out="$root/$baseline_file.new" '
    FILENAME == base { allowed[$2] = $1; next }
    { current[$2] = $1 }
    END {
      for (p in current) {
        limit = (p in allowed) ? allowed[p] : 0
        if (current[p] > limit) { printf "RISE %s: %d comment lines, baseline %d\n", p, current[p], limit; rose++ }
      }
      for (p in allowed) {
        now = (p in current) ? current[p] : 0
        if (now < allowed[p]) { stale++; if (mode == "check") printf "DOWN %s: %d comment lines, baseline %d\n", p, now, allowed[p] }
        if (mode == "tighten" && now > 0) printf "%d\t%s\n", (now < allowed[p] ? now : allowed[p]), p > out
      }
      if (mode == "tighten") { close(out); printf "tightened %d file(s)\n", stale + 0; exit 0 }
      if (rose) printf "\n%d file(s) gained comments. Delete them; a decision goes in a decision record.\n", rose
      if (stale) printf "\n%d file(s) lost comments. Run comment-ratchet.sh tighten and commit %s.\n", stale, ".comment-baseline"
      exit (rose || stale) ? 1 : 0
    }' "$root/$baseline_file" -
  if [[ "$1" == "tighten" ]]; then
    sort -t $'\t' -k2 "$root/$baseline_file.new" > "$root/$baseline_file"
    rm -f "$root/$baseline_file.new"
  fi
}

[[ $# -ge 1 ]] || usage
root="$(git rev-parse --show-toplevel)"
command="$1"; shift
case "$command" in
  list)        list_comments ${1+"$@"} ;;
  count)       count_comments ${1+"$@"} ;;
  estimate)    estimate ${1+"$@"} ;;
  init-config) [[ -f "$root/$config_file" ]] && { echo "$config_file exists" >&2; exit 1; }
               default_config > "$root/$config_file"; echo "wrote $config_file" ;;
  baseline)    write_baseline ;;
  check)       compare_to_baseline check ;;
  tighten)     compare_to_baseline tighten ;;
  *)           usage ;;
esac

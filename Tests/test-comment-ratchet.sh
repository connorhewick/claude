#!/usr/bin/env bash
set -euo pipefail

ratchet="$(cd "$(dirname "${BASH_SOURCE[0]}")/../claude-skills/delete-comments" && pwd)/comment-ratchet.sh"
repo="$(mktemp -d)"
trap 'rm -rf "$repo"' EXIT
failures=0

expect() {
  local name="$1" want="$2" got="$3"
  if [[ "$want" == "$got" ]]; then
    printf 'ok   %s\n' "$name"
  else
    printf 'FAIL %s\n--- want\n%s\n--- got\n%s\n' "$name" "$want" "$got"
    failures=$((failures + 1))
  fi
}

cd "$repo"
git init --quiet
mkdir -p App Pods/Lib scripts

cat > App/Timer.swift <<'EOF'
//
//  Timer.swift
//  the-workshop
//
import Foundation

// MARK: - Timer
/// Starts the timer.
struct Timer {
    let url = "https://example.com/a//b" // trailing note
    let quote: Character = "\""
    let banner = """
        // not a comment
        """
    /* one-line block */ let x = 1
    /*
     multi-line block
     */
    // swiftlint:disable:next force_unwrapping
    let y = Int("1")!
}
EOF

cat > App/legacy.c <<'EOF'
/* SPDX-License-Identifier: MIT
 * Copyright Example
 */
#include <stdio.h>
char q = '"'; // after a char literal
EOF

cat > scripts/run.sh <<'EOF'
#!/usr/bin/env bash
# shellcheck disable=SC2086
echo "$# args, ${#1} chars" # trailing
echo 'a # inside single quotes'
cat <<'TEXT'
# inside a heredoc
TEXT
cat <<-INDENTED
	# inside an indented heredoc
	INDENTED
echo "after" # counted again
EOF

cat > scripts/tool.py <<'EOF'
"""Module docstring with # not a comment
and a second line # still not a comment
"""
x = "#hash"  # real comment
EOF

cat > scripts/query.sql <<'EOF'
SELECT '--not' AS a; -- real comment
EOF

cat > App/raw.go <<'EOF'
package main

var pattern = `https://x//y`
EOF

printf '// vendored comment\nlet z = 1\n' > Pods/Lib/Vendored.swift
git add -A

expect "list" "$(cat <<'EOF'
App/Timer.swift	1	full	//
App/Timer.swift	2	full	//  Timer.swift
App/Timer.swift	3	full	//  the-workshop
App/Timer.swift	4	full	//
App/Timer.swift	8	full	/// Starts the timer.
App/Timer.swift	10	trailing	// trailing note
App/Timer.swift	15	trailing	/* one-line block */
App/Timer.swift	16	full	/*
App/Timer.swift	17	full	multi-line block
App/Timer.swift	18	full	*/
App/legacy.c	5	trailing	// after a char literal
scripts/query.sql	1	trailing	-- real comment
scripts/run.sh	3	trailing	# trailing
scripts/run.sh	11	trailing	# counted again
scripts/tool.py	4	trailing	# real comment
EOF
)" "$("$ratchet" list | sort -t $'\t' -k1,1 -k2,2n)"

expect "estimate" "$(cat <<'EOF'
files with comments:      5
comment lines:            15
lines shed (comment-only): 8
lines shortened (trailing): 7
EOF
)" "$("$ratchet" estimate)"

expect "pathspec" "App/legacy.c" "$("$ratchet" count App/legacy.c | cut -f3)"
expect "pathspec from a subdirectory" "App/legacy.c" "$(cd App && "$ratchet" count legacy.c | cut -f3)"
expect "whole repo from a subdirectory" "15" "$(cd scripts && "$ratchet" list | wc -l | tr -d ' ')"

"$ratchet" init-config >/dev/null
sed -i.bak '/MARK/d' .comment-ratchet && rm -f .comment-ratchet.bak
expect "exemption removed by config" "1" "$("$ratchet" list App/Timer.swift | grep -c 'MARK' || true)"

"$ratchet" baseline >/dev/null
expect "check passes on baseline" "0" "$("$ratchet" check >/dev/null 2>&1; echo $?)"

printf '// new excuse\nlet w = 2\n' >> App/raw.go
expect "check fails on a rise" "1" "$("$ratchet" check >/dev/null 2>&1; echo $?)"
expect "rise names the file" "RISE App/raw.go: 1 comment lines, baseline 0" "$("$ratchet" check 2>&1 | grep '^RISE' || true)"
printf 'package main\n\nvar pattern = `https://x//y`\n' > App/raw.go

sed -i.bak '/trailing note/s| // trailing note||' App/Timer.swift && rm -f App/Timer.swift.bak
expect "check fails on a stale baseline" "1" "$("$ratchet" check >/dev/null 2>&1; echo $?)"
"$ratchet" tighten >/dev/null
expect "tighten lowers" "10	App/Timer.swift" "$(grep Timer.swift .comment-baseline)"
expect "check passes after tighten" "0" "$("$ratchet" check >/dev/null 2>&1; echo $?)"

printf '// another\n' >> App/legacy.c
"$ratchet" tighten >/dev/null
expect "tighten never raises" "1	App/legacy.c" "$(grep legacy.c .comment-baseline)"

git add -A
git -c user.name=test -c user.email=test@example.com commit --quiet -m fixtures
rm -f .comment-baseline && "$ratchet" baseline >/dev/null
rm App/raw.go
expect "a deleted file does not break check" "0" "$("$ratchet" check >/dev/null 2>&1; echo $?)"
printf '# scratch\n' > scratch.py
expect "untracked files are not counted" "" "$("$ratchet" count scratch.py)"
"$ratchet" check >/dev/null
expect "check leaves no temp file" "" "$(ls .comment-baseline.new 2>/dev/null || true)"

printf 'out << item\nclass << self\n# after shift\n' > shift.rb
printf 'n=$(( 1 << shift ))\n# after arithmetic\ncat <<\\END\n# hidden\nEND\n' > shift.sh
printf '/*\n\n*/\nint main;\n' > blank.c
git add shift.rb shift.sh blank.c
expect "ruby << is not a heredoc" "1" "$("$ratchet" count shift.rb | cut -f1)"
expect "arithmetic << is not a heredoc; <<\\END is" "1" "$("$ratchet" count shift.sh | cut -f1)"
expect "blank lines inside a block comment count" "3" "$("$ratchet" count blank.c | cut -f1)"

if ((failures)); then
  printf '\n%s test(s) failed\n' "$failures"
  exit 1
fi
printf 'test-comment-ratchet: ok\n'

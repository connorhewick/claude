---
name: delete-comments
description: >
  Sort every code comment in a repository or a path into tautology, excuse, stale or decision
  record, then delete, file or move each one and install a ratchet that stops the count rising.
  Use when the user says "delete comments", "clean up comments", "/delete-comments <path>", or
  asks how many lines deleting all comments would shed. Not for a single comment met
  while editing (`code.md` §Add no comments covers that).
allowed-tools: Bash(${CLAUDE_SKILL_DIR}/comment-ratchet.sh *), Bash(./scripts/comment-ratchet.sh *), Bash(cp ${CLAUDE_SKILL_DIR}/comment-ratchet.sh *), Bash(git *), Bash(gh issue *), Bash(gh label list *), Bash(gh pr create *), Read, Edit, Write, Grep, Glob, AskUserQuestion
---

Invoking this skill with a scope authorises, in the target repository and on a branch of its
own: deleting comments, writing decision records, adding the ratchet files and its step in
checks the repo already runs, committing, filing an issue per excuse, pushing the branch and
opening a draft PR. It never merges and never pushes to the default branch. A new CI job or git
hook needs the user's yes.

`comment-ratchet.sh`, beside this file in `${CLAUDE_SKILL_DIR}`, does the counting. Run it with
no arguments for its commands.

## What counts as a comment

Every line comment and every line of a block comment, doc comments (`///`, `/** */`) included,
except:

- **Not comments for this purpose**: a shebang, a tool directive (`swiftlint:disable`,
  `eslint-disable`, `noqa`, `//go:build`, `# shellcheck`), and a license header (a file's leading
  comment block that names a license).
- **Whatever the repo's `.comment-ratchet` exempts.** The default exempts `// MARK:`, which Xcode
  uses for navigation. Changing an exemption is one line in that file; never an inline directive.

The counter is a scanner, not a parser. It handles strings, raw and triple-quoted strings, char
literals and shell heredocs; it misreads nested block comments, JS regex literals and multi-line
template literals, and skips `.vue` and `.svelte`. A false positive in `list` gets an `exempt` or
`skip` line in `.comment-ratchet`.

## 1. Set up

1. **Read the target repo's `CLAUDE.md`, `AGENTS.md` and `.claude/rules/`** for a comment rule.
   A project that generates API docs from doc comments, or mandates file headers, beats this
   skill: stop and ask which comments are in scope.
2. **Branch `chore/delete-comments-<scope-slug>`** in a worktree off a freshly fetched default
   branch (`session-hygiene.md`). Note the base commit's SHA: issue links point at it.
3. **Measure before touching anything**: `comment-ratchet.sh estimate` for the whole repo, and
   again with the scope as a path. The whole-repo `lines shed` is the answer to "how many lines
   would deleting every comment shed"; keep both numbers for the report.

## 2. Sort

`comment-ratchet.sh list <scope>` prints every counted comment line. Consecutive lines are one
comment. Read each with the code around it; the text alone can't tell a decision from an excuse.
Over a few hundred comments, fan out by directory (`session-hygiene.md` §Subagents and fan-out),
give each agent this table, and spot-check what comes back.

| Type | It is this when | Action |
|---|---|---|
| Tautology | the name, signature or next line already says it | delete |
| Stale | it describes code, behaviour or a plan the code no longer matches; commented-out code; history ("changed in v2") | delete |
| Excuse | it explains why the code is wrong, temporary or must be handled carefully: TODO, FIXME, HACK, "workaround", "for now", "don't call before X", a unit or precondition a name or type could carry | delete, and file an issue to fix the implementation |
| Decision Record | it states a non-obvious choice the code can't express: framework behaviour a reviewer can't re-derive, why an attractive fix is wrong, an external constraint | move it to a decision record, then delete |

**Unsure whether it is a decision record: keep it** and list it in the report. A lost decision
costs more than a leftover line, and the ratchet holds it in place until someone decides.

## 3. Act

One commit per concern: deletions, excuses, decision records, the ratchet.

- **Tautology and stale**: delete the comment and any blank line the deletion leaves doubled.
- **Excuse**: one issue per hacky implementation, not per comment, following the `issues` skill.
  Search open issues first and reference a duplicate instead of filing another. Before filing,
  show the user the titles to be filed and the counts per type; file on their yes. The body names
  the implementation, links `file:line` at the base commit, quotes the deleted comment, and says
  what a fix would change. Then delete the comment; the commit message lists the issues.
- **Decision record**: a path-scoped rule in the target repo's `.claude/rules/`, in the form
  `rules-authoring.md` gives and scoped to the files the decision governs, so it loads when that
  code is read (`global-rules.md` §Decisions). Group decisions about the same files into one
  rule. A repo whose own `CLAUDE.md` or rules send decisions to an ADR folder gets one there, in
  its format. Then delete the comment.

The skill changes nothing but comments, decision records and ratchet files. A rename that would
carry a contract is an excuse's fix, so it goes in the issue.

## 4. Ratchet

The lint lives in the target repo, so it runs in that repo's CI without this bundle.

- **No `.comment-baseline` yet**: copy `comment-ratchet.sh` from `${CLAUDE_SKILL_DIR}` to the
  repo's scripts directory (`scripts/comment-ratchet.sh` if it has none), run `init-config`,
  show the user `.comment-ratchet` and ask about the exemptions, then run `baseline` after this
  run's deletions so it starts from what remains.
- **Wire `check` where the repo already runs checks**: its CI workflow, its pre-commit config,
  or a lint target. If it has none, say so and propose one; adding CI or a git hook needs the
  user's yes.
- **A baseline already exists**: run `tighten`, commit `.comment-baseline`, and `check`.

`check` fails when any tracked file's count rises, a new file has a comment, or the baseline sits
above the tree; `tighten` lowers it and never raises it. So the count only goes down, a file at a
time. Moving or splitting a file means moving its row in `.comment-baseline` by hand in the same
commit, where the reviewer sees it.

For a Swift repo that already runs SwiftLint, a custom rule with `match_kinds: [comment,
doccomment]` plus SwiftLint's baseline file is a native alternative; confirm the baseline flags
with `swiftlint lint --help` before relying on them. The script stays the default because it
covers every language in one repo.

## 5. Verify and report

Build and run the target repo's tests: a deleted directive, or a doc comment a doc generator
needed, fails here and not in review. Then report:

- counts per type, and comments kept, each with why (exempt, unsure, out of scope);
- lines shed this run, from `estimate` before and after;
- the whole-repo estimate from step 1, as lines shed and lines shortened (trailing comments);
- each issue filed, each decision record written, and the ratchet's state.

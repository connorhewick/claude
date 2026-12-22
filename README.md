# claude-config

Portable Claude Code defaults: one always-on `CLAUDE.md`, skills for the
procedures, and the user-settings keys every device should share (plugins, model preferences,
UI, the status line, hooks, permission rules). The rules and skills are stack-agnostic; the one
language-specific setting is the `swift-lsp` plugin. Installing for Claude
Code needs `jq`: `/usr/bin/jq` on macOS 26, preinstalled in the Claude Code cloud image,
`brew install jq` elsewhere.

**Read this before installing.** The `claude` target enables the third-party plugins listed in
`claude-settings/settings.json` and turns on auto-update for their marketplaces, so their new code
runs on your machine without review. It also adds [permission rules](#permission-rules).

- [Install](#install)
- [Permission rules](#permission-rules)
- [Usage guide](USAGE.md)
- [Layout](#layout)
- [Ownership](#ownership)

## Install

```sh
./install.sh                           # choose the tool from a menu, then install
./install.sh --target claude,grok      # skip the menu; --target can also be repeated
./install.sh --dry-run --target all    # print the plan, write nothing
```

| Target | Installs | Into |
|---|---|---|
| `claude` | everything: rules, skills, status line, hooks, settings keys | `$CLAUDE_HOME`, else `$CLAUDE_CONFIG_DIR`, else `~/.claude` |
| `antigravity` | the global rules, as `GEMINI.md` | `$GEMINI_HOME`, else `~/.gemini` |
| `grok` | the global rules, as `AGENTS.md` | `$GROK_HOME`, else `~/.grok` |
| `cursor` | nothing; says where to paste the global rules | |
| `all` | `claude`, `antigravity` and `grok` | |

With no `--target`, a terminal gets the menu, where Enter means `claude`; a script or an agent gets
`claude` without a prompt. To try an install somewhere scratch, set `CLAUDE_HOME`, `GEMINI_HOME` and
`GROK_HOME`. Whatever the target, `install.sh`:

- **Runs `check.sh` first** and refuses to install on a failure: a dangling file, section or
  skill reference.
- **Warns when the checkout is not on the default branch**, because that installs unmerged
  config into every session on the machine.

### Claude Code

The `claude` target copies `claude-rules/global-rules.md` to `~/.claude/CLAUDE.md`, the skills to
`~/.claude/skills/`, the status line to `~/.claude/statuslines/` and the hook to `~/.claude/hooks/`, writes the keys in
`claude-settings/settings.json` into `~/.claude/settings.json`, and does what a plain copy does not:

- **Backs up** whatever is already at those paths, to `~/.claude/.backups/<timestamp>/`, before
  writing anything.
- **Prunes** what a previous install of this bundle placed and this one no longer has, using the
  manifest it writes. Without it, a rule deleted here keeps loading there forever. Each skill
  directory is replaced whole, so a file deleted inside a skill goes too.
- **Owns settings by top-level key.** Each key in `claude-settings/settings.json` replaces the
  device's value whole; every other key (`autoMode`, `env`, anything Claude Code
  adds) is left alone. A key dropped from the bundle is removed on the next install. So a plugin
  enabled on one device with `/plugin` is dropped by the next install unless it is committed here.
  To turn a plugin off everywhere, set it to `false`, the explicit off switch. What a device does
  with an installed plugin whose line was deleted is untested.
- **Adds to `permissions`, never replaces it.** The bundle's `deny` and `ask` entries join the
  device's own. An entry later dropped from the bundle stays on the device until removed by hand.
- **Says exactly what it changes** before writing: every file added, edited or removed, and
  every settings key added, edited or removed, with the device's value beside the bundle's. That
  diff is the drift report: copy anything worth keeping into `claude-settings/settings.json`.
- **Reports rule files and skills it does not own**, with whether each rule is always-on. Two
  files disagreeing about the same thing is the one failure nothing detects at runtime: the model
  picks one. If you already have a personal bundle installed, read that list before the first
  session and delete the loser.

It also prints the measured always-on budget and the slash commands the bundle names. Then, in a
**new** session: `/context` to confirm what loaded, `/doctor` to check the setup. A running
session does not pick up changed configuration.

### Permission rules

| Rule | Commands |
|---|---|
| deny | `git stash` |
| ask | force pushes, and `git push origin main` or `master` |

They are a guardrail, not a boundary. `git push -u origin main`, `git push origin HEAD:main`, a
trailing `-f` and `git -C <dir> push` run without the rule asking.

### Other tools

`claude-rules/global-rules.md` names no tool's commands, so the other targets install it alone. They
create the tool's directory if it is missing, and report and leave alone a rules file whose first
line does not carry this bundle's marker. A file with the marker is copied to `<name>.bak` and then
overwritten, so edit the source here, not the copy.

- **Grok Build**: its docs put global rules in `~/.grok/`; the `AGENTS.md` filename there is
  inferred, not documented. It also reads `CLAUDE.md` files, and whether that includes the user-level
  one is untested. Confirm what loaded with `grok inspect`.
- **Cursor**: it has no global rules file. Paste the rules into User Rules.

## Layout

| Path | Tier | Loads |
|---|---|---|
| `claude-rules/global-rules.md` | always-on | every session, installed as `~/.claude/CLAUDE.md` or the other tool's equivalent |
| `claude-skills/review-pr` | on demand | "review PR #n" |
| `claude-skills/issues` | on demand | "work on #n", "is this ready", "file an issue" |
| `claude-skills/delete-comments` | on demand | "delete comments in <path>"; installs a per-repo comment ratchet |
| [USAGE.md](USAGE.md) | not installed | what to run for each engineering task |
| `claude-settings/settings.json` | user settings | merged into `~/.claude/settings.json` by key; `permissions` entries are added |
| `claude-settings/statusline.sh` | user settings | installed as `~/.claude/statuslines/statusline.sh` |
| `claude-hooks/check-worktree-location.sh` | hook | around `Bash` and `EnterWorktree`; installed into `~/.claude/hooks/` |
| `.claude/skills/config-drift` | repo skill, not installed | "does my setup differ from the repo", in this checkout |
| `Tests/` | not installed | run by hand after editing what each one covers |
| `CLAUDE.md` | not installed | sessions opened in this repo — how to work on the bundle |

**The always-on tier is the budget worth watching**, and `install.sh` measures it on every run
rather than this file carrying a number that drifts. Before adding anything to it, ask whether
the fact shapes *every* session, or only sessions that run a certain procedure (a skill).

## Ownership

Each fact lives in exactly one file; every other file points at it. When two files could both
say something, this table decides which does.

| Fact | Owner |
|---|---|
| Every rule an agent follows in any session | `claude-rules/global-rules.md` |
| Sorting existing comments; the per-repo comment ratchet and its exemptions | `claude-skills/delete-comments` |
| Issue readiness; picking up, filing and cross-referencing; labels; assignment | `claude-skills/issues` |
| Which command to run for a task, and which review tool when | [USAGE.md](USAGE.md) |
| Severity bar for someone else's PR | `claude-skills/review-pr` |
| Which worktree locations are reported | `claude-hooks/check-worktree-location.sh` |
| Reconciling device drift from this repo | `.claude/skills/config-drift` |
| What invoking a skill authorises (push, never merge) | that skill's preamble |
| Editing this bundle: checks, reference form, skills' `allowed-tools`, naming commands | `CLAUDE.md` |
| Which plugins, marketplaces, model and UI preferences every device shares | `claude-settings/settings.json` |
| Which commands every device denies or asks about | `claude-settings/settings.json` |
| Which settings keys may be committed at all | `check.sh` (the allowlist) |

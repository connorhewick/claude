---
name: config-drift
description: >
  Compare this device's ~/.claude with what this repo's install.sh would put there, list every
  difference, and apply the user's choice for each. Use when the user asks whether their setup
  differs from the repo, what install.sh would change, whether the repo knows about their
  plugins, or wants to sync, reconcile or check drift before installing — even if they never
  say "drift".
allowed-tools: Bash(./install.sh --dry-run), Bash(./check.sh), Bash(./.claude/skills/config-drift/plugin-state.sh), Bash(git fetch *), Bash(git status *), Bash(git log *), Bash(git show *), Bash(diff *), Read, AskUserQuestion
---

The device and the repo both change on their own. Report where they disagree, then let the user
decide which side wins. Run every command from the repo root. The device directory is
`${CLAUDE_HOME:-$HOME/.claude}`.

## Collect

1. `git fetch --quiet origin` and `git status -sb`. A checkout that is behind, off the default
   branch or dirty changes what "the repo" means, so say which of these applies.
2. `./install.sh --dry-run`. It is the report for everything the bundle owns: files added,
   edited and removed, settings keys, and rules and skills it does not own. If `check.sh` fails
   it reports nothing else; show the failure and stop.
3. `./.claude/skills/config-drift/plugin-state.sh`. The dry run compares only the enabled list,
   so it cannot show that a plugin the repo enables was declined or uninstalled here.
4. For each file the dry run calls `edited`, `diff -ru` the repo source against the device copy.
   Sources: `CLAUDE.md` is `claude-rules/global-rules.md`, `rules/` is `claude-rules/`,
   `skills/` is `claude-skills/`, `statuslines/statusline.sh` is
   `claude-settings/statusline.sh`. A device copy that matches an older commit of its source is
   stale; anything else was edited on the device and may be worth keeping.

## Report

One table: item, repo, device, what `./install.sh` would do to it, recommendation. Flag anything
install would delete or overwrite. Leave out what matches. For `skills/synced`,
recommend Leave: it is believed to be managed by claude.ai (unverified).

## Decide

Ask about each difference with AskUserQuestion, recommendation first. Offer only the choices
that fit:

| Choice | Meaning |
|---|---|
| Adopt | copy the device's version into the repo |
| Push | keep the repo's version; the next install applies it |
| Drop | delete it from the repo; for a plugin, `false` turns it off on every device |
| Delete | remove an unowned rule or skill from the device |
| Leave | change nothing |

`install.sh` is all or nothing. "Leave" on anything the bundle owns lasts only until the next
install, so say that when offering it.

## Apply

1. Make the repo edits, then run `./check.sh`. Leave them uncommitted.
2. This repo is public. Adopt only settings keys on `check.sh`'s allowlist, never widen the
   allowlist to make one fit, and never print `pluginConfigs` values.
3. Run `./install.sh` only after the user confirms it, having been told every item it will
   overwrite or remove, including each "Leave". Before deleting from the device, show the path.
4. After an install, repeat the dry run and `plugin-state.sh`, report what still differs, and say
   that only a new session loads the change. Whether Claude Code reinstalls a declined plugin
   that the settings enable is unverified, so report what you see.

---
name: config-drift
description: >
  Compare this device's ~/.claude with what this repo's install.sh would put there, list every
  difference, and apply the user's choice for each. Use when the user asks whether their setup
  differs from the repo, what install.sh would change, whether the repo knows about their
  plugins, or wants to sync, reconcile or check drift before installing — even if they never
  say "drift".
allowed-tools: Bash(./install.sh --dry-run --target all), Bash(./check.sh), Bash(./.claude/skills/config-drift/plugin-state.sh), Bash(git fetch --quiet origin), Bash(git status -sb), AskUserQuestion
---

The device and the repo both change on their own. Report where they disagree, then let the user
decide which side wins. Run every command from the repo root. The device directory is the
`dest` that `install.sh` resolves.

## Collect

1. `git fetch --quiet origin` and `git status -sb`. A checkout that is behind, off the default
   branch or dirty changes what "the repo" means, so say which of these applies.
2. `./install.sh --dry-run --target all`. An `antigravity` or `grok` line counts as drift only
   when that file already exists on the device. It is the report for everything the bundle owns: files added,
   edited and removed, settings keys, and rules and skills it does not own. If it exits with an
   error, show the error and stop.
3. `./.claude/skills/config-drift/plugin-state.sh`. The dry run compares only the enabled list,
   so it cannot show that a plugin the repo enables was declined or uninstalled here. If it exits
   with an error, show the error and stop.
4. For each file the dry run calls `edited`, `diff -ru` the repo source against the device copy;
   `source_of` in `install.sh` maps one to the other. To tell a stale copy from a device edit,
   take each file `diff` reports as differing, run `git hash-object <device file>` and then
   `git log --all --oneline --find-object=<hash>`. Commits listed mean the device holds a
   version from history, possibly under an older path. None, an empty file, or a file only the
   device has, means it was edited on the device and may be worth keeping.

## Report

One table: item, repo, device, what `./install.sh` would do to it, recommendation. Flag anything
install would delete or overwrite. Leave out what matches. For `skills/synced`,
recommend Leave: it is believed to be managed by claude.ai (unverified).

## Decide

Ask about each difference with AskUserQuestion, recommendation first, until every one has an
answer. Offer only the choices that fit; a plugin gets at most Adopt, Push, Disable everywhere
and Leave:

| Choice | Meaning |
|---|---|
| Adopt | make the repo match the device, removing the entry when the device has none |
| Push | make this device match the repo |
| Disable everywhere | plugins only: set the repo entry to `false` |
| Remove from repo | files and settings keys: delete it; each device loses it at its next install |
| Delete | remove an unowned rule or skill from this device |
| Leave | change nothing |

`permissions` is merged, not owned: removing a `deny` or `ask` entry from the repo leaves it on
every device that has it, and an entry only a device has is neither reported nor removed.

`install.sh` is all or nothing. "Leave" on anything the bundle owns lasts only until the next
install, so say that when offering it.

## Apply

This repo is public, so before any repo edit show the user the exact text going in. Adopt only
settings keys on `check.sh`'s allowlist and never widen it to make one fit. `pluginConfigs` can
hold sensitive values: offer only Push or Leave for it, and never print or copy them. Show each
`extraKnownMarketplaces` entry by name, since it can point at a private repo. Adopting
`statusLine` or `hooks` keeps each `command` relative, such as `statuslines/statusline.sh`, not the
device's absolute path.
Adopting a plugin `<name>@<marketplace>` also adopts that marketplace's
`extraKnownMarketplaces` entry when the device declares one and the repo does not.
Read single keys of `settings.json` with `jq`, never the whole file.

1. Make the repo edits, then run `./check.sh`. Leave them uncommitted.
2. If anything needs `./install.sh`, run the dry run again so the plan includes the edits. Show
   every item it will overwrite or remove, including each "Leave", and any branch or dirty state
   from Collect. Run `./install.sh` only after the user confirms that list, adding `--target` when a copy for
   another tool is being pushed.
3. Push for a plugin's install state, after any install, naming each command and getting
   confirmation:
   - Repo enables it and it is not installed: `claude plugin install <id> --json`. If it reports
     a `shownCommand`, show the user that command and, once they accept it, rerun with
     `--accept-command <sha256>`. Never pass `-y`.
   - Installed and the repo's value differs: `claude plugin enable -s user <id>` or
     `claude plugin disable -s user <id>`.
   - Repo does not list it: `claude plugin uninstall --keep-data <id>`.

   Installing clears a `declinedPlugins` entry and uninstalling records one (seen on 2.1.347).
   These commands ignore `CLAUDE_HOME`; when that is a different directory from `~/.claude`,
   not a symlink to it or its target, prefix them with `CLAUDE_CONFIG_DIR="$CLAUDE_HOME"`.
4. Before deleting from the device, show the path and get confirmation.
5. Repeat the dry run and `plugin-state.sh`, report what still differs, and say that only a new
   session loads the change.

After editing `plugin-state.sh`, run `./Tests/test-plugin-state.sh`.

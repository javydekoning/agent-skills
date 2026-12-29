# Instructions for agents

## Version bumps

The version of the Claude Code plugin and Kiro power is in two files:

- `.claude-plugin/plugin.json` (Claude Code)
- `plugin.json` (Kiro)

In every change to what users install (`skills/`, `mcp.json`, `plugin.json` or
`.claude-plugin/`), bump `version` in both files to the same number. Without a new
number, Claude Code users don't get the update. Changes to only `bots/`, docs or
CI don't need a bump.

`scripts/lint.sh` fails when the two numbers differ. It can't tell that a bump is
missing.

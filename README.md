# agent-skills

Orca bots defined in git: each bot's SOUL.md, its skills, its MCP servers
(tools) and its agent settings. `scripts/sync.sh` pushes them into Orca.

This repo configures bots that **already exist** in Orca. It can't create
one: `orca bot create --offer ...` only puts a card in chat, and the owner
has to accept it.

## Claude Code plugin

The shared skills in `skills/` are also a Claude Code plugin, `agent-skills`, from
the `javydekoning` marketplace:

```sh
claude plugin marketplace add obsidianmd/obsidian-skills
claude plugin marketplace add javydekoning/agent-skills
claude plugin install agent-skills@javydekoning
```

The first line is needed because the plugin depends on `obsidian@obsidian-skills`.
The plugin adds the `things` MCP server, so it needs Things for Mac 3.26 or later.

- `.claude-plugin/marketplace.json` and `plugin.json` describe the plugin. Bump
  `version` in `plugin.json` for users to get an update.
- `mcp.json` lists the plugin's MCP servers. Claude Code reads `.mcp.json`, which
  is a symlink to it.

## Kiro power

The same skills and MCP server install as a Kiro power, through the root
`plugin.json` (a symlink to `.claude-plugin/plugin.json`):

```sh
git clone https://github.com/javydekoning/agent-skills
kiro-cli powers install agent-skills
```

## Layout

```text
bots/<dir>/
  bot.yaml          name, slug, purpose, agent/model/effort, tools, shared skills
  SOUL.md           the bot's purpose, "## How I work" and "## Never"
  skills/<name>/    skills only this bot gets (SKILL.md each)
skills/<name>/      shared skills; a bot gets one by listing it in bot.yaml
mcp/servers.yaml    MCP server catalog: name -> url or command, auth, env var names
scripts/sync.sh     repo -> ~/.orca/bots/<slug>/ and `orca bot tools` / `orca bot set`
scripts/lint.sh     validates the repo; CI runs it (.github/workflows/lint.yml)
```

## Requirements

- [mikefarah yq](https://github.com/mikefarah/yq) v4 (`brew install yq`).
  GitHub's Ubuntu runners already have it.
- bash (macOS's bash 3.2 is enough).
- The Orca CLI, for `sync.sh`. It runs `"${ORCA_CLI_COMMAND:-orca}"`.

Config is YAML because yq was already installed. The fallback would have
been TOML read with Python's `tomllib`, but this Mac's Python is 3.9 and
`tomllib` needs 3.11.

## Syncing

```sh
scripts/lint.sh                      # check the repo
scripts/sync.sh                      # dry run: shows what would change, changes nothing
scripts/sync.sh --bot grocery-shopping-assistant   # one bot (slug or folder name)
scripts/sync.sh --apply              # make the changes
```

`sync.sh` runs `lint.sh` first and stops if it fails. For each
`bots/<dir>/bot.yaml`, into `~/.orca/bots/<slug>/`:

| What                 | How                                                                                                                                                                                                                                                                   |
|----------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| SOUL.md              | Copied, not symlinked (it's untested whether Orca follows a symlink). Dry run shows a diff.                                                                                                                                                                           |
| Skills               | Each skill in `bots/<dir>/skills/` and each shared skill in `skills:` is symlinked to `~/.orca/bots/<slug>/skills/<name>`. Orca links `.claude/skills` and `.agents/skills` to that folder, so Claude and Codex bots both see them.                                   |
| Tools                | `tools:` is compared with the bot's own tools (`orca bot tools --bot <name> --json`). Missing ones are added with `orca bot tools add`, extra ones removed with `orca bot tools rm`. Tools the bot inherits from your Claude Code or Codex are listed, never changed. |
| agent, model, effort | Applied with `orca bot set --bot <name>` when set in bot.yaml and different from what `orca bot list` reports. That list shows the agent but not the model or effort, so a `model` or `effort` in bot.yaml is sent on every `--apply`.                                |

Safety rules:

- A bot whose `~/.orca/bots/<slug>/` doesn't exist is skipped, with a
  message to create it in Orca first.
- A skill folder in the bot home that the repo doesn't manage is never
  touched. Sync only replaces or removes symlinks that point into this repo.
  A real folder or a foreign symlink where a repo skill should go is reported
  as an error and left alone.
- Sync never writes MEMORY.md, memory/, bot.json, AGENTS.md or CLAUDE.md. It
  reads bot.json only to check that bot.yaml's `name` matches the bot in
  that folder.
- Skill symlinks are absolute paths into this checkout. If you move the
  repo, delete the old links by hand (they no longer point into "this
  repo", so sync won't), then sync again.
- `SYNC_BOTS_DIR` overrides `~/.orca/bots`, for trying sync against a copy.

### When SOUL.md changes in Orca

A bot may edit its own SOUL.md when its owner asks. The dry run then shows
the difference (`-` Orca, `+` repo), and `--apply` would overwrite it. To
keep the bot's version, copy it back first:

```sh
cp ~/.orca/bots/<slug>/SOUL.md bots/<dir>/SOUL.md
```

## Personal config

Personal settings stay out of git, in `~/.config/ai-skills/<bot>.yaml`. A bot that
needs some has two skills: `<name>-profile` reads the file and carries a made-up
example under `references/`, and `<name>-profile-setup` creates it when it's missing.

| Bot                      | File                        |
|--------------------------|-----------------------------|
| GroceryShoppingAssistant | `grocery-shopping-bot.yaml` |
| HomelabSupportBot        | `homelab-support-bot.yaml`  |
| HomeAssistantBot         | `home-assistant-bot.yaml`   |
| YnabBudgettingBot        | `ynab-budget-bot.yaml`      |
| VirtualAssistant         | `things.yaml`               |

## bot.yaml

```yaml
name: GroceryShoppingAssistant   # required: Orca's name for the bot (--bot <name>)
slug: groceryshoppingassistant   # required: folder under ~/.orca/bots/
purpose: One line on what it does.  # required; keep it equal to SOUL.md's first paragraph
agent: claude                    # optional: orca bot set --agent
model: <id>                      # optional: orca bot set --model (orca agent models --agent <agent>)
effort: <level>                  # optional: orca bot set --effort
tools: []                        # names from mcp/servers.yaml
skills: []                       # names from skills/
```

Other keys are a lint error, so a typo doesn't get ignored silently.

## MCP servers

`mcp/servers.yaml` is the catalog. Each server has a `url`, `url_config` or `command`,
an `auth` and, when it needs secrets, the **names** of its env vars:

```yaml
servers:
  notion:
    command: "npx -y @notionhq/notion-mcp-server"
    auth: env               # none | browser | env
    env: [NOTION_TOKEN]
```

- `auth: browser`: after sync adds the server, sign it in once by hand with
  `orca bot tools connect <name> --bot <bot>`. Sync prints the command.
- `auth: env`: `orca bot tools add` has no way to pass env vars, so the
  variables have to be set where Orca starts the server. The repo only
  records which ones are needed.

When the URL itself is the secret (a webhook URL), use
`url_config: <file>.<key>`. `sync.sh` reads it from
`~/.config/ai-skills/<file>.yaml` (see "Personal config"), shows the path instead
of the URL, and reports an error when it's missing. Orca stores the URL in the
bot's tool settings once added, so after changing it, remove the tool
(`orca bot tools rm <name> --bot <bot>`) and sync again.

Sync matches tools by name. If you change a server's URL or command, remove
it from the bot's `tools:`, sync, then add it back and sync again.

## Kept out of git

| Path in a bot home       | Why                                                                                                     |
|--------------------------|---------------------------------------------------------------------------------------------------------|
| `MEMORY.md`, `memory/`   | Live memory the bot writes itself. Lines removed other than with `orca bot memory forget` are put back. |
| `bot.json`               | Holds Orca's bot id. Written by Orca.                                                                   |
| `AGENTS.md`, `CLAUDE.md` | Written by Orca and overwritten whenever the bot changes.                                               |
| `.omc/`                  | Runtime state.                                                                                          |
| `.env*`                  | Secrets. Only env var names belong in this repo.                                                        |

`.gitignore` lists these, and `lint.sh` fails if one of them is in the repo
anyway. The patterns match at any depth, so a repo-root `AGENTS.md` or
`CLAUDE.md` is ignored too; add `!/AGENTS.md` to `.gitignore` if you want one.

## lint.sh

Exits non-zero when any check fails:

- Every SKILL.md starts with YAML frontmatter that has `name` and
  `description`, and `name` matches its folder (lowercase letters, digits and
  hyphens, as Agent Skills require).
- Every bot folder has SOUL.md and a bot.yaml with `name`, `slug` and
  `purpose`, and every skill and tool it lists exists.
- No `/api/webhook/...` URL is in a file git would commit.
- `mcp/servers.yaml` entries have exactly one of url/url_config/command, a valid `auth`,
  and env var names (not values).
- No Orca runtime files in the repo, and `.gitignore` keeps them out.
- A basic secret scan over every file git would commit: API-key-looking
  strings (AWS, GitHub, GitLab, Slack, OpenAI/Anthropic `sk-`, Google, npm,
  private keys) and `token`/`password`/`secret`/`api_key` keys with a literal
  value. References such as `${VAR}`, `${{ secrets.X }}` or `<placeholder>`
  pass. Put `lint:allow-secret` on a line to accept a false positive.

It also warns (without failing) when `purpose` differs from SOUL.md's first
paragraph, or SOUL.md has no `## How I work` or `## Never` section.

## CI

- `lint.yml` runs `scripts/lint.sh`.
- `mega-linter.yml` runs [MegaLinter](https://megalinter.io) for YAML, JSON,
  Markdown and Bash (settings in `.megalinter/`). On pull requests from this repository it commits the
  auto-fixes to the branch; on pushes it only reports.
- `claude-plugin.yml` runs `scripts/test-claude-plugin.sh`: git clone, add the
  marketplace, install the plugin and check its skills and MCP server load.
- `kiro-power.yml` validates `plugin.json` and `mcp.json` against their schemas, then
  runs `scripts/test-kiro-power.sh`: git clone and `kiro-cli powers install`.
- `.github/renovate.json` lets [Renovate](https://docs.renovatebot.com) open pull requests
  for new versions of the workflow actions, Claude Code, Kiro CLI, check-jsonschema
  and the Agent Plugins schema.

## Adding a bot

1. Create it in Orca and accept the card. Its folder appears in `~/.orca/bots/<slug>/`.
2. `mkdir -p bots/<dir>/skills && touch bots/<dir>/skills/.gitkeep`
3. `cp ~/.orca/bots/<slug>/SOUL.md bots/<dir>/`
4. Write `bots/<dir>/bot.yaml` (copy one from another bot).
5. `scripts/lint.sh && scripts/sync.sh --bot <slug>`, read the dry run, then `--apply`.

## License

[MIT-0](LICENSE): do what you like with it, no attribution needed.

`bots/grocery-shopping-assistant/skills/remindctl/SKILL.md` comes from
[openclaw/remindctl](https://github.com/openclaw/remindctl) and stays under its
own [MIT license](bots/grocery-shopping-assistant/skills/remindctl/LICENSE).

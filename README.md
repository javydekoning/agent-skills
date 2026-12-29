# agent-skills

<div align="center">

[![MegaLinter](https://img.shields.io/github/actions/workflow/status/javydekoning/agent-skills/.github/workflows/mega-linter.yml?branch=main&style=flat&logo=GitHub&logoColor=white&label=Linter)](https://github.com/javydekoning/agent-skills/actions/workflows/mega-linter.yml?query=branch%3Amain)
[![Repo lint](https://img.shields.io/github/actions/workflow/status/javydekoning/agent-skills/.github/workflows/lint.yml?branch=main&style=flat&logo=GitHub&logoColor=white&label=Repo%20lint)](https://github.com/javydekoning/agent-skills/actions/workflows/lint.yml?query=branch%3Amain)
[![Claude plugin](https://img.shields.io/github/actions/workflow/status/javydekoning/agent-skills/.github/workflows/claude-plugin.yml?branch=main&style=flat&logo=GitHub&logoColor=white&label=Claude%20plugin)](https://github.com/javydekoning/agent-skills/actions/workflows/claude-plugin.yml?query=branch%3Amain)
[![Kiro power](https://img.shields.io/github/actions/workflow/status/javydekoning/agent-skills/.github/workflows/kiro-power.yml?branch=main&style=flat&logo=GitHub&logoColor=white&label=Kiro%20power)](https://github.com/javydekoning/agent-skills/actions/workflows/kiro-power.yml?query=branch%3Amain)

</div>

My personal [Agent Skills](https://agentskills.io) and [Orca](bots/README.md) bots.

| What                                                             | Where                     |
|------------------------------------------------------------------|---------------------------|
| Shared skills, installable as a Claude Code plugin or Kiro power | `skills/`                 |
| Orca bots, their own skills and how to sync them                 | [`bots/`](bots/README.md) |

## Skills

| Skill                                                                | What it does                                                   |
|----------------------------------------------------------------------|----------------------------------------------------------------|
| [`things-review`](skills/things-review/SKILL.md)                     | Flags Things 3 projects without a next action                  |
| [`workstream-things-check`](skills/workstream-things-check/SKILL.md) | Flags Obsidian workstream notes without an open Things project |
| [`things-profile`](skills/things-profile/SKILL.md)                   | Reads your personal settings for the two skills above          |
| [`things-profile-setup`](skills/things-profile-setup/SKILL.md)       | Creates those settings                                         |
| [`tweakers-sell-item`](skills/tweakers-sell-item/SKILL.md)           | Places a Tweakers Vraag & Aanbod ad for an item you sell       |
| [`what-so-what-now-what`](skills/what-so-what-now-what/SKILL.md)     | Structures a message as fact, impact and action                |

Personal settings stay out of git, in `~/.config/ai-skills/things.yaml`. The skills
offer to create it, or copy the
[example](skills/things-profile/references/things.example.yaml) and edit it.

## Claude Code plugin

Install the `agent-skills` plugin from the `javydekoning` marketplace:

```sh
claude plugin marketplace add obsidianmd/obsidian-skills
claude plugin marketplace add javydekoning/agent-skills
claude plugin install agent-skills@javydekoning
```

The first line is needed because the plugin depends on `obsidian@obsidian-skills`.
The plugin adds the `things` MCP server, so it needs Things for Mac 3.26 or later.

- `.claude-plugin/marketplace.json` and `.claude-plugin/plugin.json` describe the
  plugin. [`AGENTS.md`](AGENTS.md) says when and where to bump `version`.
- `mcp.json` lists the plugin's MCP servers. `.claude-plugin/plugin.json` points
  Claude Code to it.

## Kiro power

The same skills and MCP server install as a Kiro power, through the root
`plugin.json`:

```sh
git clone https://github.com/javydekoning/agent-skills
kiro-cli powers install agent-skills
```

## Any agent

Installs skills only, you still need to add MCP config:

```sh
npx skills add javydekoning/agent-skills --global --agent '*'
```

## CI

- `lint.yml` runs `scripts/lint.sh`, which also checks that both `plugin.json`
  files have the same `version`.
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

## License

[MIT-0](LICENSE): do what you like with it, no attribution needed.

`bots/grocery-shopping-assistant/skills/remindctl/SKILL.md` comes from
[openclaw/remindctl](https://github.com/openclaw/remindctl) and stays under its
own [MIT license](bots/grocery-shopping-assistant/skills/remindctl/LICENSE).

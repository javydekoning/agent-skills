---
name: workstream-things-check
description: Scan the active workstream and initiative notes in the Obsidian vault and flag the ones that have no open Things 3 project, because the things_link property is empty, broken, or points to a project that is completed or gone. Use when the user asks which workstreams are missing in Things, to check or sync workstreams with Things, or to audit things_link.
metadata:
  author: Javy de Koning
  version: "2.0"
---

# Workstream Things 3 check

Every active workstream or initiative note in the Obsidian vault should link to an open Things 3 project through its `things_link` property. Find the notes where that isn't true, report them, and help the user fix each one.

## Requirements

- The [Obsidian skills](https://github.com/obsidianmd/obsidian-skills), in particular `obsidian-cli`, and the Obsidian CLI with the desktop app running.
- Things for Mac 3.26 or later, and the MCP server that ships with it, here named `things`: `GetListContents`, `FindItems`, and `CreateOrUpdateItems` for fixes. Set it up as described on <https://culturedcode.com/things/support/articles/8842121/>. Don't use unofficial Things tools or read the Things database.

## Background

Where the notes live comes from `workstreams` in the owner's config (`things-profile`); load it first. If it's missing, follow `things-profile-setup`.

- `folders`: where workstream and initiative notes live.
- `tag`: the tag those notes carry.
- `schema`: the note schema they follow.
- `base` and `view`: the Obsidian base that lists them.

The note fields this skill uses:

- `status`: `Planned`, `On track`, `At risk`, `Paused`, `Completed` or `Archived`. `Completed` and `Archived` are terminal; every other value is active.
- `things_link`: `things:///show?id=<project id>`, the matching Things 3 project.

## Parameters

- **include_paused** (optional, default true): set to false to leave `Paused` notes out, as the base's `Active` view does.

## Procedure

### 0. Check the Obsidian skills

Check your list of available skills for `obsidian-cli`, under any namespace. If it isn't there, stop. Make no tool calls and write nothing. Output only:

> `⚠ workstream-things-check needs the Obsidian skills (https://github.com/obsidianmd/obsidian-skills), and obsidian-cli is not installed. Claude Code: claude plugin marketplace add obsidianmd/obsidian-skills && claude plugin install obsidian@obsidian-skills. Kiro: kiro-cli powers install obsidian. Then restart the agent.`

If it is there, load it and follow it for the `obsidian` commands below.

### 1. Fetch notes and projects, in parallel

- `obsidian base:query path="<base>" view="<view>" format=json`, with `base` and `view` from the config. It returns one object per note with `path`, `Name`, `Status`, `things_link` and `accounts`. If it fails, the app isn't running or its CLI is off. Stop and tell the user.
- `GetListContents` with `list: "all-projects"`, following `nextCursor`. It returns the projects that aren't in the Logbook or the Trash. Build a map from each project's `id` to its `attributes` (`title`, `completed`, `canceled`).

Keep the notes whose `Status` is not `Completed` or `Archived`, and drop `Paused` when **include_paused** is false. Also drop any note whose `path` contains `/archive/`.

Then, for the ids from the kept notes that aren't in the map, call `FindItems` once with `ids: [...]` and `status: ["open", "completed", "canceled"]`. It finds logged and trashed projects, and leaves out ids that don't exist.

### 2. Classify each note

Take the id from `things_link` as the text after `id=`. Then give the note exactly one result:

| Result               | When                                                                               |
|----------------------|------------------------------------------------------------------------------------|
| **no link**          | `things_link` is empty or null                                                     |
| **bad link**         | `things_link` isn't of the form `things:///show?id=<id>`                           |
| **not in Things**    | the id isn't a project (deleted, or the id is wrong), or the project is `trashed`  |
| **closed in Things** | the project is `completed` or `canceled`, and not `trashed`                        |
| ok                   | the project is in the `all-projects` map and is neither `completed` nor `canceled` |

For every flagged note without a working link, look for a likely Things project: an open project from the map whose title shares at least two meaningful words with the note `Name`, one of which isn't the account name, ignoring the `YYYYMM-` prefix. Keep at most one candidate per note, and none when the match is doubtful.

### 3. Report

Start with one line: `N of M active workstreams have no open Things project`. Then a table with the flagged notes only, sorted by result and then by name:

```markdown
| Workstream                 | Status   | Result           | Things                                                                      |
|----------------------------|----------|------------------|-----------------------------------------------------------------------------|
| [[202603-Acme-EDA-on-AWS]] | On track | no link          | candidate: [2026-Acme-EDA](things:///show?id=DZxadZGyzKwLpCeA9yrExa)        |
| [[202609-Acme-Blog-Post]]  | Planned  | not in Things    | —                                                                           |
| [[202601-Acme-Migration]]  | On track | closed in Things | [2026-Acme-Migration](things:///show?id=DZxadZGyzKwLpCeA9yrSkj) (completed) |
```

- **Workstream** is a wikilink to the note `Name`.
- **Things** shows the linked project for **closed in Things**, the candidate for **no link** and **not in Things** when there is one, and `—` otherwise.
- If nothing is flagged, say every active workstream has an open Things project and stop.

### 4. Fix the flagged notes with the user

Go through the flagged notes one at a time, in table order. For each one, offer the options that fit:

- **link the candidate:** set `things_link` to the candidate's `things:///show?id=<id>`.
- **create a project:** call `CreateOrUpdateItems` with `items: [{"type": "project", "attributes": {"title": "<note Name>"}}]`, then set `things_link` to the `id` of the returned project.
- **mark the note done:** for a workstream whose Things project is closed because the work is finished, set `status` to `Completed`.
- **skip**, to leave it for now.

Set properties with `obsidian property:set name=<key> value=<value> path=<note path>`. Apply the choice before moving to the next note. Never change a note or create a project the user didn't pick. If the user says to stop, stop.

### 5. Close

Say how many notes now link to an open Things project and name the ones that were skipped. Suggest running `things-review` for any project you created, since a new project has no next action yet.

## Gotchas

- **`base:query` keys use display names.** The base may rename `status` to `Status`, so read `Status`. `things_link` keeps its own name. The configured `view` has to return `things_link`; if it doesn't, tell the user.
- **Don't trust a link by its shape alone.** A truncated id still looks like a valid link. Only Things tells you it resolves.
- **Don't search for projects with `FindItems` without `ids`.** It also returns projects in the Trash, marked `trashed`, which must not become candidates.

---
name: things-review
description: Review Things 3 projects, flag those without a next action, and re-check while the user gives each one a next action. Use when the user says "review projects", "project review", "stale projects", "projects without next action", or wants to see which projects need attention.
metadata:
  author: Javy de Koning
  version: "3.0"
---

# Things 3 review

Scan every open Things 3 project, find the ones without a next action, and re-check while the user fixes them until every project has one.

A **next action** is an open to-do in the project that is scheduled for a day: its `when` is a date (`yyyy-mm-dd`, optionally with `@hh:mm`) or `evening`. A project with no such to-do, including an empty project, is flagged.

## Requirements

- Things for Mac 3.26 or later, and the MCP server that ships with it, here named `things`: `GetListContents` and `FindItems`. Set it up as described on <https://culturedcode.com/things/support/articles/8842121/>. Don't use unofficial Things tools or read the Things database.

## Parameters

- **scope** (optional, default "all"): "all", or a substring of a project name to review only matching projects. With a scope, say in the report that it's filtered.
- **exclude_areas** (optional): names of areas to skip. Default: `things_review.exclude_areas` from the owner's config (`things-profile`).

## Procedure

### 1. Fetch projects and areas, in parallel

- `GetListContents` with `list: "all-projects"`. It returns the projects that aren't in the Logbook or the Trash, in `items`, each with `id` and `attributes` (`title`, `area-id`, `completed`, `canceled`).
- `FindItems` with `types: ["area"]`, to map each `area-id` to the area's title.

Skip projects that are already `completed` or `canceled`, then apply **scope**. Drop projects in an excluded area, and count how many you dropped.

### 2. Fetch the to-dos of each project

Call `GetListContents` with `list: {"type": "project", "id": "<project id>"}` for every remaining project, all in parallel. Count the items of type `to-do` that aren't `completed` or `canceled`, including those under a heading.
For each project, record:

- **todos:** the number of those to-dos.
- **scheduled:** the number of them whose `when` is a date or `evening`.
- **flagged:** true when `scheduled` is 0.

### 3. Report

Start with one line: `N of M projects need a next action · K skipped in <areas>`. Then a table with the flagged projects only, sorted by name:

```markdown
| Project                                                         | Details         |
|-----------------------------------------------------------------|-----------------|
| [2026-Acme-Blog Post](things:///show?id=DZxadZGyzKwLpCeA9yrExa) | 0 / 4 scheduled |
| [2026-Acme-Migration](things:///show?id=DZxadZGyzKwLpCeA9yrSkj) | empty project   |
```

- **Project** links to `things:///show?id=<project id>`. Escape any `|` in a project name as `\|`.
- **Details** shows scheduled to-dos over total to-dos as `N / M scheduled`, or `empty project`.
- If nothing is flagged, say every project has a next action and stop.

### 4. Re-check until every project has a next action

The user makes the changes in Things. Ask: "When you're done updating, say the word and I'll review again." Then repeat from step 1.

## Gotchas

- **Only a date or `evening` counts.** `anytime`, `someday` and no `when` don't create a next action.
- **Follow `nextCursor`.** Results come in pages. Call again with `cursor` until there is none.
- **Don't list projects or to-dos with `FindItems` here.** Unless filtered on `when`, it also returns items in the Trash, marked `trashed`.

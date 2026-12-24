#!/usr/bin/env bash
# Install this repo as a Claude Code plugin: git clone it, add the clone as a
# marketplace, install the plugin and check that its skills and MCP servers load.
# Tests what is committed. Uses a throwaway Claude config, so yours isn't touched.
# Needs claude, git and jq. No login needed.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
export CLAUDE_CONFIG_DIR="$TMP/claude"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

git clone --quiet "$ROOT" "$TMP/repo"
cd "$TMP/repo"
marketplace="$(jq -r .name .claude-plugin/marketplace.json)"
plugin="$(jq -r .name .claude-plugin/plugin.json)"
id="$plugin@$marketplace"

claude plugin validate .
claude plugin marketplace add obsidianmd/obsidian-skills # dependency of the plugin
claude plugin marketplace add "$TMP/repo"
claude plugin install "$id"

list="$(claude plugin list --json)"
jq -e --arg id "$id" '.[] | select(.id == $id) | .enabled and ((.errors // []) | length == 0)' <<<"$list" >/dev/null ||
  fail "$id is not enabled, or has load errors"
jq -e '.[] | select(.id == "obsidian@obsidian-skills") | .enabled' <<<"$list" >/dev/null ||
  fail "dependency obsidian@obsidian-skills is not enabled"

for server in $(jq -r '.mcpServers | keys[]' mcp.json); do
  jq -e --arg id "$id" --arg s "$server" '.[] | select(.id == $id) | .mcpServers | has($s)' <<<"$list" >/dev/null ||
    fail "MCP server '$server' is not loaded"
done

details="$(claude plugin details "$id")"
echo "$details"
loaded="$(grep -E '^ *Skills \(' <<<"$details")"
for dir in skills/*/; do
  skill="$(basename "$dir")"
  grep -Eq "(^| )$skill(,|\$)" <<<"$loaded" || fail "skill '$skill' is not loaded"
done

echo "OK: $id installs, with all skills and MCP servers"

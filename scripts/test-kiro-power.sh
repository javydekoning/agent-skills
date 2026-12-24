#!/usr/bin/env bash
# Install this repo as a Kiro power from a git clone, and check what landed.
# Tests what is committed. Uses a throwaway HOME, so your ~/.kiro isn't touched.
# Needs kiro-cli, git and jq. No login needed.
#
# `kiro-cli powers install` accepts some invalid manifests, so a passing install
# doesn't validate plugin.json. CI checks it against its schema separately.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

git clone --quiet "$ROOT" "$TMP/repo"
cd "$TMP/repo"
name="$(jq -r .name plugin.json)"

export HOME="$TMP/home"
mkdir -p "$HOME"
kiro-cli powers install "$TMP/repo"

jq -e --arg n "$name" '.installedPowers[] | select(.name == $n)' "$HOME/.kiro/powers/installed.json" >/dev/null ||
  fail "power '$name' is not listed as installed"

installed="$HOME/.kiro/powers/installed/$name"
for file in plugin.json mcp.json skills/*/SKILL.md; do
  cmp -s "$file" "$installed/$file" || fail "$file is missing from the installed power, or differs"
done

echo "OK: power '$name' installs, with its manifest, MCP config and all skills"

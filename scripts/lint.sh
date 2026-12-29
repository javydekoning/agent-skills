#!/usr/bin/env bash
# Validate this repo. Exits 1 when anything is wrong, 2 when it can't run.
#
#   - every SKILL.md has YAML frontmatter with `name` and `description`,
#     and `name` matches its folder
#   - every bots/<dir>/bot.yaml has name, slug and purpose, and every skill
#     and tool it lists exists
#   - mcp/servers.yaml is a well-formed catalog
#   - plugin.json and .claude-plugin/plugin.json have the same version
#   - Orca runtime files (MEMORY.md, bot.json, ...) are not in the repo; the
#     root AGENTS.md is this repo's own and is allowed
#   - a basic secret scan: API-key-looking strings, and token/password/secret
#     keys with literal values. Add `lint:allow-secret` to a line to accept
#     a false positive.
#
# Needs mikefarah yq v4. Usage: scripts/lint.sh

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
cd "$ROOT" || exit 2

errors=0
warnings=0
err() {
  printf 'ERROR  %s\n' "$*"
  errors=$((errors + 1))
}
warn() {
  printf 'WARN   %s\n' "$*"
  warnings=$((warnings + 1))
}

if ! command -v yq >/dev/null 2>&1; then
  echo "ERROR  yq not found. Install yq (macOS: brew install yq)."
  exit 2
fi
case "$(yq --version 2>&1)" in
  *mikefarah*" version v4."*) ;;
  *)
    echo "ERROR  need mikefarah yq v4, found: $(yq --version 2>&1)"
    exit 2
    ;;
esac

SKILL_NAME_RE='^[a-z0-9]+(-[a-z0-9]+)*$' # Agent Skills naming rule
SLUG_RE='^[A-Za-z0-9][A-Za-z0-9._-]*$'
SERVER_NAME_RE='^[A-Za-z0-9][A-Za-z0-9._-]*$'
ENV_NAME_RE='^[A-Z_][A-Z0-9_]*$'
CONFIG_REF_RE='^[a-z0-9-]+\.[a-z_][a-z0-9_]*$'
CATALOG=mcp/servers.yaml

yaml_ok() { yq '.' "$1" >/dev/null 2>&1; }

# Print the string at EXPR in FILE, or nothing when it is missing or not a string.
ystr() { yq "$2 | select(tag == \"!!str\")" "$1" 2>/dev/null; }

# Fail on top-level keys of FILE (at EXPR) that are not in ALLOWED.
check_keys() { # file expr allowed-words label
  local k
  while IFS= read -r k; do
    case " $3 " in *" $k "*) ;; *) err "$4: unknown key '$k' (allowed: $3)" ;; esac
  done < <(yq "$2 | keys | .[]" "$1" 2>/dev/null)
}

trim() { printf '%s' "$1" | tr -s '[:space:]' ' ' | sed -e 's/^ //' -e 's/ $//'; }

# --- skills -------------------------------------------------------------------

skill_count=0

check_skill() { # skill folder, relative to ROOT
  local dir="$1" file="$1/SKILL.md" folder first fm name desc
  folder="$(basename "$dir")"
  skill_count=$((skill_count + 1))
  if [ ! -f "$file" ]; then
    err "$dir: skill folder has no SKILL.md"
    return
  fi
  first="$(head -n 1 "$file")"
  if [ "${first%$'\r'}" != "---" ]; then
    err "$file: must start with YAML frontmatter (first line ---)"
    return
  fi
  if ! fm="$(awk 'NR == 1 { next } /^---[[:space:]]*$/ { found = 1; exit } { print } END { exit !found }' "$file")"; then
    err "$file: frontmatter has no closing ---"
    return
  fi
  if ! printf '%s\n' "$fm" | yq '.' - >/dev/null 2>&1; then
    err "$file: frontmatter is not valid YAML"
    return
  fi
  if [ "$(printf '%s\n' "$fm" | yq 'tag' -)" != "!!map" ]; then
    err "$file: frontmatter must be YAML key: value pairs"
    return
  fi
  name="$(printf '%s\n' "$fm" | yq '.name | select(tag == "!!str")' -)"
  desc="$(printf '%s\n' "$fm" | yq '.description | select(tag == "!!str")' -)"
  if [ -z "$name" ]; then
    err "$file: frontmatter needs 'name'"
  else
    [ "$name" = "$folder" ] || err "$file: name '$name' must match its folder '$folder'"
    [[ $name =~ $SKILL_NAME_RE ]] || err "$file: name '$name' must be lowercase letters, digits and single hyphens"
    [ "${#name}" -le 64 ] || err "$file: name is longer than 64 characters"
  fi
  if [ -z "$(trim "$desc")" ]; then
    err "$file: frontmatter needs 'description'"
  elif [ "${#desc}" -gt 1024 ]; then
    err "$file: description is longer than 1024 characters"
  fi
}

for d in skills/*/ bots/*/skills/*/; do
  [ -d "$d" ] || continue
  check_skill "${d%/}"
done

# --- MCP catalog --------------------------------------------------------------

server_names=""
server_count=0
if [ ! -f "$CATALOG" ]; then
  err "$CATALOG: missing"
elif ! yaml_ok "$CATALOG"; then
  err "$CATALOG: not valid YAML"
else
  case "$(yq 'tag' "$CATALOG")" in
    '!!map') check_keys "$CATALOG" '.' "servers" "$CATALOG" ;;
    *) err "$CATALOG: must be a mapping with a top-level 'servers' key" ;;
  esac
  case "$(yq '.servers | tag' "$CATALOG" 2>/dev/null)" in
    '!!map' | '!!null') ;;
    *) err "$CATALOG: 'servers' must be a mapping of name -> server" ;;
  esac
  while IFS= read -r s; do
    [ -n "$s" ] || continue
    export S="$s" # yq reads it with strenv(S), so names are never spliced into expressions
    server_count=$((server_count + 1))
    server_names="$server_names$s"$'\n'
    label="$CATALOG: server '$s'"
    [[ $s =~ $SERVER_NAME_RE ]] || err "$label: name may only use letters, digits, '.', '_' and '-'"
    if [ "$(yq '.servers[strenv(S)] | tag' "$CATALOG")" != "!!map" ]; then
      err "$label: must be a mapping (url or command, auth, env)"
      continue
    fi
    check_keys "$CATALOG" '.servers[strenv(S)]' "url url_config command auth env description" "$label"
    url="$(ystr "$CATALOG" '.servers[strenv(S)].url')"
    cmd="$(ystr "$CATALOG" '.servers[strenv(S)].command')"
    auth="$(ystr "$CATALOG" '.servers[strenv(S)].auth')"
    url_config="$(ystr "$CATALOG" '.servers[strenv(S)].url_config')"
    sources=0
    for v in "$url" "$url_config" "$cmd"; do [ -z "$v" ] || sources=$((sources + 1)); done
    [ "$sources" = 1 ] || err "$label: needs exactly one of url, url_config or command (a non-empty string)"
    [ -z "$url_config" ] || [[ $url_config =~ $CONFIG_REF_RE ]] || err "$label: url_config must be <file>.<key> in ~/.config/ai-skills, never the URL"
    case "$url" in '' | http://* | https://*) ;; *) err "$label: url must start with http:// or https://" ;; esac
    case "$auth" in
      none | browser | env) ;;
      '') err "$label: needs auth: none, browser or env" ;;
      *) err "$label: auth '$auth' must be none, browser or env" ;;
    esac
    env_tag="$(yq '.servers[strenv(S)].env | tag' "$CATALOG")"
    case "$env_tag" in
      '!!null')
        [ "$auth" != env ] || err "$label: auth is env, so list the env var names under env"
        ;;
      '!!seq')
        if [ -n "$(yq '.servers[strenv(S)].env[] | select(tag != "!!str")' "$CATALOG")" ]; then
          err "$label: env must be a list of env var names"
        fi
        while IFS= read -r v; do
          [[ $v =~ $ENV_NAME_RE ]] || err "$label: env entry '$v' is not an env var NAME (A-Z, 0-9, _). Never put values here."
        done < <(yq '.servers[strenv(S)].env[] | select(tag == "!!str")' "$CATALOG")
        [ "$auth" = env ] || warn "$label: env is listed but auth is '$auth'"
        ;;
      *) err "$label: env must be a list of env var names" ;;
    esac
  done < <(yq '.servers | select(tag == "!!map") | keys | .[]' "$CATALOG" 2>/dev/null)
fi

# --- bots ---------------------------------------------------------------------

BOT_KEYS="name slug agent model effort purpose tools skills"
bot_count=0
slugs_seen=" "
names_seen=" "

# First paragraph of a SOUL.md, after its heading. Orca shows it as the bot's purpose.
soul_first_paragraph() {
  awk '/^[[:space:]]*$/ { if (started) exit; next }
       /^#/ && !started { next }
       { started = 1; print }' "$1"
}

# Check a list field (tools or skills) is a list of unique strings.
check_list() { # file field label
  case "$(yq ".$2 | tag" "$1")" in
    '!!null') return 1 ;;
    '!!seq') ;;
    *)
      err "$3: '$2' must be a list"
      return 1
      ;;
  esac
  if [ -n "$(yq ".$2[] | select(tag != \"!!str\")" "$1")" ]; then
    err "$3: every entry in '$2' must be a name (string)"
    return 1
  fi
  [ "$(yq ".$2 | length" "$1")" = "$(yq ".$2 | unique | length" "$1")" ] || err "$3: '$2' lists a name twice"
  return 0
}

for d in bots/*/; do
  [ -d "$d" ] || continue
  d="${d%/}"
  y="$d/bot.yaml"
  bot_count=$((bot_count + 1))
  [ -f "$d/SOUL.md" ] || err "$d: no SOUL.md"
  if [ ! -f "$y" ]; then
    err "$d: no bot.yaml"
    continue
  fi
  if ! yaml_ok "$y"; then
    err "$y: not valid YAML"
    continue
  fi
  if [ "$(yq 'tag' "$y")" != "!!map" ]; then
    err "$y: must be a mapping of key: value"
    continue
  fi
  check_keys "$y" '.' "$BOT_KEYS" "$y"

  for k in name slug purpose; do
    [ -n "$(trim "$(ystr "$y" ".$k")")" ] || err "$y: needs '$k' (a non-empty string)"
  done
  for k in agent model effort; do
    case "$(yq ".$k | tag" "$y")" in
      '!!null') ;;
      '!!str') [ -n "$(trim "$(ystr "$y" ".$k")")" ] || err "$y: '$k' is empty; remove it or set a value" ;;
      *) err "$y: '$k' must be a string" ;;
    esac
  done

  name="$(ystr "$y" '.name')"
  slug="$(ystr "$y" '.slug')"
  if [ -n "$slug" ]; then
    [[ $slug =~ $SLUG_RE ]] || err "$y: slug '$slug' must be a plain folder name (letters, digits, '.', '_', '-')"
    case "$slugs_seen" in *" $slug "*) err "$y: slug '$slug' is used by another bot" ;; esac
    slugs_seen="$slugs_seen$slug "
  fi
  if [ -n "$name" ]; then
    case "$names_seen" in *" $name "*) err "$y: name '$name' is used by another bot" ;; esac
    names_seen="$names_seen$name "
  fi

  if check_list "$y" tools "$y"; then
    while IFS= read -r t; do
      printf '%s' "$server_names" | grep -Fxq -- "$t" || err "$y: tool '$t' is not in $CATALOG"
    done < <(yq '.tools[]' "$y")
  fi

  if check_list "$y" skills "$y"; then
    while IFS= read -r s; do
      if ! [[ $s =~ $SKILL_NAME_RE ]]; then
        err "$y: skill '$s' is not a valid skill name"
      elif [ ! -f "skills/$s/SKILL.md" ]; then
        err "$y: skill '$s' is not in skills/ (no skills/$s/SKILL.md)"
      elif [ -d "$d/skills/$s" ]; then
        err "$y: skill '$s' is both a shared skill and in $d/skills/; rename one"
      fi
    done < <(yq '.skills[]' "$y")
  fi

  for f in "$d"/skills/*; do
    [ -e "$f" ] || continue
    [ -d "$f" ] || warn "$f: only skill folders belong in $d/skills/"
  done

  if [ -f "$d/SOUL.md" ]; then
    purpose="$(ystr "$y" '.purpose')"
    soul="$(soul_first_paragraph "$d/SOUL.md")"
    if [ -n "$purpose" ] && [ "$(trim "$purpose")" != "$(trim "$soul")" ]; then
      warn "$y: purpose differs from the first paragraph of SOUL.md (which is what Orca shows)"
    fi
    grep -q '^## How I work' "$d/SOUL.md" || warn "$d/SOUL.md: no '## How I work' section"
    grep -q '^## Never' "$d/SOUL.md" || warn "$d/SOUL.md: no '## Never' section"
  fi
done
[ "$bot_count" -gt 0 ] || warn "no bots under bots/"

# --- plugin manifests ---------------------------------------------------------

# Claude Code reads .claude-plugin/plugin.json and Kiro reads plugin.json.
manifest_version() { yq -r '.version | select(tag == "!!str")' "$1" 2>/dev/null; }
kiro_version="$(manifest_version plugin.json)"
claude_version="$(manifest_version .claude-plugin/plugin.json)"
if [ -z "$kiro_version" ] || [ -z "$claude_version" ]; then
  err "plugin.json and .claude-plugin/plugin.json: both need a 'version' string"
elif [ "$kiro_version" != "$claude_version" ]; then
  err "version differs: plugin.json has $kiro_version, .claude-plugin/plugin.json has $claude_version"
fi

# --- other YAML ---------------------------------------------------------------

for f in .github/workflows/*.yml .github/workflows/*.yaml; do
  [ -f "$f" ] || continue
  yaml_ok "$f" || err "$f: not valid YAML"
done

# --- files in the repo --------------------------------------------------------

for p in MEMORY.md memory/ bot.json AGENTS.md CLAUDE.md .omc/ '.env*'; do
  grep -Fxq -- "$p" .gitignore 2>/dev/null || err ".gitignore: must contain the line '$p'"
done

# Files git would commit (tracked or untracked, minus .gitignore), or every
# file when this isn't a git work tree.
in_git=0
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then in_git=1; fi
list_files() {
  if [ "$in_git" = 1 ]; then
    git ls-files -z --cached --others --exclude-standard
  else
    find . \( -name .git -o -name .omc \) -prune -o -type f -print0
  fi
}
[ "$in_git" = 1 ] || warn "not a git work tree: scanning every file, runtime-file check skipped"

PREFIX_RE='(^|[^A-Za-z0-9_])(AKIA[0-9A-Z]{16}|ASIA[0-9A-Z]{16}|gh[pousr]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{22,}|glpat-[A-Za-z0-9_-]{20,}|xox[abposr]-[A-Za-z0-9-]{10,}|sk-[A-Za-z0-9_-]{20,}|AIza[0-9A-Za-z_-]{35}|npm_[A-Za-z0-9]{36})|-----BEGIN ([A-Z]+ )*PRIVATE KEY-----'
KEY_RE="^[[:space:]]*(-[[:space:]]+)?(export[[:space:]]+)?[\"']?[A-Za-z0-9_.-]*(token|password|passwd|secret|api[_-]?key|access[_-]?key|private[_-]?key)[\"']?[[:space:]]*[:=]"

file_count=0
while IFS= read -r -d '' f; do
  f="${f#./}"
  [ -f "$f" ] || continue # tracked but deleted
  file_count=$((file_count + 1))

  if [ "$in_git" = 1 ]; then
    case "/$f" in
      /AGENTS.md) ;; # this repo's own instructions for agents
      */MEMORY.md | */bot.json | */AGENTS.md | */CLAUDE.md | */memory/* | */.omc/*)
        err "$f: Orca runtime file; it must stay out of git (see .gitignore)"
        ;;
      */.env*) err "$f: env files hold secrets; they must stay out of git" ;;
    esac
  fi

  while IFS= read -r hit; do
    case "$hit" in *lint:allow-secret*) continue ;; esac
    err "$f:${hit%%:*}: looks like an API key or private key"
  done < <(grep -nIE -e "$PREFIX_RE" -- "$f" 2>/dev/null)

  while IFS= read -r hit; do
    case "$hit" in *lint:allow-secret*) continue ;; esac
    err "$f:${hit%%:*}: secret webhook URL; put it in ~/.config/ai-skills and use url_config"
  done < <(grep -nIE -e '/api/webhook/[A-Za-z0-9_-]{16,}' -- "$f" 2>/dev/null)

  while IFS= read -r hit; do
    case "$hit" in *lint:allow-secret*) continue ;; esac
    line="${hit#*:}"
    value="$(printf '%s\n' "$line" | tr '[:upper:]' '[:lower:]' | sed -E "s/$KEY_RE//")"
    value="${value#"${value%%[![:space:]]*}"}"
    case "${value:0:1}" in \" | \') value="${value:1}" ;; esac
    # Empty, a reference ($VAR, ${{ secrets.X }}, {{ ... }}), a <placeholder> or a comment.
    case "${value:0:1}" in '' | \" | \' | '$' | '<' | '{' | '#') continue ;; esac
    word="${value%%[[:space:]#\"\']*}"
    case "$word" in null | '~' | none | true | false) continue ;; esac
    err "$f:${hit%%:*}: token/password/secret key with a literal value; reference an env var name instead"
  done < <(grep -nIiE -e "$KEY_RE" -- "$f" 2>/dev/null)
done < <(list_files)

# --- result -------------------------------------------------------------------

echo "checked: $skill_count skills, $bot_count bots, $server_count MCP servers, $file_count files scanned for secrets"
if [ "$errors" -gt 0 ]; then
  echo "lint: FAILED ($errors errors, $warnings warnings)"
  exit 1
fi
echo "lint: ok ($warnings warnings)"

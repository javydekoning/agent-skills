#!/usr/bin/env bash
# Sync the bots defined in this repo into Orca.
#
#   scripts/sync.sh                 dry run: print what would change, change nothing
#   scripts/sync.sh --apply         make the changes
#   scripts/sync.sh --bot <slug>    only one bot (its slug, or its folder under bots/)
#
# For each bots/<dir>/bot.yaml, into ~/.orca/bots/<slug>/:
#   SOUL.md   copied (never symlinked); dry run shows the diff
#   skills    the bot's own skills (bots/<dir>/skills/*) and the shared skills
#             listed in `skills:` are symlinked to skills/<name>. Only symlinks
#             that point into this repo are ever replaced or removed.
#   tools     `tools:` is compared with the bot's own tools from
#             `orca bot tools --json`: missing ones are added, extra ones removed.
#             Tools the bot inherits from Claude Code or Codex are not touched.
#   settings  agent, model and effort are applied with `orca bot set`.
#
# Never touches MEMORY.md, memory/, bot.json, AGENTS.md or CLAUDE.md. It reads
# bot.json only to check that bot.yaml's name matches the bot in that folder.
#
# Env: ORCA_CLI_COMMAND  Orca CLI to run (default: orca)
#      SYNC_BOTS_DIR     where bot homes live (default: ~/.orca/bots)
#
# A server with `url_config: <file>.<key>` has a secret URL: it is read from <key>
# in ~/.config/ai-skills/<file>.yaml and never printed.

set -uo pipefail

usage() { awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"; }

APPLY=0
ONLY=""
while [ $# -gt 0 ]; do
  case "$1" in
    --apply) APPLY=1 ;;
    --bot)
      if [ $# -lt 2 ] || [ -z "$2" ]; then
        echo "sync: --bot needs a slug" >&2
        exit 2
      fi
      ONLY="$2"
      shift
      ;;
    --bot=*) ONLY="${1#--bot=}" ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "sync: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
ORCA="${ORCA_CLI_COMMAND:-orca}"
BOTS_DIR="${SYNC_BOTS_DIR:-$HOME/.orca/bots}"
CATALOG="$ROOT/mcp/servers.yaml"

problems=0
warnings=0
say() { printf '  %s\n' "$*"; }
warn() {
  printf '  WARN %s\n' "$*"
  warnings=$((warnings + 1))
}
problem() {
  printf '  ERROR %s\n' "$*"
  problems=$((problems + 1))
}

# Set while handling a server with a secret URL, so output can hide it.
SECRET="" SECRET_NAME=""

# Replace the secret URL in text on stdin with its config reference.
redact() {
  local line
  while IFS= read -r line || [ -n "$line" ]; do
    [ -z "$SECRET" ] || line="${line//"$SECRET"/<$SECRET_NAME>}"
    printf '%s\n' "$line"
  done
}

# The value of a `<file>.<key>` reference in ~/.config/ai-skills/<file>.yaml.
config_file() { printf '%s/.config/ai-skills/%s.yaml' "$HOME" "${1%%.*}"; }
secret_value() {
  local f
  f="$(config_file "$1")"
  [ -f "$f" ] || return 0
  K="${1#*.}" yq '.[strenv(K)] // ""' "$f" 2>/dev/null
}

# A command, shell-quoted, for display.
show_cmd() {
  local out="" a
  for a in "$@"; do
    if [ -n "$SECRET" ] && [ "$a" = "$SECRET" ]; then
      out="$out <$SECRET_NAME>"
      continue
    fi
    out="$out $(printf '%q' "$a")"
  done
  printf '%s' "${out# }"
}

# change DESCRIPTION CMD...: run CMD with --apply, otherwise print it.
change() {
  local desc="$1"
  shift
  if [ "$APPLY" = 1 ]; then
    if (
      set -o pipefail
      "$@" 2>&1 | redact
    ); then say "done: $desc"; else problem "failed: $desc  [$(show_cmd "$@")]"; fi
  else
    say "would $desc"
    say "    \$ $(show_cmd "$@")"
  fi
}

in_repo() { case "$1" in "$ROOT"/*) return 0 ;; *) return 1 ;; esac }

# Absolute target of symlink $1, with its folder resolved when it exists.
link_target() {
  local t d
  t="$(readlink "$1")"
  case "$t" in /*) ;; *) t="$(dirname "$1")/$t" ;; esac
  d="$(dirname "$t")"
  if [ -d "$d" ]; then t="$(cd "$d" && pwd -P)/$(basename "$t")"; fi
  printf '%s\n' "$t"
}

# --- preflight ----------------------------------------------------------------

if ! command -v yq >/dev/null 2>&1; then
  echo "sync: yq not found. Install mikefarah yq v4 (macOS: brew install yq)." >&2
  exit 2
fi
if ! command -v "$ORCA" >/dev/null 2>&1; then
  echo "sync: Orca CLI not found: $ORCA (set ORCA_CLI_COMMAND)" >&2
  exit 2
fi
if ! lint_out="$("$ROOT/scripts/lint.sh" 2>&1)"; then
  printf '%s\n' "$lint_out"
  echo "sync: lint failed; fix it before syncing." >&2
  exit 1
fi
printf '%s\n' "$lint_out" | tail -n 1

if [ "$APPLY" = 1 ]; then
  echo "sync: APPLYING changes to $BOTS_DIR"
else
  echo "sync: dry run, nothing is changed. Run with --apply to make these changes."
fi

BOT_LIST_JSON=""
if ! BOT_LIST_JSON="$("$ORCA" bot list --json 2>/dev/null)" ||
  [ "$(printf '%s' "$BOT_LIST_JSON" | yq -p=json '.ok' 2>/dev/null)" != true ]; then
  BOT_LIST_JSON=""
  echo "sync: WARN couldn't run '$ORCA bot list --json'; tools and settings will be skipped."
  warnings=$((warnings + 1))
fi

# bot_field NAME FIELD: FIELD of the bot called NAME in `orca bot list`, or nothing.
bot_field() {
  [ -n "$BOT_LIST_JSON" ] || return 0
  printf '%s' "$BOT_LIST_JSON" | N="$1" F="$2" yq -p=json \
    '.result.bots[] | select((.name | downcase) == (strenv(N) | downcase)) | .[strenv(F)] // ""' 2>/dev/null |
    head -n 1
}

# --- SOUL.md ------------------------------------------------------------------

sync_soul() { # repo-bot-dir bot-home
  local src="$1/SOUL.md" dst="$2/SOUL.md"
  if [ -L "$dst" ]; then
    problem "SOUL.md: $dst is a symlink. Sync copies SOUL.md and won't write through a link; replace it with a plain file."
    return
  fi
  if [ -f "$dst" ] && cmp -s "$src" "$dst"; then
    say "SOUL.md: up to date"
    return
  fi
  if [ -f "$dst" ]; then
    say "SOUL.md: differs (- in Orca, + in repo):"
    diff -u -L "orca: $dst" -L "repo: ${src#"$ROOT"/}" "$dst" "$src" | sed 's/^/      /'
  else
    say "SOUL.md: not in the bot home yet"
  fi
  change "copy SOUL.md into the bot home" cp "$src" "$dst"
}

# --- skills -------------------------------------------------------------------

sync_skills() { # repo-bot-dir bot-home bot.yaml
  local dir="$1" sdir="$2/skills" y="$3" managed="" d n src link cur entry count=0

  # One "name<TAB>source folder" line per skill this repo manages for the bot.
  for d in "$dir"/skills/*/; do
    [ -f "${d}SKILL.md" ] || continue
    d="${d%/}"
    managed="$managed$(basename "$d")"$'\t'"$d"$'\n'
  done
  while IFS= read -r n; do
    [ -n "$n" ] || continue
    managed="$managed$n"$'\t'"$ROOT/skills/$n"$'\n'
  done < <(yq '.skills[]' "$y" 2>/dev/null)

  if [ ! -d "$sdir" ]; then
    if [ -e "$sdir" ] || [ -L "$sdir" ]; then
      problem "skills: $sdir is not a folder; leaving it"
      return
    fi
    [ -z "$managed" ] || change "create $sdir" mkdir "$sdir"
  fi

  while IFS=$'\t' read -r n src; do
    [ -n "$n" ] || continue
    count=$((count + 1))
    link="$sdir/$n"
    if [ -L "$link" ]; then
      cur="$(link_target "$link")"
      if [ "$cur" = "$src" ]; then
        say "skill $n: linked"
      elif in_repo "$cur"; then
        change "relink skill $n -> $src (was $cur)" ln -sfn "$src" "$link"
      else
        problem "skill $n: $link already links to $cur, outside this repo; leaving it. Remove that link by hand to let the repo manage $n."
      fi
    elif [ -e "$link" ]; then
      problem "skill $n: $link is a real folder the repo doesn't manage; leaving it. Move it away to let the repo manage $n."
    else
      change "link skill $n -> $src" ln -s "$src" "$link"
    fi
  done <<<"$managed"

  for entry in "$sdir"/*; do
    [ -L "$entry" ] || [ -e "$entry" ] || continue
    n="$(basename "$entry")"
    if printf '%s' "$managed" | cut -f1 | grep -Fxq -- "$n"; then continue; fi
    count=$((count + 1))
    if [ -L "$entry" ] && in_repo "$(link_target "$entry")"; then
      change "remove skill link $n (points into this repo, no longer listed)" rm "$entry"
    else
      say "skill $n: not managed by this repo; left alone"
    fi
  done

  [ "$count" -gt 0 ] || say "skills: none"
}

# --- tools (MCP servers) ------------------------------------------------------

sync_tools() { # bot-name bot.yaml
  local name="$1" y="$2" json msg want have inherited t url cmd auth envs
  if ! json="$("$ORCA" bot tools --bot "$name" --json 2>/dev/null)" ||
    [ "$(printf '%s' "$json" | yq -p=json '.ok' 2>/dev/null)" != true ]; then
    msg="$("$ORCA" bot tools --bot "$name" --json 2>&1 | yq -p=json '.error.message // ""' 2>/dev/null)"
    problem "tools: couldn't list them with '$ORCA bot tools --bot $name --json'${msg:+: $msg}; skipping tools"
    return
  fi
  want="$(yq '.tools[]' "$y" 2>/dev/null)"
  # Entries in `own` are read as strings or as objects with a name.
  have="$(printf '%s' "$json" | yq -p=json '.result.own[] | select(tag == "!!str") // .name' 2>/dev/null)"
  inherited="$(printf '%s' "$json" | yq -p=json '[.result.inherited[] | select(tag == "!!str") // .name] | join(", ")' 2>/dev/null)"

  if [ -z "$want" ] && [ -z "$have" ]; then say "tools: none in bot.yaml, none in Orca"; fi

  while IFS= read -r t; do
    [ -n "$t" ] || continue
    if printf '%s\n' "$have" | grep -Fxq -- "$t"; then
      say "tool $t: present"
      continue
    fi
    export T="$t"
    url="$(yq '.servers[strenv(T)].url // ""' "$CATALOG")"
    cmd="$(yq '.servers[strenv(T)].command // ""' "$CATALOG")"
    auth="$(yq '.servers[strenv(T)].auth // "none"' "$CATALOG")"
    SECRET_NAME="$(yq '.servers[strenv(T)].url_config // ""' "$CATALOG")"
    if [ -n "$SECRET_NAME" ]; then
      SECRET="$(secret_value "$SECRET_NAME")"
      if [ -z "$SECRET" ]; then
        problem "tool $t: no value for '${SECRET_NAME#*.}' in $(config_file "$SECRET_NAME"). The bot's profile-setup skill creates it."
        continue
      fi
      change "add tool $t (url from $(config_file "$SECRET_NAME"))" "$ORCA" bot tools add "$SECRET" --name "$t" --bot "$name"
      SECRET=""
    else
      change "add tool $t (${url:+url}${cmd:+command}: ${url:-$cmd})" "$ORCA" bot tools add "${url:-$cmd}" --name "$t" --bot "$name"
    fi
    case "$auth" in
      browser) say "    then sign it in once, by hand: $ORCA bot tools connect $t --bot $name" ;;
      env)
        envs="$(yq '.servers[strenv(T)].env // [] | join(", ")' "$CATALOG")"
        say "    it reads these env vars: $envs. They must be set where Orca starts the server; this repo only holds their names."
        ;;
    esac
  done <<<"$want"

  while IFS= read -r t; do
    [ -n "$t" ] || continue
    if printf '%s\n' "$want" | grep -Fxq -- "$t"; then continue; fi
    change "remove tool $t (not in bot.yaml)" "$ORCA" bot tools rm "$t" --bot "$name"
  done <<<"$have"

  if [ "$(printf '%s' "$json" | yq -p=json '.result.problems // {} | length' 2>/dev/null)" != 0 ]; then
    warn "tools: Orca reports problems (a browser sign-in may be missing: orca bot tools connect <name> --bot $name):"
    printf '%s' "$json" | yq -p=json -o=yaml '.result.problems' | sed -E 's#https?://[^[:space:]"]+#<url>#g; s/^/      /'
  fi
  [ -z "$inherited" ] || say "tools inherited from your Claude Code or Codex, not managed here: $inherited"
}

# --- agent, model, effort -----------------------------------------------------

sync_settings() { # bot-name bot.yaml
  local name="$1" y="$2" agent model effort cur_agent cur_model cur_effort new_agent=0
  local args=()
  agent="$(yq '.agent // ""' "$y")"
  model="$(yq '.model // ""' "$y")"
  effort="$(yq '.effort // ""' "$y")"
  if [ -z "$agent$model$effort" ]; then
    say "settings: no agent, model or effort in bot.yaml"
    return
  fi
  cur_agent="$(bot_field "$name" agent)"
  cur_model="$(bot_field "$name" model)"
  cur_effort="$(bot_field "$name" effort)"

  if [ -n "$agent" ]; then
    if [ "$agent" = "$cur_agent" ]; then
      say "agent: $agent (already set)"
    else
      args+=(--agent "$agent")
      new_agent=1
    fi
  fi
  # Switching agent clears the old model and effort, so send them again with it.
  if [ -n "$model" ]; then
    if [ "$new_agent" = 0 ] && [ "$model" = "$cur_model" ]; then
      say "model: $model (already set)"
    else
      args+=(--model "$model")
      [ "$new_agent" = 1 ] || [ -n "$cur_model" ] || say "model: Orca doesn't report the current model, so it is set on every --apply"
    fi
  fi
  if [ -n "$effort" ]; then
    if [ "$new_agent" = 0 ] && [ "$effort" = "$cur_effort" ]; then
      say "effort: $effort (already set)"
    else
      args+=(--effort "$effort")
      [ "$new_agent" = 1 ] || [ -n "$cur_effort" ] || say "effort: Orca doesn't report the current effort, so it is set on every --apply"
    fi
  fi
  if [ "${#args[@]}" -gt 0 ]; then
    change "set ${args[*]}" "$ORCA" bot set --bot "$name" "${args[@]}"
  fi
}

# --- main ---------------------------------------------------------------------

sync_bot() { # bot.yaml
  local y="$1" dir name slug home json_name orca_name
  dir="$(dirname "$y")"
  name="$(yq '.name' "$y")"
  slug="$(yq '.slug' "$y")"
  home="$BOTS_DIR/$slug"

  echo
  echo "== $name  (${dir#"$ROOT"/} -> $home)"
  if [ ! -d "$home" ]; then
    warn "skipped: $home doesn't exist. Create the bot in Orca first (orca bot create only offers a card the owner must accept), then sync again."
    return
  fi
  if [ -f "$home/bot.json" ]; then
    json_name="$(yq -p=json '.name // ""' "$home/bot.json" 2>/dev/null)"
    if [ -n "$json_name" ] && [ "$json_name" != "$name" ]; then
      problem "$home/bot.json names this bot '$json_name' but bot.yaml says '$name'. Fix name or slug in bot.yaml; skipping this bot."
      return
    fi
  fi

  sync_soul "$dir" "$home"
  sync_skills "$dir" "$home" "$y"

  if [ -z "$BOT_LIST_JSON" ]; then
    warn "tools and settings: skipped (orca bot list failed)"
    return
  fi
  orca_name="$(bot_field "$name" name)"
  if [ -z "$orca_name" ]; then
    problem "orca bot list has no bot named '$name'; tools and settings skipped. Check name in bot.yaml."
    return
  fi
  sync_tools "$name" "$y"
  sync_settings "$name" "$y"
}

matched=0
for y in "$ROOT"/bots/*/bot.yaml; do
  [ -f "$y" ] || continue
  if [ -n "$ONLY" ] && [ "$ONLY" != "$(yq '.slug' "$y")" ] && [ "$ONLY" != "$(basename "$(dirname "$y")")" ]; then
    continue
  fi
  matched=$((matched + 1))
  sync_bot "$y"
done

echo
if [ "$matched" = 0 ]; then
  if [ -n "$ONLY" ]; then echo "sync: no bot under bots/ has slug or folder '$ONLY'" >&2; else echo "sync: no bots under bots/"; fi
  exit 1
fi
mode="dry run"
[ "$APPLY" = 0 ] || mode="applied"
echo "sync: $mode, $matched bot(s), $warnings warning(s), $problems error(s)"
[ "$problems" = 0 ]

#!/bin/bash
# check_repos.sh — Status of all git repos under ~, and the weekly housekeeping report

set -uo pipefail

show_help() {
    cat << 'EOT'
check_repos.sh — Report status of all git repos under ~

  <repo>: clean                      no uncommitted changes
  <repo>: 2M/1A/3?                   M modified, A added, D deleted, R renamed, C copied, U conflicts, ? untracked
  … [https]                          transport of origin (GIT_HTTPS in ~/dotfiles/.setup.conf decides)
  … ~ init_project.sh: <what>        run init_project.sh in that repo; other people's repos are never flagged

Usage:
  check_repos.sh              Show all repos
  check_repos.sh -v           Show full git status output for each repo
  check_repos.sh --fix-list   Print a command per repo that needs init_project.sh
  check_repos.sh --weekly     Write the housekeeping report for all repos (runs by itself from .bash_extra)

  In a project these cover only that repo; in ~/dotfiles, or outside a repo, all of them:
  check_repos.sh --due        One line if housekeeping is due, else nothing (Claude's SessionStart hook)
  check_repos.sh --report     Show the open items
  check_repos.sh --done       Mark them as dealt with (in ~/dotfiles: its own, other repos keep theirs)
  check_repos.sh --share "…"  Recommend a lesson for all repos; the next housekeeping in ~/dotfiles picks it up
  check_repos.sh -h           Show this help
EOT
}

DOTFILES_DIR="$HOME/dotfiles"
source "$DOTFILES_DIR/lib/repo.sh"
load_git_protocols

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles"
REPORT="$STATE_DIR/housekeeping.txt"   # one item per line: repo path, tab, text
LESSONS="$STATE_DIR/lessons.txt"       # recommended with --share, removed by hand once decided

# The current repo (its main checkout, also from a worktree), "all" in dotfiles or outside a repo, nothing in others' repos
scope() {
    local dir
    dir=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || { echo all; return; }
    dir=$(dirname "$dir")
    if repo_is_dotfiles "$dir"; then echo all; elif repo_is_own "$dir"; then echo "$dir"; fi
}

path_id() { printf '%s' "${1//[^A-Za-z0-9]/-}"; }  # as Claude names its folders in ~/.claude/projects

# Its date says when the housekeeping of a repo was last done
done_marker() {
    if [ "$1" = all ] || [ "$1" = "$DOTFILES_DIR" ]; then echo "$STATE_DIR/housekeeping.done"
    else echo "$STATE_DIR/done/$(path_id "$1")"; fi
}

find_repos() {
    # Hidden folders hold caches, scratch clones and the agents' own repos, not projects
    find "$HOME" -mindepth 1 \( -name node_modules -o -name __pycache__ -o -name '.*' ! -name .git \) -prune \
        -o -name .git -type d -print -prune 2>/dev/null | sed 's|/\.git$||' | sort
}

needs_init() { (cd "$1" && bash "$DOTFILES_DIR/bin/bin/validate_project.sh" -q); }

change_summary() {
    local status="$1" kind n parts=()
    for kind in M A D R C U; do
        # porcelain format XY: X = staged, Y = unstaged
        n=$(grep -cE "^$kind|^ $kind" <<<"$status")
        [ "$n" -gt 0 ] && parts+=("$n$kind")
    done
    n=$(grep -cE '^\?\?' <<<"$status")
    [ "$n" -gt 0 ] && parts+=("$n?")
    (IFS=/; echo "${parts[*]}")
}

show_repos() {
    local repo status line todo url
    while IFS= read -r repo; do
        if $VERBOSE; then
            printf '\033[1m# git -C %s status\033[0m\n' "$repo"
            git -C "$repo" status
            echo ""
            continue
        fi
        status=$(git -C "$repo" status --porcelain 2>/dev/null)
        if [ -z "$status" ]; then line="$(basename "$repo"): clean"
        else line=$(printf '\033[1m%s: %s\033[0m' "$(basename "$repo")" "$(change_summary "$status")"); fi
        url=$(repo_url "$repo")
        case "$url" in
            "") line+=" [no remote]" ;;
            https://*) line+=" [https]" ;;
            *) line+=" [ssh]" ;;
        esac
        todo=$(needs_init "$repo") || true
        [ -n "$todo" ] && line+=$(printf ' \033[1;33m~ init_project.sh:\033[0m %s' "$todo")
        printf '%s\n' "$line"
    done < <(find_repos)
}

fix_list() {
    local repo
    while IFS= read -r repo; do
        [ -n "$(needs_init "$repo")" ] && printf '( cd "%s" && init_project.sh )\n' "$repo"
    done < <(find_repos)
}

# Report only, no LLM, no changes. Everything here needs a decision; /housekeeping helps with it.
item() { printf '%s\t%s\n' "$1" "$2"; }

# Memory notes in one of Claude's project folders, newer than the last housekeeping of that repo
new_notes() {  # $1=folder in ~/.claude/projects, $2=marker
    local newer=(); [ -e "$2" ] && newer=(-newer "$2")
    find "$HOME/.claude/projects/$1/memory" -name '*.md' ! -name MEMORY.md "${newer[@]}" 2>/dev/null | wc -l
}

weekly_report() {
    local repo out default merged gone n f ids=" "
    while IFS= read -r repo; do
        repo_is_own "$repo" || continue
        out=$(needs_init "$repo"); [ -n "$out" ] && item "$repo" "init_project.sh would: $out"

        default=$(repo_default_branch "$repo")
        # The checked-out branch (marked *) may simply have no commits yet
        merged=$(git -C "$repo" for-each-ref --merged "$default" --format='%(HEAD)%(refname:short)' refs/heads 2>/dev/null \
            | grep -vE '^\*' | tr -d ' ' | grep -vxE "$default|main|master|production" | tr '\n' ' ')
        [ -n "$merged" ] && item "$repo" "merged branches: $merged"
        gone=$(git -C "$repo" worktree list --porcelain 2>/dev/null | grep -c '^worktree ')
        [ "$gone" -gt 1 ] && item "$repo" "$((gone - 1)) extra worktree(s)"

        # Full history, private repos too: a repo can become public later
        if command -v gitleaks >/dev/null 2>&1; then
            # gitleaks also exits with 1 when it fails, so finds get their own code
            gitleaks detect --source "$repo" --no-banner --redact --log-level=fatal --exit-code 9 >/dev/null 2>&1
            case $? in
                0) ;;
                9) item "$repo" "gitleaks finds possible secrets in the history (cd there, run: gitleaks detect -v --redact)" ;;
                *) item "$repo" "gitleaks failed, the history was NOT fully scanned (cd there, run: gitleaks detect -v --redact)" ;;
            esac
        fi

        grep -qE '^[[:space:]]*minimumReleaseAgeExclude' "$repo/pnpm-workspace.yaml" 2>/dev/null \
            && item "$repo" "has release cooldown exemptions — remove those older than 7 days"
        n=$(wc -l 2>/dev/null < "$repo/AGENTS.md") && [ "$n" -gt 200 ] && item "$repo" "AGENTS.md has $n lines — trim it"

        repo_has_verify_skill "$repo" || item "$repo" "no verify skill — /init-project writes it, and updates AGENTS.md and the docs"

        f="$repo/.claude/settings.local.json"
        n=$(jq '[.permissions.allow[]?] | length' "$f" 2>/dev/null)
        [ "${n:-0}" -gt 0 ] && item "$repo" "$n commands approved permanently, to review"
        n=$(new_notes "$(path_id "$repo")" "$(done_marker "$repo")"); ids+="$(path_id "$repo") "
        [ "$n" -gt 0 ] && item "$repo" "$n new or changed memory notes to review"
    done < <(find_repos)

    command -v gitleaks >/dev/null 2>&1 || item "$DOTFILES_DIR" "gitleaks is missing: histories were NOT scanned for secrets"
    [ -s "$STATE_DIR/local-permissions.jsonl" ] && item "$DOTFILES_DIR" "permissions replaced by setup.sh, to review for sharing"
    for f in "$HOME"/.claude/projects/*/memory; do
        f=$(basename "$(dirname "$f")"); [[ "$ids" == *" $f "* ]] && continue
        n=$(new_notes "$f" "$(done_marker all)")
        [ "$n" -gt 0 ] && item "$DOTFILES_DIR" "$n new or changed memory notes in ~/.claude/projects/$f, to review"
    done
    return 0
}

weekly() {
    mkdir -p "$STATE_DIR"
    exec 9>"$STATE_DIR/housekeeping.lock"
    flock -n 9 || return 0  # another shell is already at it
    local text
    text=$(weekly_report)
    printf '%s' "${text:+$text$'\n'}" > "$REPORT"
}

open_items() {  # $1=scope
    local path text
    [ -n "$1" ] || return 0
    [ -s "$REPORT" ] && while IFS=$'\t' read -r path text; do
        [ -n "$text" ] || { text="$path"; path="$DOTFILES_DIR"; }  # a report from before 2026-12-28
        [ "$1" = all ] || [ "$1" = "$path" ] || continue
        [ "$(done_marker "$path")" -nt "$REPORT" ] || printf '%s: %s\n' "${path/#$HOME\//}" "$text"
    done < "$REPORT"
    [ "$1" = all ] && [ -s "$LESSONS" ] && sed 's/^/recommended for all repos: /' "$LESSONS"
    return 0
}

due() {
    local scope n marker; scope=$(scope); marker=$(done_marker "${scope:-all}")
    # The overview stays quiet after --done, until there's a new report or lesson
    [ "$scope" = all ] && [ "$marker" -nt "$REPORT" ] && ! [ "$LESSONS" -nt "$marker" ] && return 0
    n=$(open_items "$scope" | wc -l)
    [ "$n" -gt 0 ] || return 0
    echo "Housekeeping: $n item(s) are due$([ "$scope" = all ] && echo ", all repos together" || echo " in this repo"). Mention this to the user once and offer /housekeeping; don't start it unasked."
}

mark_done() {
    local scope marker; scope=$(scope); [ -n "$scope" ] || return 0
    marker=$(done_marker "$scope"); mkdir -p "$(dirname "$marker")" && touch "$marker"
}

share() {
    local scope text; scope=$(scope); text=$(tr -s '[:space:]' ' ' <<<"$1"); text="${text% }"
    [ -n "$text" ] || { echo "Usage: check_repos.sh --share \"<lesson>\""; exit 2; }
    [ "$scope" = all ] && scope="$DOTFILES_DIR"
    mkdir -p "$STATE_DIR" && echo "$text ($(basename "${scope:-$PWD}"), $(date +%F))" >> "$LESSONS" && echo "✓ Noted for the next housekeeping in ~/dotfiles"
}

VERBOSE=false
case "${1:-}" in
    "")           show_repos ;;
    -v|--verbose) VERBOSE=true; show_repos ;;
    --fix-list)   fix_list ;;
    --weekly)     weekly ;;
    --due)        due ;;
    --report)     open_items "$(scope)" ;;
    --done)       mark_done ;;
    --share)      share "${2:-}" ;;
    -h|--help)    show_help ;;
    *)            show_help; exit 2 ;;
esac

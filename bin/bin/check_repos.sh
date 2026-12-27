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
  check_repos.sh --weekly     Write the housekeeping report (runs by itself from .bash_extra)
  check_repos.sh --due        One line if housekeeping is due, else nothing (Claude's SessionStart hook)
  check_repos.sh --report     Show the report
  check_repos.sh --done       Mark the report as dealt with
  check_repos.sh -h           Show this help
EOT
}

DOTFILES_DIR="$HOME/dotfiles"
source "$DOTFILES_DIR/lib/repo.sh"
load_git_protocols

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles"
REPORT="$STATE_DIR/housekeeping.txt"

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
weekly_report() {
    local repo name out default merged gone n f
    while IFS= read -r repo; do
        repo_is_own "$repo" || continue
        name=$(basename "$repo")
        out=$(needs_init "$repo"); [ -n "$out" ] && echo "$name: init_project.sh would: $out"

        default=$(repo_default_branch "$repo")
        # The checked-out branch (marked *) may simply have no commits yet
        merged=$(git -C "$repo" for-each-ref --merged "$default" --format='%(HEAD)%(refname:short)' refs/heads 2>/dev/null \
            | grep -vE '^\*' | tr -d ' ' | grep -vxE "$default|main|master|production" | tr '\n' ' ')
        [ -n "$merged" ] && echo "$name: merged branches: $merged"
        gone=$(git -C "$repo" worktree list --porcelain 2>/dev/null | grep -c '^worktree ')
        [ "$gone" -gt 1 ] && echo "$name: $((gone - 1)) extra worktree(s)"

        # Full history, private repos too: a repo can become public later
        if command -v gitleaks >/dev/null 2>&1; then
            # gitleaks also exits with 1 when it fails, so finds get their own code
            gitleaks detect --source "$repo" --no-banner --redact --log-level=fatal --exit-code 9 >/dev/null 2>&1
            case $? in
                0) ;;
                9) echo "$name: gitleaks finds possible secrets in the history (cd there, run: gitleaks detect -v --redact)" ;;
                *) echo "$name: gitleaks failed, the history was NOT fully scanned (cd there, run: gitleaks detect -v --redact)" ;;
            esac
        fi

        grep -qE '^[[:space:]]*minimumReleaseAgeExclude' "$repo/pnpm-workspace.yaml" 2>/dev/null \
            && echo "$name: has release cooldown exemptions — remove those older than 7 days"
        n=$(wc -l 2>/dev/null < "$repo/AGENTS.md") && [ "$n" -gt 200 ] && echo "$name: AGENTS.md has $n lines — trim it"

        repo_has_verify_skill "$repo" || echo "$name: no verify skill — agents don't know how to check a change by running it"

        f="$repo/.claude/settings.local.json"
        n=$(jq '[.permissions.allow[]?] | length' "$f" 2>/dev/null)
        [ "${n:-0}" -gt 0 ] && echo "$name: $n local approvals to review for sharing"
    done < <(find_repos)

    command -v gitleaks >/dev/null 2>&1 || echo "gitleaks is missing: histories were NOT scanned for secrets"
    [ -s "$STATE_DIR/local-permissions.jsonl" ] && echo "permissions replaced by setup.sh to review for sharing"
    # Notes Claude made since the last housekeeping
    n=$(find "$HOME/.claude/projects" -path '*/memory/*.md' ! -name MEMORY.md -newer "$STATE_DIR/housekeeping.done" 2>/dev/null | wc -l)
    [ -e "$STATE_DIR/housekeeping.done" ] || n=$(find "$HOME/.claude/projects" -path '*/memory/*.md' ! -name MEMORY.md 2>/dev/null | wc -l)
    [ "$n" -gt 0 ] && echo "$n new or changed memory notes to review for sharing"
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

due() {
    [ -s "$REPORT" ] || return 0
    [ "$STATE_DIR/housekeeping.done" -nt "$REPORT" ] && return 0
    echo "Housekeeping: $(wc -l < "$REPORT") item(s) are due. Mention this to the user once and offer /housekeeping; don't start it unasked."
}

VERBOSE=false
case "${1:-}" in
    "")           show_repos ;;
    -v|--verbose) VERBOSE=true; show_repos ;;
    --fix-list)   fix_list ;;
    --weekly)     weekly ;;
    --due)        due ;;
    --report)     cat "$REPORT" 2>/dev/null ;;
    --done)       mkdir -p "$STATE_DIR"; touch "$STATE_DIR/housekeeping.done" ;;
    -h|--help)    show_help ;;
    *)            show_help; exit 2 ;;
esac

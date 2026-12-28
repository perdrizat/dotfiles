#!/bin/bash
# validate_project.sh — Check one repo's agent files and git setup. Read-only; init_project.sh fixes what it finds.
#
# Usage: validate_project.sh [-q]
#   -q   quiet: only print what init_project.sh would fix, as one line, and skip the GitHub lookup
#
# Expected layout:
#   AGENTS.md        instructions for agents (Claude Code, Codex, Antigravity and Pi all read it)
#   CONTRIBUTING.md  for people: setup, proposing a change
#   .claude/skills/  a verify skill: how to run and check a change (only a note, not every repo needs one)
#   .tmp/            agents' scratch dir, ignored by git
#   origin           HTTPS or SSH as set by GIT_HTTPS in ~/dotfiles/.setup.conf
#
# Exit codes: 0 = fine (notes don't count), 1 = init_project.sh has something to do, 2 = not our repo

DOTFILES_DIR="$HOME/dotfiles"
source "$DOTFILES_DIR/lib/repo.sh"
load_git_protocols

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'
QUIET=false; [ "${1:-}" = "-q" ] && QUIET=true
findings=()

row()  { $QUIET || printf "  %-18s %b  %s\n" "$1" "$2" "$3"; }
ok()   { row "$1" "${GREEN}✓ $2${NC}" "${3:-}"; }
note() { row "$1" "${YELLOW}~ $2${NC}" "${3:-}"; }
bad()  { row "$1" "${RED}x $2${NC}" "${3:-}"; findings+=("$4"); }

top=$(git rev-parse --show-toplevel 2>/dev/null) && cd "$top" || true
if [ -n "$top" ] && ! repo_is_own; then
    $QUIET || echo "Not one of your repos ($(repo_url)) — nothing to check."
    exit 2
fi

$QUIET || echo "Project check: $PWD"

is_link_to_contributing() { [ -L "$1" ] && [ "$(readlink "$1")" = "CONTRIBUTING.md" ]; }

if [ -f AGENTS.md ] && [ ! -L AGENTS.md ]; then
    ok AGENTS.md "Present"
    if [ -f CONTRIBUTING.md ]; then ok CONTRIBUTING.md "Present"; else bad CONTRIBUTING.md "Missing" "" "add CONTRIBUTING.md"; fi
elif [ -f CONTRIBUTING.md ]; then
    bad AGENTS.md "Old layout" "CONTRIBUTING.md is still the agents' file" "migrate to AGENTS.md"
else
    bad AGENTS.md "Missing" "" "create AGENTS.md"
fi

if [ -f AGENTS.md ] && [ ! -L AGENTS.md ]; then
    if is_link_to_contributing CLAUDE.md; then
        bad CLAUDE.md "Leftover link" "Claude reads it instead of AGENTS.md" "remove the CLAUDE.md link"
    elif [ -e CLAUDE.md ] || [ -e CLAUDE.local.md ]; then
        note CLAUDE.md "Exists" "Claude then ignores AGENTS.md, unless this file imports it (@AGENTS.md)"
    fi
    is_link_to_contributing GEMINI.md \
        && bad GEMINI.md "Leftover link" "from an older layout" "remove the GEMINI.md link"
    if grep -q TODO AGENTS.md; then note AGENTS.md "Has TODOs" "run /init-project in your agent"; fi
    for doc in PRODUCT DESIGN SECURITY; do
        [ -f "docs/$doc.md" ] && ! grep -qF "docs/$doc.md" AGENTS.md \
            && note "docs/$doc.md" "Not in AGENTS.md" "agents won't know when to read it"
    done
    if repo_has_verify_skill; then ok "verify skill" "Present"
    else note "verify skill" "Missing" "run /init-project in your agent: it also updates AGENTS.md and the docs"; fi
    grep -qxE '/?(AGENTS|CLAUDE|GEMINI)\.md' .gitignore 2>/dev/null \
        && bad .gitignore "Hides agent files" "AGENTS.md must be committed" "un-ignore AGENTS.md"
fi

if [ -d .tmp ] && grep -qxE '/?\.tmp/?' .gitignore 2>/dev/null; then ok .tmp/ "Present, ignored"
else bad .tmp/ "Missing" "scratch dir, ignored by git" "set up .tmp/"; fi

if [ -n "$top" ]; then
    url=$(repo_url)
    if [ -z "$url" ]; then
        note origin "No remote" "treat the repo as public until you know"
    elif repo_url_ok; then
        ok origin "$url"
    elif repo_is_dotfiles; then
        note origin "$url" "setup.sh switches this to $DOTFILES_PROTOCOL"
    else
        bad origin "$url" "want $PROJECT_PROTOCOL (GIT_HTTPS in ~/dotfiles/.setup.conf)" "switch origin to $PROJECT_PROTOCOL"
    fi
    hooks=$(git config --local --get core.hooksPath 2>/dev/null)
    [ -n "$hooks" ] && note "push guard" "Not active" "this repo uses its own hooks ($hooks)"
fi

# Visibility decides how main can be protected. Looked up every time, never stored: it can change.
if ! $QUIET && slug=$(repo_slug) && [ -n "$slug" ]; then
    visibility=$(gh api "repos/$slug" --jq .visibility 2>/dev/null)
    if ! [[ "$visibility" =~ ^(public|private|internal)$ ]]; then
        # No gh or no access: an anonymous request still tells public from the rest
        code=$(curl -s -m 10 -o /dev/null -w '%{http_code}' "https://api.github.com/repos/$slug" 2>/dev/null)
        visibility=unknown; [ "$code" = 200 ] && visibility=public
    fi
    branch=$(repo_default_branch)
    case "$visibility" in
        public)
            rules=$(gh api "repos/$slug/rules/branches/$branch" --jq length 2>/dev/null)
            if [[ "$rules" =~ ^[1-9] ]]; then ok visibility "Public" "$branch has a ruleset"
            else note visibility "Public" "$branch has no ruleset — import ~/dotfiles/lib/protect-main.json at https://github.com/$slug/settings/rules"; fi ;;
        private|internal) ok visibility "Private" "$branch is protected by the push guard only" ;;
        *) note visibility "Unknown" "treat it as public, and $branch as unprotected" ;;
    esac
fi

[ ${#findings[@]} -eq 0 ] && exit 0
if $QUIET; then
    printf '%s\n' "$(IFS=,; echo "${findings[*]}" | sed 's/,/, /g')"
else
    printf '\nTo fix:\n  ( cd "%s" && init_project.sh )\n' "$PWD"
fi
exit 1

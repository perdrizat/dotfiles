#!/bin/bash
# init_project.sh — Set up a new project, or bring an existing one up to date. Safe to run again.
#
# Usage: init_project.sh [project-name]     (in the project; name defaults to the directory name)
#
# New project:       AGENTS.md, CONTRIBUTING.md, .tmp/. Works before the first commit and without a remote.
# Existing project:  the old layout (CONTRIBUTING.md for agents, CLAUDE.md/AGENTS.md/GEMINI.md links to it) becomes
#                    a real AGENTS.md; origin switches to HTTPS or SSH as set by GIT_HTTPS in .setup.conf.
# The content (AGENTS.md, docs/, a verify skill) is an agent's job: the init-project skill, /init-project in Claude Code.
# File changes are left uncommitted for review. validate_project.sh lists what this would do.

set -euo pipefail

DOTFILES_DIR="$HOME/dotfiles"
source "$DOTFILES_DIR/lib/repo.sh"
load_git_protocols

in_git=false
if top=$(git rev-parse --show-toplevel 2>/dev/null); then in_git=true; cd "$top"; fi
PROJECT_NAME="${1:-$(basename "$PWD")}"

if $in_git && ! repo_is_own; then
    echo "x Not one of your repos ($(repo_url)) — nothing changed."
    exit 1
fi

is_link_to_contributing() { [ -L "$1" ] && [ "$(readlink "$1")" = "CONTRIBUTING.md" ]; }
agents_is_real() { [ -f AGENTS.md ] && [ ! -L AGENTS.md ]; }

# Drop lines from .gitignore in place (a plain redirect keeps links intact)
unignore_agent_files() {
    grep -qxE '/?(AGENTS|CLAUDE|GEMINI)\.md' .gitignore 2>/dev/null || return 0
    local rest
    rest=$(grep -vxE '/?(AGENTS|CLAUDE|GEMINI)\.md' .gitignore || true)
    if [ -n "$rest" ]; then printf '%s\n' "$rest" > .gitignore; else : > .gitignore; fi
    echo "✓ .gitignore no longer hides AGENTS.md"
}

write_contributing() {
    cat > CONTRIBUTING.md << EOT
# Contributing to ${PROJECT_NAME}

<!-- For people. Short and specific to this repo: how to set up, how to propose a change, how it gets merged. -->

Commands and conventions are in [AGENTS.md](AGENTS.md); they apply to people too.

1. Create a branch and make your change.
2. Run the check command from AGENTS.md.
3. Open a pull request that says what changed and how you tested it.
EOT
    echo "✓ Created CONTRIBUTING.md (for people — please adjust)"
}

# Why the tracked files can't be migrated right now; empty = go ahead
migration_blocker() {
    $in_git || return 0
    local branch default slug
    [ -n "$(git status --porcelain --untracked-files=no)" ] && { echo "there are uncommitted changes"; return; }
    git rev-parse --verify --quiet HEAD >/dev/null || return 0
    branch=$(git branch --show-current); default=$(repo_default_branch)
    [ "$branch" = "$default" ] || { echo "you're on '${branch:-a detached commit}', not on $default"; return; }
    # Another machine may have migrated already. Ask through gh: with SSH a fetch would need a YubiKey touch.
    slug=$(repo_slug)
    if [ -n "$slug" ]; then
        if ! gh api "repos/$slug" --silent 2>/dev/null; then
            echo "~ Couldn't check GitHub for an earlier migration. If another machine did it, undo this and pull." >&2
        elif gh api "repos/$slug/contents/AGENTS.md" --silent 2>/dev/null; then
            echo "GitHub already has AGENTS.md — run 'git pull' first"
        fi
    fi
}

status=0
migrated=false

# --- Agent files ---
if ! agents_is_real && [ -f CONTRIBUTING.md ] && [ ! -L CONTRIBUTING.md ]; then
    blocker=$(migration_blocker)
    if [ -n "$blocker" ]; then
        echo "x Not migrated to AGENTS.md: $blocker. The old layout keeps working; run init_project.sh again afterwards."
        status=1
    else
        for link in AGENTS.md CLAUDE.md GEMINI.md; do
            is_link_to_contributing "$link" || continue
            rm -f "$link"
        done
        if $in_git && git ls-files --error-unmatch CONTRIBUTING.md >/dev/null 2>&1; then
            unignore_agent_files
            git mv CONTRIBUTING.md AGENTS.md
            migrated=true
        else
            mv CONTRIBUTING.md AGENTS.md
        fi
        echo "✓ Renamed CONTRIBUTING.md to AGENTS.md. It still describes the old way of working."
        write_contributing
    fi
fi

if agents_is_real; then
    # Left behind when another machine did the migration and this one pulled it. Only ever removes links.
    for link in CLAUDE.md GEMINI.md; do
        if is_link_to_contributing "$link"; then rm -f "$link"; echo "✓ Removed the leftover $link link"; fi
    done
    unignore_agent_files
    [ -e CONTRIBUTING.md ] || write_contributing
elif [ ! -e CONTRIBUTING.md ] && [ ! -L AGENTS.md ]; then
    cat > AGENTS.md << EOT
# ${PROJECT_NAME}

<!-- For agents. Short and specific to this repo: only what the code doesn't show. -->

## Commands

- Check (run before every commit): \`TODO\`
- Run: \`TODO\`
- Verify a change in the real thing: \`.claude/skills/verify/SKILL.md\` (TODO)

## Conventions

- TODO

## Watch out for

- TODO
EOT
    echo "✓ Created AGENTS.md — the TODOs are filled in by /init-project"
    [ -e CONTRIBUTING.md ] || write_contributing
fi

# --- Scratch dir ---
[ -d .tmp ] || { mkdir -p .tmp; echo "✓ Created .tmp/"; }
if ! grep -qxE '/?\.tmp/?' .gitignore 2>/dev/null; then
    # Don't glue the entry onto an unterminated last line
    [ -s .gitignore ] && [ -n "$(tail -c1 .gitignore)" ] && echo >> .gitignore
    echo '.tmp/' >> .gitignore
    echo "✓ .gitignore: .tmp/"
fi

# Stage the whole migration, or 'git commit -a' and 'git diff HEAD' would leave out the new CONTRIBUTING.md
if $migrated; then
    git add CONTRIBUTING.md .gitignore
    echo "✓ Staged: AGENTS.md (the old CONTRIBUTING.md), a new CONTRIBUTING.md for people, .gitignore. Review with 'git diff --staged'."
fi

# --- Remote transport (dotfiles' own remote is setup.sh's job) ---
if $in_git && ! repo_url_ok && ! repo_is_dotfiles; then
    wanted=$(repo_wanted_url)
    git remote set-url origin "$wanted"
    echo "✓ origin is now $wanted"
fi

if agents_is_real && [ "$status" = 0 ] && project_is_unfinished; then
    echo "→ Next: start your agent here and run /init-project. It updates AGENTS.md, and writes the docs and the verify skill."
fi

$in_git || echo "~ Not a git repo yet: run 'git init' when you're ready."
exit $status

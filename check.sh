#!/bin/bash
# check.sh — The one check command for this repo: syntax, shellcheck, JSON, secrets. CI runs the same.
#
# Usage: check.sh [--hook]
#   --hook   for Claude's Stop hook: silent when fine or when nothing changed; on failure exit 2, so that
#            Claude sees the output and fixes it (once per stop)

cd "$(dirname "${BASH_SOURCE[0]}")" || exit 1

if [ "${1:-}" = "--hook" ]; then
    [ "$(jq -r '.stop_hook_active // false' 2>/dev/null)" = true ] && exit 0
    [ -z "$(git status --porcelain)" ] && exit 0
    out=$("./check.sh" 2>&1) && exit 0
    printf '%s\n' "$out" >&2
    exit 2
fi

failed=0
step() {  # $1=name, rest=command
    local name="$1" out; shift
    if out=$("$@" 2>&1); then echo "✓ $name"; else echo "x $name"; printf '%s\n' "$out"; failed=1; fi
}

# Tracked and new files, without ignored and deleted ones
mapfile -t files < <(git ls-files -co --exclude-standard | sort -u | while IFS= read -r f; do [ -f "$f" ] && [ ! -L "$f" ] && echo "$f"; done)
scripts=() jsons=()
for f in "${files[@]}"; do
    case "$f" in
        *.sh|git-hooks/hook|bash/.bash_*) scripts+=("$f") ;;
        *.json|*.json.template) jsons+=("$f") ;;
    esac
done

syntax() { local f rc=0; for f in "${scripts[@]}"; do bash -n "$f" || rc=1; done; return $rc; }
json()   { local f rc=0; for f in "${jsons[@]}"; do jq empty "$f" || { echo "in $f"; rc=1; }; done; return $rc; }
secrets() {
    local tmp rc=0
    gitleaks detect --no-banner --redact --verbose --log-level=error || rc=1        # history
    tmp=$(mktemp -d) || return 1                                                    # working tree
    printf '%s\0' "${files[@]}" | tar --null -T - -cf - | tar -xf - -C "$tmp"
    gitleaks detect --no-git --source "$tmp" --no-banner --redact --verbose --log-level=error || rc=1
    rm -rf "$tmp"
    return $rc
}

step "bash syntax" syntax
step "shellcheck" shellcheck -x -s bash -S warning "${scripts[@]}"
step "JSON" json
step "secrets (gitleaks)" secrets
exit $failed

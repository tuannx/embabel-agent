#!/usr/bin/env bash
# Sync fork with upstream and report changes
# Used by Hermes cron job — runs Tue/Thu 1:00 AM UTC
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
STATE_FILE="$REPO_DIR/.upstream-last-hash"

# Paths owned by tuannx/embabel-agent only — not in embabel/embabel-agent upstream.
FORK_ONLY_PATHS=(
  ".github/workflows/arcade-agent-analysis.yml"
  ".cursor/rules/arcade-architecture.mdc"
  ".github/FORK_ONLY.md"
  "scripts/sync-upstream.sh"
)

restore_stash_if_needed() {
  if [ "$STASH_NEEDED" = true ]; then
    echo ""
    echo "=== RESTORING LOCAL CHANGES ==="
    git stash pop 2>/dev/null || echo "Stash pop skipped (may have conflicts — check git stash list)"
  fi
}

cd "$REPO_DIR"

# ---- Stash local changes if any ----
STASH_NEEDED=false
# Do not treat untracked files as a stash request: `git stash pop` would
# otherwise consume an unrelated pre-existing stash when `git stash push`
# has nothing to save.
if ! git diff --quiet || ! git diff --cached --quiet; then
  STASH_NEEDED=true
  git stash push -m "auto-stash before upstream sync $(date +%Y-%m-%d_%H%M)" 2>/dev/null
fi

# ---- Fetch upstream ----
echo "=== FETCHING UPSTREAM ==="
git fetch upstream --tags 2>&1
git fetch origin main 2>&1

LAST_HASH=""
if [ -f "$STATE_FILE" ]; then
  LAST_HASH=$(cat "$STATE_FILE")
fi

CURRENT_HASH=$(git rev-parse upstream/main)

if [ "$LAST_HASH" = "$CURRENT_HASH" ] && git merge-base --is-ancestor "$CURRENT_HASH" main; then
  AHEAD=$(git rev-list --count "origin/main..main")
  BEHIND=$(git rev-list --count "main..origin/main")
  if [ "$AHEAD" = "0" ] && [ "$BEHIND" = "0" ]; then
    echo "NO_CHANGES: Already at $CURRENT_HASH and origin is synchronized"
  else
    echo "=== RECONCILING ORIGIN ($AHEAD ahead, $BEHIND behind) ==="
    if [ "$BEHIND" != "0" ]; then
      git merge --ff-only origin/main 2>&1 || {
        echo "ERROR: local main diverged from origin/main; resolve manually before syncing." >&2
        restore_stash_if_needed
        exit 1
      }
    fi
    git push --force-with-lease origin main 2>&1
    echo "$CURRENT_HASH" > "$STATE_FILE"
    echo "ORIGIN_SYNCHRONIZED: $CURRENT_HASH"
  fi
  restore_stash_if_needed
  exit 0
fi

# ---- Show new commits ----
if [ -n "$LAST_HASH" ]; then
  NEW_COUNT=$(git rev-list --count "${LAST_HASH}..upstream/main" 2>/dev/null || echo "0")
  echo "=== NEW COMMITS ($NEW_COUNT total) ==="
  git log --oneline "${LAST_HASH}..upstream/main" --format="%h %s" 2>/dev/null || true
else
  echo "=== CURRENT UPSTREAM HEAD ==="
  git log --oneline upstream/main -1
fi

# ---- Rebase fork commits onto upstream/main ----
echo ""
echo "=== REBASING ONTO UPSTREAM ==="
git checkout main
BEHIND_ORIGIN=$(git rev-list --count "main..origin/main")
if [ "$BEHIND_ORIGIN" != "0" ]; then
  if ! git merge --ff-only origin/main 2>&1; then
    echo "ERROR: local main is behind/diverged from origin/main; reconcile manually first." >&2
    restore_stash_if_needed
    exit 1
  fi
fi

if ! git rebase upstream/main 2>&1; then
  echo "ERROR: Rebase onto upstream/main conflicted; aborting rebase cleanly." >&2
  git rebase --abort 2>/dev/null || true
  restore_stash_if_needed
  exit 1
fi
echo "Rebase onto upstream/main successful."

for path in "${FORK_ONLY_PATHS[@]}"; do
  if [ ! -e "$path" ]; then
    echo "WARNING: expected fork-only path missing after rebase: $path" >&2
  fi
done

echo ""
echo "=== PUSHING TO FORK ==="
git push --force-with-lease origin main 2>&1

# ---- Restore local changes ----
restore_stash_if_needed

# ---- Show new releases (v-prefixed tags) ----
echo ""
echo "=== NEW RELEASES ==="
LATEST=$(git tag -l 'v*' --sort=-version:refname | head -3 2>/dev/null || true)
if [ -n "$LATEST" ]; then
  while IFS= read -r tag; do
    TAG_DATE=$(git log -1 --format=%cs "$tag" 2>/dev/null || echo "?")
    echo "$tag  ($TAG_DATE)"
  done <<< "$LATEST"
fi

# ---- Write state file (do this even if push failed) ----
echo "$CURRENT_HASH" > "$STATE_FILE"
echo ""
echo "STATE_UPDATED: $CURRENT_HASH"

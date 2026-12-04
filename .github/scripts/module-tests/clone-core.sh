#!/usr/bin/env bash
set -euo pipefail

OWNER="${OWNER:?}"
COMMIT_BRANCH="${COMMIT_BRANCH:?}"
CORE_URL="https://github.com/${OWNER}/etendo_core.git"
ETENDO_AI_CORE_BRANCH="${ETENDO_AI_CORE_BRANCH:-epic/ETP-3504}"

branch="main"
case "$COMMIT_BRANCH" in
  *-Y*) ;;
  develop*|feature/*|epic/*) branch="develop" ;;
esac

case "$COMMIT_BRANCH" in
  feature/*|epic/*)
    if git ls-remote --exit-code --heads "$CORE_URL" "$COMMIT_BRANCH" >/dev/null 2>&1; then
      branch="$COMMIT_BRANCH"
    fi
    ;;
esac

if [ "$OWNER" = "etendo-ai" ] && { [ "$branch" = "main" ] || [ "$branch" = "develop" ]; }; then
  branch="$ETENDO_AI_CORE_BRANCH"
fi

echo "Etendo Core: $branch"
git clone -q --depth 1 --branch "$branch" "$CORE_URL" etendo_core
printf 'Etendo Core\t%s\t%s\n' "$branch" "$(git -C etendo_core rev-parse --short HEAD)" > stack.tsv

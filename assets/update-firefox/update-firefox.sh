#!/bin/bash

set -euo pipefail

REPO="/home/ahann/Documents/GitHub/firefox-packaging"

AC_ONLINE=false
for SUPPLY in /sys/class/power_supply/*; do
    TYPE=$(cat "${SUPPLY}/type" 2>/dev/null || echo "")
    [[ "$TYPE" == "Mains" ]] || continue

    ONLINE=$(cat "${SUPPLY}/online" 2>/dev/null || echo 0)
    if [[ "$ONLINE" == "1" ]]; then
        AC_ONLINE=true
        break
    fi
done
if [[ "$AC_ONLINE" != true ]]; then
    echo "Skipping firefox-packaging update: AC power is disconnected."
    exit 0
fi

cd "$REPO"

# Ensure there are no uncommitted changes.
if [[ -n "$(git status --porcelain)" ]]; then
    echo "Aborting: working tree is not clean."
    exit 1
fi

echo "Fetching upstream..."
git fetch upstream

# Skip if upstream hasn't changed.
if git merge-base --is-ancestor upstream/f45 HEAD; then
    echo "Skipping update: already up to date with upstream/f45."
    exit 0
fi

# Remove the Release bump commit since it will cause a rebase conflict.
EXPECTED_COMMIT="Bump release to 9"
ACTUAL_COMMIT=$(git log -1 --format=%s)
if [[ "$ACTUAL_COMMIT" != "$EXPECTED_COMMIT" ]]; then
    echo "Aborting: expected '$EXPECTED_COMMIT', found '$ACTUAL_COMMIT'."
    exit 1
fi
echo "Removing '$EXPECTED_COMMIT' commit..."
git reset --hard HEAD~1

echo "Rebasing onto upstream/f45..."
if ! git rebase upstream/f45; then
    echo "Rebase failed. Aborting..."
    git rebase --abort
    exit 1
fi

echo "Setting Release to 9..."
sed -i '/^[[:space:]]*Release:/s/.*/Release:        9%{?dist}/' firefox.spec
git add firefox.spec
git commit -m "Bump release to 9"

echo "Force-pushing with fedpkg..."
fedpkg push -f

echo "Update completed successfully."

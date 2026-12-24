#!/usr/bin/env bash
# Merges the latest Exile-UI release into exile-ui/ and opens a pull request for it.
#
# Used by .github/workflows/upstream-sync.yml (on main, with GH_TOKEN). Steps:
#   1. Compare the latest stable upstream release with UPSTREAM; stop when it is the same commit,
#      or when a pull request for that release exists (open: still waiting; closed: declined).
#   2. Normalize the recorded and the new upstream tree like the original import (LF text files)
#      and cherry-pick the difference onto main: a three-way merge with the recorded release as
#      the base, so the fork's own changes stay and conflicts show up as conflicts.
#   3. Regenerate the derived data (data/ru/client.txt; the Russian name table when the stash
#      layouts changed), record the new base in UPSTREAM, raise VERSION, write release notes.
#   4. Commit on automation/upstream-sync-<tag>, push, open the pull request.
# Conflicts or a failed regeneration keep the pull request waiting for a person; otherwise the
# workflow runs the checks on it, merges it and releases (outputs: automerge, pr, head, version).
#
#   PREVIEW=true tools/upstream-sync.sh   # merge and report only: no push, no pull request
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"
source tools/upstream-sync-lib.sh
PREVIEW="${PREVIEW:-false}"
PWSH="${PWSH:-pwsh}"
output() { [[ -n "${GITHUB_OUTPUT:-}" ]] && echo "$1=$2" >> "$GITHUB_OUTPUT"; echo "$1=$2"; }

upstream="$(upstream_get UPSTREAM repository)"
base_tag="$(upstream_get UPSTREAM tag)"
base_sha="$(upstream_get UPSTREAM commit)"
remote="https://github.com/$upstream.git"

latest_tag="$(gh api "repos/$upstream/releases/latest" --jq .tag_name)"
[[ "$latest_tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Unexpected upstream tag: $latest_tag" >&2; exit 1; }
git fetch -q --no-tags "$remote" "+refs/tags/$base_tag:refs/upstream/base" "+refs/tags/$latest_tag:refs/upstream/new"
[[ "$(git rev-parse 'refs/upstream/base^{commit}')" == "$base_sha" ]] \
  || { echo "UPSTREAM says $base_tag is $base_sha, but the tag points elsewhere" >&2; exit 1; }
latest_sha="$(git rev-parse 'refs/upstream/new^{commit}')"
if [[ "$latest_sha" == "$base_sha" ]]; then
  echo "Up to date with $upstream $base_tag."
  exit 0
fi

branch="automation/upstream-sync-$latest_tag"
if [[ "$PREVIEW" != true ]]; then
  previous="$(gh pr list --base main --head "$branch" --state all --limit 20 \
    --json state,url --jq 'map("\(.state) \(.url)") | .[0] // empty')"
  if [[ -n "$previous" ]]; then
    echo "Exile-UI $latest_tag was already proposed: $previous"
    exit 0
  fi
  # a pull request for an older upstream release is superseded by this one (same base, more changes)
  gh pr list --base main --state open --limit 50 --json number,headRefName \
    --jq '.[] | select(.headRefName | startswith("automation/upstream-sync-")) | .number' |
    while read -r number; do
      gh pr close "$number" --delete-branch --comment "Superseded by the pull request for Exile-UI $latest_tag."
    done
fi

# 2. normalized base and new tree, then a three-way merge onto main
scratch="$(mktemp -d)"
trap 'git worktree remove --force "$scratch" >/dev/null 2>&1 || true; rm -rf "$scratch"' EXIT
git worktree add -q --detach "$scratch" HEAD
base_commit="$(cd "$scratch" && normalize_commit refs/upstream/base "Exile-UI $base_tag (normalized)")"
new_commit="$(cd "$scratch" && normalize_commit refs/upstream/new "Exile-UI $latest_tag (normalized)")"
git diff --quiet "$base_commit" "$new_commit" -- . ':!exile-ui' \
  || { echo "Normalizing touched files outside exile-ui/" >&2; exit 1; }
echo "Exile-UI $base_tag -> $latest_tag: $(git diff --name-only "$base_commit" "$new_commit" | wc -l) files changed upstream"

git switch -q -C "$branch"
reasons=()
if ! git -c user.name=PoE2PriceOverlay -c user.email=project@local.invalid cherry-pick --no-commit "$new_commit" > /dev/null 2>&1; then
  mapfile -t conflicts < <(git diff --name-only --diff-filter=U)
  [[ ${#conflicts[@]} -gt 0 ]] || { echo "cherry-pick failed without conflicts" >&2; exit 1; }
  reasons+=("merge conflicts in: ${conflicts[*]}")
  git add -A   # commit the conflict markers, so the pull request shows what to resolve
fi

# 3. derived data, upstream record, version and notes
if [[ ${#reasons[@]} -eq 0 ]]; then
  "$PWSH" -NoProfile -File tools/build-ru-client.ps1 > /dev/null \
    || reasons+=("tools/build-ru-client.ps1 failed: an item-header string of the English client changed")
  if ! git diff --quiet "$base_commit" "$new_commit" -- 'exile-ui/data/global/[stash-ninja] tabs 2.json'; then
    "$PWSH" -NoProfile -File tools/build-ru-names.ps1 \
      || reasons+=("the stash layouts changed and tools/build-ru-names.ps1 could not rebuild the Russian name table")
  fi
fi
upstream_set UPSTREAM "$latest_tag" "$latest_sha"
version="$(next_version "$(tr -d '[:space:]' < VERSION)" "$(git tag -l 'v*')")"
echo "$version" > VERSION
write_notes "releases/notes/v$version.md" "$version" "$upstream" "$base_tag" "$latest_tag"
git add -A
git diff --cached --check -- . ':!exile-ui' || reasons+=("whitespace errors outside exile-ui/")

title="chore(upstream): update Exile-UI to $latest_tag"
[[ ${#reasons[@]} -gt 0 ]] && title="$title (needs review)"
git -c user.name=PoE2PriceOverlay -c user.email=project@local.invalid -c commit.gpgSign=false \
  commit -q -m "$title" -m "Exile-UI $base_tag -> $latest_tag, release $version."
head="$(git rev-parse HEAD)"
git diff --stat HEAD~1 HEAD | tail -1
for reason in "${reasons[@]}"; do echo "needs review: $reason"; done

body="$(mktemp)"
{
  echo "Merges [Exile-UI $latest_tag](https://github.com/$upstream/releases/tag/$latest_tag) into \`exile-ui/\` (previous base: $base_tag)."
  echo "Comparison: https://github.com/$upstream/compare/$base_tag...$latest_tag"
  echo
  echo "- Release: **$version** (VERSION and \`releases/notes/v$version.md\` are in this pull request)."
  if [[ ${#reasons[@]} -eq 0 ]]; then
    echo "- The workflow runs the checks on this commit, merges it when they pass and publishes v$version."
  else
    echo "- **Needs review**, not merged automatically:"
    printf '  - %s\n' "${reasons[@]}"
    echo "- After resolving it here, merge, then push the tag \`v$version\` to publish the release."
  fi
} > "$body"

if [[ "$PREVIEW" == true ]]; then
  cat "$body"
  echo "Preview only: nothing pushed."
  exit 0
fi

git push -q origin "HEAD:refs/heads/$branch"
pr="$(gh pr create --base main --head "$branch" --title "$title" --body-file "$body")"
echo "Opened $pr"
output pr "$pr"
output head "$head"
output version "$version"
[[ ${#reasons[@]} -eq 0 ]] && output automerge true
exit 0

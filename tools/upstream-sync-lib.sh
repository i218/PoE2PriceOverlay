# Helpers for tools/upstream-sync.sh, kept apart so tests/sync/run.sh can test them.
# Plain bash + awk/sed only: the same code runs on the Ubuntu runner and in Git Bash.

# upstream_get FILE KEY: a value from the UPSTREAM file (key=value lines)
upstream_get() {
  awk -F= -v key="$2" '$1 == key { sub(/^[^=]*=/, ""); print; found = 1 } END { exit !found }' "$1"
}

# upstream_set FILE TAG COMMIT: record the Exile-UI release the fork is now based on
upstream_set() {
  local repository
  repository="$(upstream_get "$1" repository)"
  printf 'repository=%s\ntag=%s\ncommit=%s\n' "$repository" "$2" "$3" > "$1"
}

# is_version STRING: true for MAJOR.MINOR.PATCH without a leading v
is_version() {
  [[ "$1" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]
}

# next_version VERSION TAGS: the version to release. VERSION itself while it has no tag yet
# (an unreleased version on main), otherwise VERSION with the patch number raised.
# TAGS: the existing tags, one per line.
next_version() {
  local version="$1" tags="$2" major minor patch
  is_version "$version" || { echo "VERSION is not MAJOR.MINOR.PATCH: $version" >&2; return 1; }
  if ! grep -qxF "v$version" <<< "$tags"; then
    echo "$version"
    return
  fi
  IFS=. read -r major minor patch <<< "$version"
  echo "$major.$minor.$((patch + 1))"
}

# write_notes FILE VERSION UPSTREAM_REPO FROM_TAG TO_TAG: release notes for an automatic upstream
# update. A missing file gets the whole notes; an existing one (notes written by hand for an
# unreleased version) gets one bullet in its English part and one in its Russian part.
write_notes() {
  local file="$1" version="$2" repo="$3" from="$4" to="$5" url en ru
  url="https://github.com/$repo/releases/tag/$to"
  en="- Exile-UI updated from $from to $to ([upstream release notes]($url))."
  ru="- Exile-UI обновлён с $from до $to ([описание релиза Exile-UI]($url))."
  if [[ ! -f "$file" ]]; then
    {
      printf '# PoE2 Price Overlay %s\n\n' "$version"
      printf 'Updates Exile-UI to %s.\n\n' "$to"
      printf '%s\n\n## Русский\n\n%s\n' "$en" "$ru"
    } > "$file"
    return
  fi
  grep -qF -- "$en" "$file" && return
  awk -v en="$en" -v ru="$ru" '
    /^## / && !done_en { if (last != "") print ""; print en; print ""; done_en = 1 }
    { print; last = $0 }
    END { if (!done_en) { print ""; print en } else { print ru } }
  ' "$file" > "$file.tmp" && mv "$file.tmp" "$file"
}

# normalize_commit REF MESSAGE: in the current (scratch) worktree, replace exile-ui/ with the
# upstream tree REF the way the original import stored it (text files with LF line endings,
# export-ignored files included), commit it and print the commit id.
normalize_commit() {
  git rm -r -q --cached exile-ui
  rm -rf exile-ui
  git read-tree --prefix=exile-ui/ "$1"
  git -c core.autocrlf=true checkout-index -a -f -q
  git -c core.autocrlf=true add --renormalize exile-ui
  git -c core.autocrlf=true add -A exile-ui
  git -c user.name=PoE2PriceOverlay -c user.email=project@local.invalid -c commit.gpgSign=false \
    commit -q --allow-empty -m "$2"
  git rev-parse HEAD
}

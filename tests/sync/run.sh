#!/usr/bin/env bash
# Tests of tools/upstream-sync-lib.sh (run in CI and in Git Bash): bash tests/sync/run.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
source tools/upstream-sync-lib.sh
failures=0
check() { # check NAME EXPECTED ACTUAL
  if [[ "$2" == "$3" ]]; then echo "ok   $1"; else printf 'FAIL %s\n--- expected\n%s\n--- actual\n%s\n' "$1" "$2" "$3"; failures=$((failures + 1)); fi
}
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT

# UPSTREAM file
printf 'repository=Lailloken/Exile-UI\ntag=v1.67.2\ncommit=1562a81f\n' > "$temp/UPSTREAM"
check "upstream_get tag" "v1.67.2" "$(upstream_get "$temp/UPSTREAM" tag)"
check "upstream_get missing key fails" "fails" "$(upstream_get "$temp/UPSTREAM" nope > /dev/null && echo works || echo fails)"
upstream_set "$temp/UPSTREAM" v1.68.0 abcdef0
check "upstream_set keeps the repository" $'repository=Lailloken/Exile-UI\ntag=v1.68.0\ncommit=abcdef0' "$(cat "$temp/UPSTREAM")"
check "the repository's UPSTREAM is readable" "Lailloken/Exile-UI" "$(upstream_get UPSTREAM repository)"

# versions
check "released version gets the next patch" "0.2.1" "$(next_version 0.2.0 $'v0.1.0\nv0.1.1\nv0.2.0')"
check "an unreleased VERSION is released as is" "0.3.0" "$(next_version 0.3.0 $'v0.2.0')"
check "tag match is exact" "0.2.0" "$(next_version 0.2.0 $'v0.2.0-beta\nv10.2.0')"
check "patch 9 -> 10" "1.4.10" "$(next_version 1.4.9 v1.4.9)"
check "no tags yet" "0.1.0" "$(next_version 0.1.0 "")"
check "bad VERSION fails" "fails" "$(next_version v0.2 "" 2> /dev/null && echo works || echo fails)"

# release notes
write_notes "$temp/new.md" 0.2.1 Lailloken/Exile-UI v1.67.2 v1.68.0
check "new notes" "$(cat <<'EOF'
# PoE2 Price Overlay 0.2.1

Updates Exile-UI to v1.68.0.

- Exile-UI updated from v1.67.2 to v1.68.0 ([upstream release notes](https://github.com/Lailloken/Exile-UI/releases/tag/v1.68.0)).

## Русский

- Exile-UI обновлён с v1.67.2 до v1.68.0 ([описание релиза Exile-UI](https://github.com/Lailloken/Exile-UI/releases/tag/v1.68.0)).
EOF
)" "$(cat "$temp/new.md")"

printf '# PoE2 Price Overlay 0.3.0\n\n- Manual change\n\n## Русский\n\n- Ручное изменение\n' > "$temp/manual.md"
write_notes "$temp/manual.md" 0.3.0 Lailloken/Exile-UI v1.67.2 v1.68.0
write_notes "$temp/manual.md" 0.3.0 Lailloken/Exile-UI v1.67.2 v1.68.0   # a second run adds nothing
check "hand-written notes get one bullet per language" "$(cat <<'EOF'
# PoE2 Price Overlay 0.3.0

- Manual change

- Exile-UI updated from v1.67.2 to v1.68.0 ([upstream release notes](https://github.com/Lailloken/Exile-UI/releases/tag/v1.68.0)).

## Русский

- Ручное изменение
- Exile-UI обновлён с v1.67.2 до v1.68.0 ([описание релиза Exile-UI](https://github.com/Lailloken/Exile-UI/releases/tag/v1.68.0)).
EOF
)" "$(cat "$temp/manual.md")"

printf '# Notes\n\n- English only\n' > "$temp/english.md"
write_notes "$temp/english.md" 0.3.0 Lailloken/Exile-UI v1.67.2 v1.68.0
check "notes without a Russian part" $'# Notes\n\n- English only\n\n- Exile-UI updated from v1.67.2 to v1.68.0 ([upstream release notes](https://github.com/Lailloken/Exile-UI/releases/tag/v1.68.0)).' "$(cat "$temp/english.md")"

# normalize_commit: CRLF text from "upstream" is stored with LF, binary files stay as they are
repo="$temp/repo"
git init -q "$repo"
(
  cd "$repo"
  git config user.name test; git config user.email test@local.invalid; git config core.autocrlf false
  mkdir exile-ui; echo "fork" > exile-ui/a.txt; echo "outside" > keep.txt
  git add -A; git commit -q -m fork
  up="$(git commit-tree "$(printf '100644 blob %s\ta.txt\n100644 blob %s\tb.bin\n' \
    "$(printf 'one\r\ntwo\r\n' | git hash-object -w --stdin)" \
    "$(printf '\x00\x01\r\n\xff' | git hash-object -w --stdin)" | git mktree)" -m upstream)"
  commit="$(normalize_commit "$up" normalized)"
  printf '%s|%s|%s|%s\n' "$(git show "$commit:exile-ui/a.txt" | od -An -c | tr -s ' ')" \
    "$(git show "$commit:exile-ui/b.bin" | od -An -tx1 | tr -s ' ')" \
    "$(git show "$commit:keep.txt")" "$(git rev-parse "$commit^" | cut -c1-7)-$(git rev-parse HEAD~1 | cut -c1-7)"
) > "$temp/normalized"
check "normalize_commit" " o n e \n t w o \n| 00 01 0d 0a ff|outside|$(git -C "$repo" rev-parse HEAD~1 | cut -c1-7)-$(git -C "$repo" rev-parse HEAD~1 | cut -c1-7)" "$(cat "$temp/normalized")"

[[ $failures -eq 0 ]] && echo "All sync tests passed." || { echo "$failures sync test(s) failed"; exit 1; }

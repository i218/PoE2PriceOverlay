# Release packages

Build locally on Windows (Windows PowerShell 5.1 or PowerShell 7, Git 2.35+):

```powershell
powershell -ExecutionPolicy Bypass -File releases/build.ps1
```

The script first runs `tools/test.ps1` (it downloads the pinned AutoHotkey v1.1.37.02 into `tools/.ahk/` on first use, checking its SHA-256): the whole `Exile UI.ahk` must load without errors and the AutoHotkey unit tests in `tests/ahk/` must pass. Then it packages the **committed** source (`HEAD`). Outputs go here:

- `PoE2PriceOverlay-<version>-win.zip` — the portable package: the `exile-ui` app (Exile-UI's own `export-ignore` rules apply), `LICENSE.md` (MIT), `README.md`, `README.ru.md`, `RELEASE-NOTES.md` when `releases/notes/v<version>.md` exists, and `release.json` provenance (version, tag, commit, dirty flag, upstream base).
- `PoE2PriceOverlay-<version>-win.zip.sha256` — SHA-256 checksum.

Generated packages are ignored by Git and distributed through GitHub Releases. Existing output is never overwritten; for another build, choose a new `-OutputRoot`. A failed build may leave a `.staging-*` folder for diagnosis.

## Publish to GitHub

1. Update `VERSION`.
2. Add `releases/notes/v<version>.md` (English first; Russian may follow). Without it, GitHub generates release notes.
3. Commit and push the source to `main`, then create and push its version tag:

```powershell
git tag -a v0.1.0 -m "PoE2 Price Overlay 0.1.0"
git push origin v0.1.0
```

The `Publish release` workflow checks out that exact tag, checks that it matches `VERSION`, runs the checks on Windows, packages, and publishes the archive and its checksum to the repository's Releases tab. It can also be started manually from Actions with an **existing** tag.

### Release rules

The same rules as in the ServerPanel, Project Aces and ShimaRin repositories, implemented in `tools/github_release.py` and covered by `tests/release/`.

- **Checks on every push.** The `Checks` workflow runs the AutoHotkey load check and unit tests and the release-tool tests on every branch and pull request; documentation-only changes are skipped. A release starts only after `Checks` passes on the tag.
- **From `main` only.** The tag must point at a commit already on `main`; otherwise publishing is refused.
- **Draft → verify → publish.** The release is created as a draft, both files are uploaded and compared with GitHub by size and SHA-256, and only then is it published.
- **No silent replacement.** Re-running for an already published release only verifies its files; a mismatch fails the workflow and nothing is overwritten.
- **"Latest" only for the highest version.** A late or re-run build of an older version never becomes "latest".
- **Retention.** After a verified publish, the five newest stable releases and milestones `X.0.0` / `X.Y0.0` (every tenth minor) are kept. Older releases are deleted with their assets; their Git tags stay. Drafts, prereleases and immutable releases are never deleted.
- **One publisher at a time.** Publishes of different tags are queued, so "latest" and retention never race.

Only the publish job receives `contents: write`; checks and packaging have read access. The workflow uses the temporary built-in `GITHUB_TOKEN`, so no personal access token secret is required. Releases in a private repository remain private.

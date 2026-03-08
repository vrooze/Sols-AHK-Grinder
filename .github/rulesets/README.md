## GitHub Rulesets

These JSON files are intended for the GitHub Rulesets REST API.

Files:
- `branch-main.json`: protects `main` with PR + no force-push/delete.
- `tag-releases.json`: protects release tags (`v*` and `*.*.*`) from delete/retarget.

### Apply with `gh`

Replace `OWNER` and `REPO`, then run:

```bash
gh api \
  -X POST \
  -H "Accept: application/vnd.github+json" \
  /repos/OWNER/REPO/rulesets \
  --input .github/rulesets/branch-main.json

gh api \
  -X POST \
  -H "Accept: application/vnd.github+json" \
  /repos/OWNER/REPO/rulesets \
  --input .github/rulesets/tag-releases.json
```

### List existing rulesets

```bash
gh api -H "Accept: application/vnd.github+json" /repos/OWNER/REPO/rulesets
```

#!/bin/sh
# The tag job only reads notes. Local release targets own version changes.
set -eu
fail() { echo "$*" >&2; exit 1; }

notes() {
    awk -v heading="$1" '
        /^## / { active = ($0 == heading); matches += active; next }
        active { print; if (NF) content = 1 }
        END { if (matches != 1 || !content) exit 1 }
    ' CHANGELOG.md || fail "Expected one nonempty section for $1"
}

current=$(uv version --short)
mode=${1:-}
case "$mode" in
    notes)
        test "${2:-}" = "v$current" || fail "Expected tag v$current"
        heading=$(grep -E '^## [0-9]+\.[0-9]+\.[0-9]+ - [0-9]{4}-[0-9]{2}-[0-9]{2}$' CHANGELOG.md | head -1)
        case "$heading" in
            "## $current - "*) notes "$heading" ;;
            *) fail "Missing or stale release entry for $current" ;;
        esac
        exit 0 ;;
    initial)
        if grep -q '^## [0-9]' CHANGELOG.md; then fail "Initial release already recorded"; fi
        version=$current ;;
    patch|minor|major) version=$(uv version --bump "$mode" --short --dry-run --no-sync) ;;
    *) fail "Choose initial, patch, minor, major or notes TAG" ;;
esac
shift
test "$#" -le 1 || fail "Expected at most one option"
tag="v$version"
heading="## $version - $(date -u +%F)"
echo "$heading"
notes "## Unreleased"
case "${1:-}" in
    --dry-run) exit 0 ;;
    --no-push) push=no ;;
    '') push=yes ;;
    *) fail "Expected --dry-run or --no-push" ;;
esac

test "$(git branch --show-current)" = main || fail "Release from main"
test -z "$(git status --porcelain)" || fail "Commit or stash changes first"
git rev-parse --verify HEAD >/dev/null
if git show-ref --verify --quiet "refs/tags/$tag"; then fail "$tag already exists"; fi
if test "$push" = yes; then
    git fetch origin main --tags
    test "$(git rev-parse HEAD)" = "$(git rev-parse FETCH_HEAD)" || fail "Synchronize main with origin first"
    if git show-ref --verify --quiet "refs/tags/$tag"; then fail "$tag already exists"; fi
fi
uv lock --check
if test "$mode" != initial; then uv version "$version" --no-sync; fi
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
awk -v heading="$heading" '{ print } $0 == "## Unreleased" { print ""; print heading }' CHANGELOG.md > "$tmp"
cat "$tmp" > CHANGELOG.md
sh tools/release.sh notes "$tag" >/dev/null
make check
git add CHANGELOG.md pyproject.toml uv.lock
git commit -m "Release $tag"
git tag -a "$tag" -m "Release $tag"
if test "$push" = yes; then git push --atomic origin main "refs/tags/$tag"; fi

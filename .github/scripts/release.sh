#!/usr/bin/env bash
#
# Works out the next semantic version from Conventional Commits since the last tag,
# writes release notes, and (unless --dry-run) creates the tag and GitHub Release.
#
#   feat!: … / BREAKING CHANGE: …   -> major
#   feat: …                          -> minor
#   fix: … / perf: …                 -> patch
#   docs, chore, test, ci, refactor, style, build -> no release on their own
#
# Usage: release.sh [--dry-run]
# Needs: git history with tags (fetch-depth: 0). Without --dry-run also needs `gh` and GH_TOKEN.

set -euo pipefail

dry_run=false
[[ "${1:-}" == "--dry-run" ]] && dry_run=true

notes_file="${RUNNER_TEMP:-/tmp}/release-notes.md"
repo_url="${GITHUB_SERVER_URL:-https://github.com}/${GITHUB_REPOSITORY:-cliff-gor/Sentinel}"

# Only plain X.Y.Z tags count as releases.
last_tag=$(git tag --list --merged HEAD --sort=-v:refname | grep -E '^v?[0-9]+\.[0-9]+\.[0-9]+$' | head -n1 || true)

if [[ -n "$last_tag" ]] && [[ "$(git rev-list -n1 "$last_tag")" == "$(git rev-parse HEAD)" ]]; then
  echo "HEAD is already released as $last_tag. Nothing to do."
  exit 0
fi

range="${last_tag:+$last_tag..}HEAD"
bump=none
breaking=() features=() fixes=() perf=() other=()

subject_pattern='^([a-z]+)(\(([^)]*)\))?(!)?: (.+)$'

for sha in $(git rev-list --reverse --no-merges "$range"); do
  subject=$(git log -1 --format=%s "$sha")
  body=$(git log -1 --format=%b "$sha")
  short=$(git rev-parse --short "$sha")

  if [[ ! "$subject" =~ $subject_pattern ]]; then
    other+=("- ${subject} (${short})")
    continue
  fi

  type="${BASH_REMATCH[1]}"
  scope="${BASH_REMATCH[3]}"
  bang="${BASH_REMATCH[4]}"
  description="${BASH_REMATCH[5]}"
  line="- ${scope:+**${scope}:** }${description} (${short})"

  is_breaking=false
  if [[ -n "$bang" ]] || grep -qE '^BREAKING[ -]CHANGE:' <<<"$body"; then
    is_breaking=true
    note=$(sed -nE 's/^BREAKING[ -]CHANGE: *//p' <<<"$body" | head -n1)
    breaking+=("- ${scope:+**${scope}:** }${note:-$description} (${short})")
    bump=major
  fi

  case "$type" in
    feat)
      $is_breaking || features+=("$line")
      [[ "$bump" == none || "$bump" == patch ]] && bump=minor
      ;;
    fix)
      $is_breaking || fixes+=("$line")
      [[ "$bump" == none ]] && bump=patch
      ;;
    perf)
      perf+=("$line")
      [[ "$bump" == none ]] && bump=patch
      ;;
    *)
      $is_breaking || other+=("$line")
      ;;
  esac
done

if [[ "$bump" == none ]]; then
  echo "No feat, fix, perf or breaking commits since ${last_tag:-the start}. No release."
  exit 0
fi

current="${last_tag#v}"
IFS=. read -r major minor patch <<<"${current:-0.0.0}"
case "$bump" in
  major) major=$((major + 1)); minor=0; patch=0 ;;
  minor) minor=$((minor + 1)); patch=0 ;;
  patch) patch=$((patch + 1)) ;;
esac
next="${major}.${minor}.${patch}"

section() {
  local title="$1"; shift
  (( $# == 0 )) && return 0
  printf '### %s\n\n' "$title"
  printf '%s\n' "$@"
  printf '\n'
}

{
  section "⚠️ Breaking changes" ${breaking[@]+"${breaking[@]}"}
  section "Features" ${features[@]+"${features[@]}"}
  section "Bug fixes" ${fixes[@]+"${fixes[@]}"}
  section "Performance" ${perf[@]+"${perf[@]}"}
  section "Other changes" ${other[@]+"${other[@]}"}
  printf '### Install\n\n```swift\n.package(url: "%s.git", from: "%s")\n```\n\n' "$repo_url" "$next"
  if [[ -n "$last_tag" ]]; then
    printf '**Full changelog:** %s/compare/%s...%s\n' "$repo_url" "$last_tag" "$next"
  fi
} >"$notes_file"

echo "Release: ${last_tag:-none} -> ${next} (${bump})"
echo "----- release notes -----"
cat "$notes_file"
echo "-------------------------"

if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  echo "version=${next}" >>"$GITHUB_OUTPUT"
fi

if $dry_run; then
  echo "Dry run: no tag or release created."
  exit 0
fi

# Creates the tag on this exact commit and publishes the release in one step.
gh release create "$next" \
  --target "$(git rev-parse HEAD)" \
  --title "$next" \
  --notes-file "$notes_file" \
  --latest

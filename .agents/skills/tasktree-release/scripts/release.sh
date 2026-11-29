#!/usr/bin/env bash
set -euo pipefail

repo='paruma/tasktree2026'
app='tasktree'
usage() {
  echo "使い方: bash release.sh TAG [--desktop [--close-task-tree]]"
  echo 'push 済みのタグの CI・Release・SHA-256 を確認する。'
}
if [[ ${1:-} == --help ]]; then usage; exit 0; fi
tag=${1:-}
[[ $tag =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { usage >&2; exit 2; }
shift
desktop=false
close_app=false
for option in "$@"; do
  case "$option" in
    --desktop) desktop=true ;;
    --close-task-tree) close_app=true ;;
    *) usage >&2; exit 2 ;;
  esac
done
if $close_app && ! $desktop; then usage >&2; exit 2; fi
skill=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$skill/../../.."
commit=$(git rev-parse --verify "refs/tags/$tag^{commit}")
scratch=$(mktemp -d)
success=false
trap 'if $success; then rm -rf -- "$scratch"; else printf "作業ログと取得物: %s\n" "$scratch" >&2; fi' EXIT

run=
for attempt in 1 2 3 4; do
  run=$(gh run list -R "$repo" --workflow windows.yml --branch "$tag" --event push \
    --limit 10 --json databaseId,headSha --jq ".[] | select(.headSha == \"$commit\") | .databaseId" | sed -n '1p')
  if [[ -n $run ]]; then break; fi
  if [[ $attempt != 4 ]]; then sleep 60; fi
done
[[ -n $run ]] || { echo 'タグと一致する配布用 CI が見つかりません。' >&2; exit 1; }
printf 'CI: https://github.com/%s/actions/runs/%s\n' "$repo" "$run"
if ! gh run watch "$run" -R "$repo" --exit-status --interval 60 >"$scratch/ci.log" 2>&1; then
  tail -n 16 "$scratch/ci.log" >&2
  exit 1
fi
url=$(gh release view "$tag" -R "$repo" --json tagName,isDraft,isPrerelease,url \
  --jq "select(.tagName == \"$tag\" and (.isDraft or .isPrerelease | not)) | .url")
[[ -n $url ]] || { echo '指定タグの正式 Release が確認できません。' >&2; exit 1; }
archive="$app-windows-x64.zip"
gh release download "$tag" -R "$repo" --dir "$scratch" --pattern "$archive" --pattern SHA256SUMS.txt
read -r expected listed extra < <(tr -d '\r' < "$scratch/SHA256SUMS.txt")
expected=${expected#$'\xef\xbb\xbf'}
[[ $expected =~ ^[[:xdigit:]]{64}$ && ${listed#\*} == "$archive" && -z $extra ]] || {
  echo 'SHA256SUMS.txt の内容が想定と異なります。' >&2; exit 1;
}
(cd "$scratch" && printf '%s  %s\n' "$expected" "$archive" | sha256sum --check --status)
exe="$app.exe"
unzip -Z1 "$scratch/$archive" | awk -v exe="$exe" '$0 == exe { count++ } END { exit(count != 1) }'
unzip -p "$scratch/$archive" "$exe" > "$scratch/$exe"
sha=$(sha256sum "$scratch/$exe" | cut -d' ' -f1)
printf 'Release: %s\n公開 EXE SHA-256: %s\n' "$url" "$sha"
if $desktop; then
  flags=()
  if $close_app; then flags+=(-CloseTaskTree); fi
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(wslpath -w "$skill/scripts/install-desktop.ps1")" \
    -Version "$tag" -Source "$(wslpath -w "$scratch/$exe")" -ExpectedHash "$sha" "${flags[@]}"
fi
success=true

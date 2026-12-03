#!/usr/bin/env bash
# Adds the Windows preview to a GitHub release that already has the Mac files. Safe to run again.
#   scripts/windows-publish.sh <version> <folder>
set -euo pipefail

version=${1:?version}
dist=${2:?folder}
repo=donovanhiland/navi
tag="v$version"
marker="## Windows preview"
url="https://github.com/$repo/releases/download/$tag"

packages=()
installers=()
feeds=()
for arch in x64 arm64; do
  packages+=("$dist/Navi-$version-win-$arch-full.nupkg")
  installers+=("$dist/Navi-Windows-$arch-Setup.exe")
  feeds+=("$dist/releases.win-$arch.json")
done
for file in "${packages[@]}" "${installers[@]}" "${feeds[@]}"; do
  [[ -s $file ]] || { echo "Missing $file" >&2; exit 1; }
done

# The feeds go last: installed copies must not see an update before its package is there.
gh release upload "$tag" "${packages[@]}" "${installers[@]}" --repo "$repo" --clobber
gh release upload "$tag" "${feeds[@]}" --repo "$repo" --clobber

notes=$(gh release view "$tag" --repo "$repo" --json body --jq .body)
if [[ $notes != *"$marker"* ]]; then
  gh release edit "$tag" --repo "$repo" --notes "$notes

$marker

An early build for Windows 11. The menu and settings work. Captures, recording, clipboard
history, and talk to type are not built yet. It is not code signed, so Windows may show a warning.

- [Most PCs (x64)]($url/Navi-Windows-x64-Setup.exe)
- [ARM PCs]($url/Navi-Windows-arm64-Setup.exe)"
fi
echo "Done: https://github.com/$repo/releases/tag/$tag"

#!/usr/bin/env bash
set -euo pipefail
mkdir -p assets/fonts
base=https://raw.githubusercontent.com/rastikerdar/vazirmatn/v33.003
for weight in Regular Bold; do
  file="assets/fonts/Vazirmatn-${weight}.ttf"
  if [[ ! -s "$file" ]]; then curl -fL --retry 3 "$base/fonts/ttf/Vazirmatn-${weight}.ttf" -o "$file"; fi
  test -s "$file"
done
curl -fL --retry 3 "$base/OFL.txt" -o assets/fonts/Vazirmatn-OFL.txt

#!/usr/bin/env bash
# MAMI Asistan'ı yalnızca geçerli kullanıcı için kurar (root gerekmez).
# Kaldırmak için: ./install.sh --kaldir
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
data="${XDG_DATA_HOME:-$HOME/.local/share}"
app="$data/mami-asistan-app"
bin="$HOME/.local/bin"
desktop="$data/applications/mami-asistan.desktop"
icon="$data/icons/hicolor/256x256/apps/mami-asistan.png"

if [[ "${1:-}" == "--kaldir" ]]; then
  rm -rf "$app"
  rm -f "$bin/mami-asistan" "$desktop" "$icon"
  echo "Kaldırıldı. Kişisel veriler korunur: $data/com.muhammedapps.mamiasistan"
  exit 0
fi

[[ -x "$here/bundle/mami_asistan" ]] || { echo "bundle/ klasörü bulunamadı." >&2; exit 1; }
rm -rf "$app"
mkdir -p "$app" "$bin" "$(dirname "$desktop")" "$(dirname "$icon")"
cp -r "$here/bundle/." "$app/"
ln -sf "$app/mami_asistan" "$bin/mami-asistan"
sed "s|^Exec=.*|Exec=\"$app/mami_asistan\"|" "$here/mami-asistan.desktop" > "$desktop"
cp "$here/mami-asistan.png" "$icon"
echo "Kuruldu. Uygulama menüsünden 'MAMI Asistan' ile açabilirsiniz."

missing=()
for cmd in arecord espeak-ng ffmpeg notify-send; do
  command -v "$cmd" >/dev/null || missing+=("$cmd")
done
if ((${#missing[@]})); then
  echo "Bazı özellikler için eksik araçlar: ${missing[*]} (bkz. KURULUM.md)"
fi

#!/bin/sh
# Röntgen yardımcısını tek klasörlük program olarak derler (Python 3.11).
# Kullanım: tools/xray/build.sh HEDEF_KLASOR  ->  HEDEF_KLASOR/xray/xray
set -eu
dest=$(mkdir -p "$1" && cd "$1" && pwd)
src=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
python3 -m venv "$work/venv"
# --no-deps: mediapipe'ın gereksiz jax/sounddevice bağımlılıkları alınmaz.
"$work/venv/bin/pip" install -q --no-deps -r "$src/requirements.txt"
(cd "$src" && PYTHONDONTWRITEBYTECODE=1 "$work/venv/bin/python" test_gestures.py)
"$work/venv/bin/pyinstaller" --noconfirm --log-level WARN --name xray \
  --distpath "$dest" --workpath "$work/build" --specpath "$work" \
  --collect-data mediapipe --collect-binaries mediapipe \
  --exclude-module jax --exclude-module matplotlib --exclude-module tkinter "$src/xray.py"
# Kullanılmayan modeller (vücut, nesne, saç vb.) çıkarılır.
for d in "$dest"/xray/_internal/mediapipe/modules/*; do
  case ${d##*/} in
    face_detection|face_landmark|hand_landmark|palm_detection) ;;
    *) rm -rf "$d" ;;
  esac
done
"$dest/xray/xray" --selftest > "$work/test.jpg"
test -s "$work/test.jpg"
# Türkçe dil ayarında da açılmalı (I/ı yüzünden çökme yaşandı).
localedef -i tr_TR -f UTF-8 "$work/tr_TR.UTF-8"
LOCPATH="$work" LC_ALL=tr_TR.UTF-8 LANG=tr_TR.UTF-8 \
  "$dest/xray/xray" --selftest > "$work/test-tr.jpg"
test -s "$work/test-tr.jpg"
rm -rf "$work"
echo "Hazır: $dest/xray/xray"

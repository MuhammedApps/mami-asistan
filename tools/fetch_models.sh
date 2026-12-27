#!/usr/bin/env bash
# MAMI'nin dinleme modeli ve sesini indirir: fetch_models.sh <hedef klasör>
# Sonuç: <hedef>/model-tr (Vosk) ve <hedef>/voice-tr (Piper "fahrettin").
set -euo pipefail
dest=${1:?hedef klasör gerekli}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
voice=vits-piper-tr_TR-fahrettin-medium

curl -fsSL --retry 3 -o "$work/model.zip" \
  https://alphacephei.com/vosk/models/vosk-model-small-tr-0.3.zip
curl -fsSL --retry 3 -o "$work/voice.tar.bz2" \
  "https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/$voice.tar.bz2"
unzip -q "$work/model.zip" -d "$work"
tar -xjf "$work/voice.tar.bz2" -C "$work"
# Diğer dillerin sözlükleri gereksiz.
find "$work/$voice/espeak-ng-data" -maxdepth 1 -name '*_dict' \
  ! -name tr_dict ! -name en_dict -delete

mkdir -p "$dest"
rm -rf "$dest/model-tr" "$dest/voice-tr"
mv "$work/vosk-model-small-tr-0.3" "$dest/model-tr"
mv "$work/$voice" "$dest/voice-tr"

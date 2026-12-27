"""Derleme denetimi: MAMI'nin sesiyle cümle üretir ve 16 kHz WAV yazar.

Kullanım: smoke_voice.py <voice-tr klasörü> <çıktı.wav>
"""
import glob
import sys
import wave

import numpy as np
import sherpa_onnx

folder, out = sys.argv[1], sys.argv[2]
tts = sherpa_onnx.OfflineTts(sherpa_onnx.OfflineTtsConfig(
    model=sherpa_onnx.OfflineTtsModelConfig(
        vits=sherpa_onnx.OfflineTtsVitsModelConfig(
            model=glob.glob(f"{folder}/*.onnx")[0],
            tokens=f"{folder}/tokens.txt",
            data_dir=f"{folder}/espeak-ng-data"),
        num_threads=2)))
audio = tts.generate("Hey mami, saat kaç. Bilgisayarda müziği durdur.")
samples = np.asarray(audio.samples)
assert len(samples) > audio.sample_rate, "ses üretilemedi"
length = int(len(samples) * 16000 / audio.sample_rate)
resampled = np.interp(np.linspace(0, len(samples) - 1, length),
                      np.arange(len(samples)), samples)
with wave.open(out, "wb") as f:
    f.setnchannels(1)
    f.setsampwidth(2)
    f.setframerate(16000)
    f.writeframes((np.clip(resampled, -1, 1) * 32767).astype("<i2").tobytes())

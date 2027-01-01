"""Derleme denetimi: güçlü dinleme modeli indirilen dosyalarla Türkçe tanıyor mu?

Kullanım: smoke_deep.py <whisper klasörü> <16 kHz wav>
"""
import sys
import wave

import numpy as np
import sherpa_onnx

folder, path = sys.argv[1], sys.argv[2]
recognizer = sherpa_onnx.OfflineRecognizer.from_whisper(
    encoder=f"{folder}/small-encoder.int8.onnx",
    decoder=f"{folder}/small-decoder.int8.onnx",
    tokens=f"{folder}/small-tokens.txt",
    language="tr", task="transcribe", tail_paddings=1000, num_threads=2)
with wave.open(path, "rb") as f:
    samples = np.frombuffer(f.readframes(f.getnframes()), "<i2") / 32768
stream = recognizer.create_stream()
stream.accept_waveform(16000, samples.astype(np.float32))
recognizer.decode_stream(stream)
text = stream.result.text
print("Duyulan:", text)
assert "saat" in text.lower() or "müzi" in text.lower(), "Türkçe tanınamadı"

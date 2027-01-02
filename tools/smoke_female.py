"""Derleme denetimi: kadın sesi indirilen dosyalarla Türkçe ses üretiyor mu?"""
import sys

import sherpa_onnx

d = sys.argv[1] + "/"
tts = sherpa_onnx.OfflineTts(sherpa_onnx.OfflineTtsConfig(
    model=sherpa_onnx.OfflineTtsModelConfig(
        supertonic=sherpa_onnx.OfflineTtsSupertonicModelConfig(
            duration_predictor=d + "duration_predictor.int8.onnx",
            text_encoder=d + "text_encoder.int8.onnx",
            vector_estimator=d + "vector_estimator.int8.onnx",
            vocoder=d + "vocoder.int8.onnx",
            tts_json=d + "tts.json",
            unicode_indexer=d + "unicode_indexer.bin",
            voice_style=d + "voice.bin"),
        num_threads=2)))
config = sherpa_onnx.GenerationConfig()
config.sid = 1
config.num_steps = 6
config.extra = {"lang": "tr"}
audio = tts.generate("Merhaba efendim, size nasıl yardımcı olabilirim?", config)
assert len(audio.samples) > audio.sample_rate, "ses üretilemedi"
print("Ses:", len(audio.samples) / audio.sample_rate, "saniye")

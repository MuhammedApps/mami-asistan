"""Yapay el noktalarıyla hareket ve olay testleri (kamera gerekmez)."""

import numpy as np

from effects import SIZE, BookControls, Effects, classify

BASES = [(-40, -55), (-12, -70), (14, -66), (38, -54)]


def hand(kind, x=320.0, y=420.0):
    p = np.zeros((21, 2), np.float32)
    up = {"open": [1, 1, 1, 1], "point": [1, 0, 0, 0], "pinch": [1, 1, 1, 1],
          "fist": [0, 0, 0, 0], "thumb": [0, 0, 0, 0]}[kind]
    for f, (bx, by) in enumerate(BASES):
        base = 5 + f * 4
        steps = [1.0, 1.45, 1.8, 2.15] if up[f] else [1.0, 1.3, 1.05, 0.8]
        for i, k in enumerate(steps):
            p[base + i] = (bx * k if up[f] else bx, by * k)
    chain = {"open": [(-30, -20), (-60, -35), (-85, -50), (-108, -62)],
             "thumb": [(-30, -20), (-52, -50), (-56, -95), (-58, -135)],
             "fist": [(-30, -20), (-45, -38), (-30, -50), (-12, -52)],
             "point": [(-30, -20), (-45, -38), (-30, -50), (-12, -52)],
             "pinch": [(-30, -20), (-55, -55), (-70, -95), (-78, -140)]}[kind]
    p[1:5] = chain
    if kind == "pinch":
        p[8] = p[4] + (4, 2)
    return p + (x, y)


def run(controls, frames, dt=0.1, start=0.0):
    image = np.zeros((SIZE, SIZE, 3), np.uint8)
    found = []
    for i, hands in enumerate(frames):
        out, events = controls.apply(image, hands, start + i * dt)
        assert out.shape == image.shape
        found += events
    return found, out


for kind in ("open", "fist", "pinch", "point", "thumb"):
    assert classify(hand(kind)) == kind, (kind, classify(hand(kind)))

# Yumruk bir kez susturur.
found, _ = run(Effects(), [[hand("fist")]] * 20)
assert found == ["mute"], found

# Her efekt görüntüye bir şey çizer.
two = lambda k: [hand(k, 180), hand(k, 470)]
for hands in ([hand("open")], two("open"), [hand("pinch")], two("pinch"),
              two("point")):
    _, out = run(Effects(), [hands] * 4)
    assert out.any(), len(hands)

# Yumruktan açık ele geçiş patlama yapar.
effects = Effects()
run(effects, [[hand("fist")]] * 3 + [[hand("open")]])
assert len(effects.particles.age) > 200

# Kapatılan efekt çizilmez, susturma yine çalışır.
off = Effects()
off.enabled = set()
_, out = run(off, [[hand("open")]] * 4)
assert not out.any()
found, _ = run(off, [[hand("fist")]] * 20, start=5)
assert found == ["mute"], found

# Kitaplık: seçme bir kez, sayfa çevirme, başparmak ve yumruk.
found, _ = run(BookControls(), [[hand("pinch")]] * 8)
assert sum(e.startswith("select") for e in found) == 1, found
found, _ = run(BookControls(), [[hand("open", x)] for x in (150, 260, 380, 480)])
assert "swipe right" in found, found
found, _ = run(BookControls(), [[hand("thumb")]] * 10)
assert found.count("thumb") == 1, found
found, _ = run(BookControls(), [[hand("fist")]] * 10)
assert found.count("fist") == 1, found
found, _ = run(BookControls(), [[]])
assert found == ["point -1 -1"]
print("hareket testleri tamam")

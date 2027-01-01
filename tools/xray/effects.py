"""El hareketleri ve efektler. Tüm çizimler bu dosyada üretilir."""

import math
import os
import struct
import subprocess
import tempfile
from collections import deque

import cv2
import numpy as np

SIZE = 640
CHAINS = [[0, 1, 2, 3, 4], [0, 5, 6, 7, 8], [0, 9, 10, 11, 12],
          [0, 13, 14, 15, 16], [0, 17, 18, 19, 20]]
GOLD, FIRE, CYAN = (40, 170, 255), (30, 110, 255), (255, 220, 90)
# Arayüzden tek tek açılıp kapatılabilen efektler.
ALL = ("ates", "muhur", "kure", "patlama", "simsek", "iz")


def _up(p):
    """İşaretten serçeye hangi parmaklar açık."""
    return [float(np.linalg.norm(p[t] - p[0]))
            > float(np.linalg.norm(p[t - 2] - p[0])) * 1.15
            for t in (8, 12, 16, 20)]


def classify(p):
    """'open', 'fist', 'pinch', 'point', 'thumb' veya None."""
    palm = float(np.linalg.norm(p[9] - p[0]))
    if palm < 14:
        return None

    def reach(a, b):
        return float(np.linalg.norm(p[a] - p[b]))

    up = _up(p)
    thumb = reach(4, 17) > reach(3, 17) * 1.08 and reach(4, 5) > palm * 0.55
    if reach(4, 8) < palm * 0.28 and reach(8, 0) > palm * 1.15:
        return "pinch"
    if sum(up) >= 4:
        return "open"
    if not any(up):
        if thumb and p[2][1] - p[4][1] > palm * 0.45:
            return "thumb"
        return "fist"
    if up == [True, False, False, False]:
        return "point"
    if up == [True, True, False, False]:
        return "two"
    return None


def _xy(p):
    return (int(round(float(p[0]))), int(round(float(p[1]))))


def _palm(p):
    centre = (p[0] + p[5] + p[9] + p[13] + p[17]) / 5
    return centre, float(np.linalg.norm(p[9] - p[0]))


class Particles:
    """En fazla 900 parçacık; konum, hız, ömür ve renk dizileri."""

    def __init__(self, seed=1):
        self.rng = np.random.default_rng(seed)
        self.pos = np.zeros((0, 2))
        self.vel = np.zeros((0, 2))
        self.age = np.zeros(0)
        self.life = np.zeros(0)
        self.colour = np.zeros((0, 3))
        self.gravity = np.zeros(0)

    def emit(self, at, count, speed, life, colour, up=0.0, gravity=0.0):
        angle = self.rng.uniform(0, 2 * np.pi, count)
        v = self.rng.uniform(0.2, 1.0, count) * speed
        vel = np.stack([np.cos(angle) * v, np.sin(angle) * v - up], 1)
        self.pos = np.vstack([self.pos, np.tile(at, (count, 1))])[-900:]
        self.vel = np.vstack([self.vel, vel])[-900:]
        self.age = np.r_[self.age, np.zeros(count)][-900:]
        self.life = np.r_[self.life,
                          self.rng.uniform(0.4, 1.0, count) * life][-900:]
        self.colour = np.vstack(
            [self.colour, np.tile(colour, (count, 1))])[-900:]
        self.gravity = np.r_[self.gravity, np.full(count, gravity)][-900:]

    def step(self, dt, layer):
        self.age += dt
        keep = self.age < self.life
        for name in ("pos", "vel", "age", "life", "colour", "gravity"):
            setattr(self, name, getattr(self, name)[keep])
        self.vel[:, 1] += self.gravity * dt
        self.pos += self.vel * dt
        # Hız yönünde kuyruk; genç parçacık beyaza, yaşlısı kızıla çalar.
        for p, v, age, life, c in zip(self.pos, self.vel, self.age, self.life,
                                      self.colour):
            f = 1 - age / life
            hot = max(0.0, f - 0.6) * 2.0
            colour = (c[0] * f * f + 255 * hot, c[1] * f + 255 * hot * 0.8,
                      c[2] * min(1.0, f * 1.6) + 255 * hot)
            if -40 <= p[0] < SIZE + 40 and -40 <= p[1] < SIZE + 40:
                cv2.line(layer, _xy(p), _xy(p - v * 0.035),
                         tuple(float(min(255, x)) for x in colour),
                         1 + int(2 * f), cv2.LINE_AA)


def seal(layer, centre, radius, t):
    """Dönen halkalar, iç içe sekizgenler ve ışınlar."""
    r = float(radius)
    c = _xy(centre)

    def at(angle, k):
        return _xy(centre + np.array([np.cos(angle), np.sin(angle)]) * r * k)

    for k, w in ((1.0, 3), (0.9, 1), (0.55, 2), (0.2, 2)):
        cv2.circle(layer, c, max(1, int(r * k)), GOLD, w, cv2.LINE_AA)
    for turn, k in ((t * 0.9, 0.88), (-t * 0.9, 0.55)):
        corners = [at(turn + i * np.pi / 4, k) for i in range(8)]
        for i in range(8):
            cv2.line(layer, corners[i], corners[(i + 3) % 8], GOLD, 1,
                     cv2.LINE_AA)
    for i in range(36):
        a = -t * 0.5 + i * np.pi / 18
        cv2.line(layer, at(a, 0.9), at(a, 1.0 if i % 3 else 0.93), GOLD, 1,
                 cv2.LINE_AA)
    for i in range(6):
        a = t * 1.4 + i * np.pi / 3
        cv2.circle(layer, at(a, 0.72), max(1, int(r * 0.05)), GOLD, 1,
                   cv2.LINE_AA)
        cv2.line(layer, at(a, 0.2), at(a, 0.5), GOLD, 1, cv2.LINE_AA)
    # Ters dönen üçgenler ve dış halkadaki boncuklar
    for turn, k in ((t * 0.6, 0.55), (-t * 0.6 + np.pi / 3, 0.55),
                    (-t * 1.2, 0.33), (t * 1.2 + np.pi / 3, 0.33)):
        corners = [at(turn + i * 2 * np.pi / 3, k) for i in range(3)]
        for i in range(3):
            cv2.line(layer, corners[i], corners[(i + 1) % 3], FIRE, 1,
                     cv2.LINE_AA)
    for i in range(24):
        cv2.circle(layer, at(t * 0.3 + i * np.pi / 12, 1.08), 2 + (i % 4 == 0),
                   GOLD, -1, cv2.LINE_AA)


def planet(layer, centre, radius, t):
    """Nokta örgülü dönen küre ve halkası."""
    r = float(radius)
    for k in range(5, 0, -1):  # içten dışa sönen çekirdek
        cv2.circle(layer, _xy(centre), max(1, int(r * k * 0.14)),
                   (150 - k * 22, 110 - k * 18, 40 - k * 6), -1, cv2.LINE_AA)
    for lat in np.linspace(-1.3, 1.3, 9):
        for lon in np.linspace(0, 2 * np.pi, 18, endpoint=False):
            a = lon + t * 1.3
            if np.cos(a) * np.cos(lat) < -0.15:
                continue
            p = centre + r * np.array([np.sin(a) * np.cos(lat), np.sin(lat)])
            cv2.circle(layer, _xy(p), 2, CYAN, -1, cv2.LINE_AA)
    cv2.circle(layer, _xy(centre), max(1, int(r)), CYAN, 1, cv2.LINE_AA)
    cv2.ellipse(layer, _xy(centre), (int(r * 1.6), max(1, int(r * 0.4))),
                -18, 0, 360, CYAN, 2, cv2.LINE_AA)


def lightning(layer, a, b, rng):
    d = b - a
    length = float(np.linalg.norm(d))
    if length < 10:
        return
    side = np.array([-d[1], d[0]]) / length
    for branch, width in ((1.0, 3), (1.8, 1), (1.8, 1)):
        k = np.linspace(0, 1, 14)
        jitter = rng.normal(0, length * 0.03 * branch, 14) * np.sin(k * np.pi)
        line = a + d * k[:, None] + side * jitter[:, None]
        cv2.polylines(layer, [np.round(line).astype(np.int32)], False,
                      (255, 235, 200), width, cv2.LINE_AA)


def skeleton(layer, hand):
    for chain in CHAINS:
        for a, b in zip(chain, chain[1:]):
            cv2.line(layer, _xy(hand[a]), _xy(hand[b]), (180, 160, 60), 1,
                     cv2.LINE_AA)
    for p in hand:
        cv2.circle(layer, _xy(p), 3, CYAN, -1, cv2.LINE_AA)


# Hareket → (başlangıç Hz, bitiş Hz, süre)
TONES = {"open": (220, 660, 0.25), "pinch": (880, 1320, 0.18),
         "point": (1200, 700, 0.12), "burst": (160, 40, 0.5),
         "two": (520, 780, 0.15), "thumb": (660, 990, 0.2)}


def tone(start, end, seconds, rate=22050):
    """Kayan bir sesi WAV baytları olarak üretir."""
    n = int(rate * seconds)
    t = np.arange(n) / rate
    freq = np.linspace(start, end, n)
    wave = np.sin(2 * math.pi * np.cumsum(freq) / rate)
    wave *= np.minimum(1, (n - np.arange(n)) / (n * 0.4)) * np.minimum(1, t * 80)
    data = (wave * 9000).astype(np.int16).tobytes()
    return struct.pack("<4sI4s4sIHHIIHH4sI", b"RIFF", 36 + len(data), b"WAVE",
                       b"fmt ", 16, 1, 1, rate, rate * 2, 2, 16, b"data",
                       len(data)) + data


class Sounds:
    """Efekt sesleri `aplay` ile çalınır; yoksa sessiz kalır."""

    def __init__(self):
        self.files, self.quiet_until, self.playing = {}, 0.0, None

    def play(self, name, now):
        if name not in TONES or now < self.quiet_until:
            return
        self.quiet_until = now + 0.3
        try:
            if name not in self.files:
                fd, path = tempfile.mkstemp(suffix=".wav", prefix="mami-")
                os.write(fd, tone(*TONES[name]))
                os.close(fd)
                self.files[name] = path
            if self.playing is not None:
                self.playing.poll()
            self.playing = subprocess.Popen(
                ["aplay", "-q", self.files[name]],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except OSError:
            pass


class Track:
    def __init__(self, hand, now):
        self.wrist = hand[0]
        self.gesture = None
        self.since = now
        self.fist_at = -10.0
        self.fired = False
        self.start = None  # açık elin kayma başlangıcı: (x, an)


class Effects:
    def __init__(self):
        self.particles = Particles()
        self.rng = np.random.default_rng(2)
        self.tracks = []
        self.trail = deque()
        self.show_skeleton = False
        self.enabled = set(ALL)
        self.power = 0.0  # arka planı karartma miktarı
        self.last = None
        self.sounds = None  # yardımcı program bağlar; testte sessiz
        self.quiet_until = 0.0

    def _sound(self, name, now):
        if self.sounds is not None and "ses" in self.enabled:
            self.sounds.play(name, now)

    def _command(self, gesture, track, hand, now, events):
        """Hareket komutları: müzik ve ekran görüntüsü."""
        if "komut" not in self.enabled or now < self.quiet_until:
            return
        act = None
        if gesture in ("thumb", "two") and not track.fired \
                and now - track.since > 1.0:
            track.fired = True
            act = "playpause" if gesture == "thumb" else "screenshot"
        elif gesture == "open":
            x = float(hand[9][0]) / SIZE
            if track.start is None or now - track.start[1] > 0.45:
                track.start = (x, now)
            elif abs(x - track.start[0]) > 0.3:
                act = "next" if x > track.start[0] else "previous"
                track.start = None
        if act:
            self.quiet_until = now + 1.5
            events.append("act " + act)

    def _match(self, hands, now):
        """Her eli önceki karedeki en yakın elle eşler."""
        old, self.tracks = list(self.tracks), []
        for hand in hands:
            best = min(old, default=None,
                       key=lambda t: np.linalg.norm(t.wrist - hand[0]))
            if best is None or np.linalg.norm(best.wrist - hand[0]) > 200:
                best = Track(hand, now)
            else:
                old.remove(best)
            best.wrist = hand[0]
            self.tracks.append(best)

    def apply(self, frame, hands, now):
        """(görüntü, olaylar) döndürür."""
        dt = 0.066 if self.last is None else min(0.2, max(0.0, now - self.last))
        self.last = now
        events = []
        layer = np.zeros_like(frame)
        self._match(hands, now)
        seen = {}
        for hand, track in zip(hands, self.tracks):
            gesture = classify(hand)
            centre, palm = _palm(hand)
            if gesture != track.gesture:
                if track.gesture == "fist":
                    track.fist_at = now
                if (gesture == "open" and now - track.fist_at < 0.8
                        and "patlama" in self.enabled):
                    self.particles.emit(centre, 260, 520, 1.1, (120, 220, 255),
                                        gravity=260)
                    self._sound("burst", now)
                else:
                    self._sound(gesture, now)
                track.gesture, track.since, track.fired = gesture, now, False
            if gesture == "fist" and not track.fired and now - track.since > 0.7:
                track.fired = True
                events.append("mute")
            self._command(gesture, track, hand, now, events)
            seen.setdefault(gesture, []).append((hand, centre, palm))

        opened = seen.get("open", [])
        if len(opened) == 1 and "ates" in self.enabled:
            _, centre, palm = opened[0]
            self.particles.emit(centre, 30, 110, 1.0, FIRE, up=200)
            self.particles.emit(centre, 12, 55, 0.6, (90, 210, 255), up=150)
            cv2.circle(layer, _xy(centre), int(palm * 0.9), FIRE, 2,
                       cv2.LINE_AA)
        elif len(opened) >= 2 and "muhur" in self.enabled:
            for _, centre, palm in opened[:2]:
                seal(layer, centre, palm * 1.5, now)
                angle = self.rng.uniform(0, 2 * np.pi)
                rim = centre + palm * 1.5 * np.array(
                    [np.cos(angle), np.sin(angle)])
                self.particles.emit(rim, 4, 60, 0.7, GOLD, gravity=90)

        pinches = [(h[4] + h[8]) / 2 for h, _, _ in seen.get("pinch", [])]
        if "kure" not in self.enabled:
            pinches = []
        if len(pinches) >= 2:
            gap = float(np.linalg.norm(pinches[0] - pinches[1]))
            planet(layer, (pinches[0] + pinches[1]) / 2,
                   np.clip(gap / 2, 30, 230), now)
        elif pinches:
            planet(layer, pinches[0],
                   np.clip(seen["pinch"][0][2] * 0.6, 25, 110), now)

        points = [h[8] for h, _, _ in seen.get("point", [])]
        if len(points) >= 2 and "simsek" in self.enabled:
            lightning(layer, points[0], points[1], self.rng)
            self.trail.clear()
        elif len(points) == 1 and "iz" in self.enabled:
            self.trail.append((points[0].copy(), now))
        while self.trail and now - self.trail[0][1] > 1.2:
            self.trail.popleft()
        for (a, at), (b, _) in zip(self.trail, list(self.trail)[1:]):
            f = max(0.0, 1 - (now - at) / 1.2)
            if np.linalg.norm(a - b) < 180:
                cv2.line(layer, _xy(a), _xy(b),
                         tuple(float(x * f) for x in CYAN), 1 + int(6 * f),
                         cv2.LINE_AA)

        self.particles.step(dt, layer)
        if self.show_skeleton:
            for hand in hands:
                skeleton(layer, hand)
        # İki katlı parıltı; efekt varken arka plan hafifçe kararır.
        lit = float(layer.any())
        self.power += (lit - self.power) * 0.25
        mid = cv2.GaussianBlur(cv2.resize(layer, (320, 320)), (0, 0), 3)
        wide = cv2.GaussianBlur(cv2.resize(layer, (80, 80)), (0, 0), 4)
        out = cv2.convertScaleAbs(frame, alpha=1 - 0.28 * self.power)
        out = cv2.addWeighted(out, 1.0,
                              cv2.resize(mid, (SIZE, SIZE)), 1.3, 0)
        out = cv2.addWeighted(out, 1.0,
                              cv2.resize(wide, (SIZE, SIZE)), 1.8, 0)
        return cv2.add(out, layer), events


class BookControls:
    """Kitaplık kipi: el hareketlerini arayüz olaylarına çevirir."""

    def __init__(self):
        self.gesture = None
        self.since = 0.0
        self.fired = False
        self.path = deque()
        self.quiet_until = 0.0

    def apply(self, frame, hands, now):
        events = []
        out = frame.copy()
        if not hands:
            self.gesture = None
            self.path.clear()
            return out, ["point -1 -1"]
        hand = hands[0]
        gesture = classify(hand)
        if gesture != self.gesture:
            self.gesture, self.since, self.fired = gesture, now, False
            if gesture == "pinch" and now >= self.quiet_until:
                p = (hand[4] + hand[8]) / 2 / SIZE
                events.append(f"select {p[0]:.3f} {p[1]:.3f}")
                self.quiet_until = now + 0.6
        tip = (hand[4] + hand[8]) / 2 if gesture == "pinch" else hand[8]
        events.append(f"point {tip[0] / SIZE:.3f} {tip[1] / SIZE:.3f}")
        cv2.circle(out, _xy(tip), 9, CYAN, 2, cv2.LINE_AA)
        if (gesture in ("thumb", "fist") and not self.fired
                and now - self.since > 0.6 and now >= self.quiet_until):
            self.fired = True
            events.append(gesture)
            self.quiet_until = now + 1.0

        # Açık el hızlıca yana kayarsa sayfa çevrilir.
        if gesture == "open":
            self.path.append((float(hand[9][0]) / SIZE, now))
            while now - self.path[0][1] > 0.5:
                self.path.popleft()
            moved = self.path[-1][0] - self.path[0][0]
            if abs(moved) > 0.28 and now >= self.quiet_until:
                events.append("swipe " + ("right" if moved > 0 else "left"))
                self.quiet_until = now + 0.9
                self.path.clear()
        else:
            self.path.clear()
        return out, events

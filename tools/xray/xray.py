"""MAMI Asistan "röntgen efekti" yardımcısı (yalnız Linux).

Kamerayı okur, yüz ve elleri bilgisayarda takip eder (görüntü hiçbir yere
gönderilmez), küçük kare pencerelerin içine çizim kemik bindirir ve kareleri
stdout'a MJPEG olarak yazar. Bu bir eğlence efektidir, gerçek röntgen değildir.

Kipler: xray (röntgen), effect (el efektleri), book (kitaplık hareketleri).
stdin komutları: "mode K", "skeleton 0|1"; röntgen için "move X Y" (0-1),
"size S" (0.2-1), "count N" (1-2). --stdin ile kareler de stdin'den gelir. Arayüze olaylar stderr'e "@" ile başlayan
satırlar olarak yazılır. stdin kapanınca program çıkar.
"""

import argparse
import locale
import os
import sys
import threading
import time
import types

import cv2
import numpy as np

from effects import ALL, BookControls, Effects, Sounds
from mouse import MouseControl, VirtualMouse

SIZE = 640

FACE_OVAL = [10, 338, 297, 332, 284, 251, 389, 356, 454, 323, 361, 288, 397,
             365, 379, 378, 400, 377, 152, 148, 176, 149, 150, 136, 172, 58,
             132, 93, 234, 127, 162, 21, 54, 103, 67, 109]
EYES = [[33, 133, 159, 145], [362, 263, 386, 374]]  # dış, iç, üst, alt
FINGERS = [[1, 2, 3, 4], [5, 6, 7, 8], [9, 10, 11, 12],
           [13, 14, 15, 16], [17, 18, 19, 20]]


class Box:
    def __init__(self, x=0.5, y=0.5, s=0.55):
        self.x, self.y, self.s = x, y, s

    def rect(self):
        side = int(self.s * SIZE)
        x0 = int(np.clip(self.x * SIZE - side / 2, 0, SIZE - side))
        y0 = int(np.clip(self.y * SIZE - side / 2, 0, SIZE - side))
        return x0, y0, x0 + side, y0 + side

    def contains(self, p, margin=40):
        x0, y0, x1, y1 = self.rect()
        return x0 - margin <= p[0] <= x1 + margin and \
            y0 - margin <= p[1] <= y1 + margin


class Boxes:
    def __init__(self):
        self.mouse_commands = []
        self.items = [Box()]
        self.grab = None  # (kutu, dx, dy)
        self.lock = threading.Lock()
        self.mode = "xray"
        self.skeleton = False
        self.effects = set(ALL)
        self.mirror = False

    def command(self, line):
        parts = line.split()
        if len(parts) == 2 and parts[0] == "mode":
            if parts[1] in ("xray", "effect", "book", "mouse"):
                self.mode = parts[1]
            return
        if len(parts) == 2 and parts[0] == "mouse":
            self.mouse_commands.append(parts[1])
            return
        if len(parts) == 2 and parts[0] == "mirror":
            self.mirror = parts[1] == "1"
            return
        if len(parts) == 2 and parts[0] == "skeleton":
            self.skeleton = parts[1] == "1"
            return
        if parts and parts[0] == "effects":
            self.effects = set(parts[1].split(",")) if len(parts) > 1 else set()
            return
        try:
            name, values = parts[0], [float(v) for v in parts[1:]]
            if not all(np.isfinite(values)):
                return
            with self.lock:
                if name == "move":
                    x, y = np.clip(values[:2], 0, 1)
                    box = min(self.items,
                              key=lambda b: (b.x - x) ** 2 + (b.y - y) ** 2)
                    box.x, box.y = float(x), float(y)
                elif name == "size":
                    for box in self.items:
                        box.s = float(np.clip(values[0], 0.2, 1))
                elif name == "count":
                    if values[0] >= 2 and len(self.items) == 1:
                        self.items = [Box(0.28, 0.4, 0.42),
                                      Box(0.72, 0.6, 0.42)]
                    elif values[0] < 2 and len(self.items) > 1:
                        self.items = [Box()]
                    self.grab = None
        except (IndexError, ValueError):
            pass

    def gesture(self, hands):
        """Tek elle sıkıştır: kutuyu taşı. İki elle: köşelerden boyutlandır."""
        pinches = []
        for p in hands:
            palm = np.linalg.norm(p[9] - p[0])
            if palm > 1 and np.linalg.norm(p[4] - p[8]) < palm * 0.28:
                pinches.append((p[4] + p[8]) / 2)
        with self.lock:
            if len(pinches) >= 2 and len(self.items) == 1:
                a, b = pinches[0], pinches[1]
                box = self.items[0]
                box.x, box.y = (a + b) / 2 / SIZE
                box.s = float(np.clip(np.max(np.abs(a - b)) / SIZE, 0.2, 1))
                self.grab = None
            elif len(pinches) == 1:
                p = pinches[0]
                if self.grab is None:
                    for box in self.items:
                        if box.contains(p):
                            self.grab = (box, box.x - p[0] / SIZE,
                                         box.y - p[1] / SIZE)
                            break
                if self.grab is not None:
                    box, dx, dy = self.grab
                    box.x = float(np.clip(p[0] / SIZE + dx, 0, 1))
                    box.y = float(np.clip(p[1] / SIZE + dy, 0, 1))
            else:
                self.grab = None


def _poly(points):
    return np.round(points).astype(np.int32)


def _smooth(points, per=6):
    """Kapalı Catmull-Rom eğrisi."""
    out = []
    n = len(points)
    for i in range(n):
        p0, p1, p2, p3 = (points[(i + k - 1) % n] for k in range(4))
        for t in np.linspace(0, 1, per, endpoint=False):
            out.append(0.5 * ((2 * p1) + (p2 - p0) * t +
                              (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t +
                              (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
    return np.array(out)


def _volume(mask, width):
    """Kenarı parlak, içi yarı saydam kemik görünümü."""
    dist = cv2.distanceTransform((mask > 0).astype(np.uint8), cv2.DIST_L2, 3)
    rim = np.exp(-dist / max(width, 1.0))
    return np.where(mask > 0, 0.36 + 0.58 * rim, 0).astype(np.float32)


def draw_skull(layer, f):
    across = f[454] - f[234]
    width = float(np.linalg.norm(across))
    if width < 24:
        return
    ux = across / width
    uy = np.array([-ux[1], ux[0]])
    if np.dot(f[152] - f[10], uy) < 0:
        uy = -uy
    eye_mid = (f[33] + f[263]) / 2

    def at(x, y):  # göz ortasına göre, yüz genişliği biriminde
        return eye_mid + ux * x * width + uy * y * width

    top = -0.78
    cranium = [at(0, top), at(0.30, top + 0.05), at(0.49, top + 0.24),
               at(0.55, -0.22), at(0.50, 0.02), at(0.44, 0.13),
               at(0.30, 0.24), f[410] * 0.6 + f[288] * 0.4,
               f[267], f[0], f[37],
               f[186] * 0.6 + f[58] * 0.4, at(-0.30, 0.24), at(-0.44, 0.13),
               at(-0.50, 0.02), at(-0.55, -0.22), at(-0.49, top + 0.24),
               at(-0.30, top + 0.05)]
    mask = np.zeros(layer.shape, np.uint8)
    cv2.fillPoly(mask, [_poly(_smooth(cranium))], 255)

    chin = f[152] + (f[152] - f[17]) * 0.04
    jaw = [f[234] * 0.9 + f[454] * 0.1, f[132] * 0.92 + f[1] * 0.08,
           f[172], f[150], f[176], chin, f[400], f[379], f[397],
           f[361] * 0.92 + f[1] * 0.08, f[454] * 0.9 + f[234] * 0.1,
           f[454] * 0.83 + f[234] * 0.17, f[288] * 0.78 + f[14] * 0.22,
           f[375], f[314], f[17] * 0.6 + f[14] * 0.4, f[84], f[146],
           f[58] * 0.78 + f[14] * 0.22, f[234] * 0.83 + f[454] * 0.17]
    cv2.fillPoly(mask, [_poly(_smooth(jaw, 4))], 255)
    bone = _volume(mask, width * 0.035)

    # Göz çukurları
    for outer, inner, up, down in EYES:
        c = (f[outer] + f[inner]) / 2
        w = np.linalg.norm(f[outer] - f[inner])
        side = np.sign(np.dot(c - eye_mid, ux)) or 1.0
        ring = []
        for a in np.linspace(0, 2 * np.pi, 20, endpoint=False):
            dx, dy = np.cos(a), np.sin(a)
            sag = 0.10 * w if dx * side > 0 and dy > 0 else 0.0
            ring.append(c + ux * dx * w * 0.74 +
                        uy * (dy * w * 0.55 + sag + w * 0.04))
        cv2.fillPoly(bone, [_poly(ring)], 0.07, cv2.LINE_AA)
        cv2.polylines(bone, [_poly(ring)], True, 0.95, max(1, int(width * .012)),
                      cv2.LINE_AA)
    # Burun boşluğu
    bridge = f[197] * 0.35 + f[5] * 0.65
    base = f[2] * 0.45 + f[1] * 0.55
    half = np.linalg.norm(f[98] - f[327]) * 0.40
    nose = [bridge, base - uy * half * 0.7 + ux * half * 0.55,
            base + ux * half, base + ux * half * 0.35 + uy * half * 0.2,
            base, base - ux * half * 0.35 + uy * half * 0.2,
            base - ux * half, base - uy * half * 0.7 - ux * half * 0.55]
    cv2.fillPoly(bone, [_poly(_smooth(nose, 4))], 0.05, cv2.LINE_AA)
    # Elmacık kemiği gölgeleri
    for a, b, c in ((116, 205, 172), (345, 425, 397)):
        hollow = [f[a] * 0.6 + f[b] * 0.4, f[b], f[c] * 0.55 + f[b] * 0.45]
        cv2.fillPoly(bone, [_poly(hollow)], 0.2, cv2.LINE_AA)

    # Şakak çukurları, kaş çıkıntısı ve elmacık yayları
    shade = np.zeros(layer.shape, np.float32)
    for side in (-1, 1):
        temple = [at(side * 0.50, -0.24), at(side * 0.37, -0.16),
                  at(side * 0.39, 0.02), at(side * 0.48, 0.0)]
        cv2.fillPoly(shade, [_poly(_smooth(temple, 4))], 0.22, cv2.LINE_AA)
    shade = cv2.GaussianBlur(shade, (0, 0), max(1.0, width * 0.02))
    bone = np.where(mask > 0, np.clip(bone - shade, 0, 1), bone)
    thick = max(1, int(width * 0.016))
    for brow in ((70, 63, 105, 66, 107), (336, 296, 334, 293, 300)):
        cv2.polylines(bone, [_poly([f[i] for i in brow])], False, 0.72,
                      thick, cv2.LINE_AA)
    for arch in ((133, 114, 100, 36, 205, 123, 234),
                 (362, 343, 329, 266, 425, 352, 454)):
        cv2.polylines(bone, [_poly([f[i] for i in arch[2:]])], False, 0.74,
                      thick, cv2.LINE_AA)

    # Ağız boşluğu ve dişler
    upper = [f[i] for i in (185, 40, 39, 37, 0, 267, 269, 270, 409)]
    lower = [f[i] for i in (375, 321, 405, 314, 17, 84, 181, 91, 146)]
    cv2.fillPoly(bone, [_poly(upper + lower)], 0.08, cv2.LINE_AA)
    gap = float(np.linalg.norm(f[13] - f[14]))
    tooth = width * 0.095
    rows = (([78, 191, 80, 81, 82, 13, 312, 311, 310, 415, 308], 1),
            ([78, 95, 88, 178, 87, 14, 317, 402, 318, 324, 308], -1))
    for ids, direction in rows:
        line = f[ids]
        step = np.r_[0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
        if step[-1] < 8:
            continue
        marks = np.linspace(step[-1] * 0.08, step[-1] * 0.92, 11)
        pts = np.stack([np.interp(marks, step, line[:, k]) for k in (0, 1)], 1)
        for i in range(10):
            a, b = pts[i], pts[i + 1]
            side = (b - a) * 0.10
            length = tooth * (1.0 - abs(i - 4.5) * 0.06)
            off = uy * direction * length
            back = uy * direction * min(gap * 0.1, 2) - off * 0.35
            quad = _poly([a + side + back, b - side + back,
                          b - side * 2 + off * 0.65, a + side * 2 + off * 0.65])
            cv2.fillConvexPoly(bone, quad, 0.93, cv2.LINE_AA)
            cv2.polylines(bone, [quad], True, 0.25, 1, cv2.LINE_AA)
    # Alın dikişi
    seam = [at(0.012 * np.sin(i * 2.4), top + 0.06 + i * 0.022)
            for i in range(12)]
    cv2.polylines(bone, [_poly(seam)], False, 0.3, 1, cv2.LINE_AA)
    np.maximum(layer, bone, out=layer)


def _bone(mask, a, b, ra, rb):
    """Uçları topuzlu, ortası ince tek kemik."""
    d = b - a
    n = np.linalg.norm(d)
    if n < 2:
        return
    d = d / n
    s = np.array([-d[1], d[0]])
    a2, b2 = a + d * ra * 0.7, b - d * rb * 0.7
    mid = (a2 + b2) / 2
    w = min(ra, rb) * 0.55
    shape = [a2 + s * ra * 0.9, mid + s * w, b2 + s * rb * 0.9,
             b2 - s * rb * 0.9, mid - s * w, a2 - s * ra * 0.9]
    cv2.fillPoly(mask, [_poly(shape)], 255)
    cv2.circle(mask, tuple(_poly(a2)), max(1, int(ra * 0.9)), 255, -1)
    cv2.circle(mask, tuple(_poly(b2)), max(1, int(rb * 0.9)), 255, -1)


def draw_hand(layer, p):
    palm = float(np.linalg.norm(p[9] - p[0]))
    if palm < 14:
        return
    r = palm * 0.085
    mask = np.zeros(layer.shape, np.uint8)
    wrist = p[0]
    up = (p[9] - wrist) / palm
    across = np.array([-up[1], up[0]])
    if np.dot(p[5] - p[17], across) < 0:
        across = -across
    for n, chain in enumerate(FINGERS):
        joints = p[chain]
        start = wrist + up * palm * 0.2 + across * palm * (0.22 - n * 0.11)
        if n:
            _bone(mask, start, joints[0], r * 0.95, r * 1.05)  # tarak kemiği
        else:
            _bone(mask, start, joints[0], r * 1.1, r * 1.1)
        taper = [1.0, 0.82, 0.68, 0.5]
        for i in range(3):
            _bone(mask, joints[i], joints[i + 1], r * taper[i],
                  r * taper[i + 1])
    for dx, dy, k in ((.2, .1, 1.1), (.04, .08, 1.2), (-.13, .08, 1.0),
                      (.15, .21, .9), (-.02, .22, 1.0), (-.19, .2, .85)):
        c = wrist + across * dx * palm + up * dy * palm
        cv2.ellipse(mask, tuple(_poly(c)), (int(r * k), int(r * k * .8)),
                    float(np.degrees(np.arctan2(up[1], up[0]))), 0, 360, 255, -1)
    # Önkol kemikleri
    for offset, k in ((0.13, 1.5), (-0.14, 1.15)):
        a = wrist + across * offset * palm - up * palm * 0.02
        b = a - up * palm * 1.5 + across * offset * palm * 0.3
        _bone(mask, a, b, r * k, r * k * 1.1)
    np.maximum(layer, _volume(mask, r * 0.35), out=layer)


_cache = {}


def _grain(shape):
    if ("grain", shape) not in _cache:
        rng = np.random.default_rng(7)
        noise = sum(
            cv2.resize(rng.random((shape[0] // k, shape[1] // k)).astype(
                np.float32), shape[::-1], interpolation=cv2.INTER_CUBIC) * w
            for k, w in ((3, 0.22), (9, 0.2), (28, 0.16)))
        _cache[("grain", shape)] = np.clip(0.73 + noise, 0.7, 1.25)
    return _cache[("grain", shape)]


def _scanlines(shape):
    if ("lines", shape) not in _cache:
        rows = 0.93 + 0.07 * np.cos(np.arange(shape[0]) * np.pi / 2)
        _cache[("lines", shape)] = np.repeat(
            rows[:, None], shape[1], 1).astype(np.float32)
    return _cache[("lines", shape)]


def render(frame, faces, hands, boxes):
    """Kutuların içini röntgen görünümüne çevirir."""
    bone = np.zeros(frame.shape[:2], np.float32)
    for face in faces:
        draw_skull(bone, face)
    for hand in hands:
        draw_hand(bone, hand)

    gray = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY).astype(np.float32)
    plate = cv2.merge([gray * 0.62 + 26, gray * 0.40 + 12, gray * 0.34 + 8])

    bone = bone * _grain(bone.shape)  # düz boya yerine kemik dokusu
    soft = cv2.GaussianBlur(bone, (0, 0), 0.8)
    small = cv2.resize(bone, (SIZE // 4, SIZE // 4))  # ışıma küçükte hızlı
    glow = cv2.resize(cv2.GaussianBlur(small, (0, 0), 2.6), bone.shape[::-1])
    tint = np.array([255, 236, 226], np.float32)  # BGR: mavimsi beyaz
    halo = np.array([230, 140, 150], np.float32)  # morumsu ışıma
    xray = plate + glow[..., None] * halo * 0.75
    xray *= _scanlines(bone.shape)[..., None]
    alpha = np.clip(soft, 0, 1)[..., None]
    xray = xray * (1 - alpha) + tint * alpha
    xray = np.clip(xray, 0, 255).astype(np.uint8)

    out = frame.copy()
    for box in boxes:
        x0, y0, x1, y1 = box.rect()
        out[y0:y1, x0:x1] = xray[y0:y1, x0:x1]
    for box in boxes:
        _brackets(out, box.rect())
    return out


def _brackets(img, rect):
    x0, y0, x1, y1 = rect
    x1, y1 = x1 - 1, y1 - 1
    arm = max(12, (x1 - x0) // 9)
    cyan = (235, 225, 60)
    cv2.rectangle(img, (x0, y0), (x1, y1), (200, 200, 200), 1)
    for x, sx in ((x0, 1), (x1, -1)):
        for y, sy in ((y0, 1), (y1, -1)):
            cv2.line(img, (x, y), (x + sx * arm, y), cyan, 3, cv2.LINE_AA)
            cv2.line(img, (x, y), (x, y + sy * arm), cyan, 3, cv2.LINE_AA)


def square(frame):
    h, w = frame.shape[:2]
    side = min(h, w)
    y, x = (h - side) // 2, (w - side) // 2
    return cv2.resize(frame[y:y + side, x:x + side], (SIZE, SIZE))


class Tracker:
    def __init__(self, still=False):
        # mediapipe çizim yardımcıları matplotlib ister; kullanmıyoruz ve
        # pakete koymuyoruz, boş bir modül yeterli.
        for name in ("matplotlib", "matplotlib.pyplot"):
            sys.modules.setdefault(name, types.ModuleType(name))
        import mediapipe as mp
        self.face = mp.solutions.face_mesh.FaceMesh(
            static_image_mode=still, max_num_faces=2,
            min_detection_confidence=0.5, min_tracking_confidence=0.5)
        self.hand = mp.solutions.hands.Hands(
            static_image_mode=still, max_num_hands=2, model_complexity=0,
            min_detection_confidence=0.5, min_tracking_confidence=0.5)

    def __call__(self, frame, faces=True):
        rgb = cv2.cvtColor(frame, cv2.COLOR_BGR2RGB)

        def points(found):
            return [np.array([[p.x * SIZE, p.y * SIZE] for p in m.landmark],
                             np.float32) for m in found or []]

        # Yüz takibi yalnız röntgende gerekir.
        found = self.face.process(rgb).multi_face_landmarks if faces else None
        return (points(found),
                points(self.hand.process(rgb).multi_hand_landmarks))


class Camera:
    """Kamerayı ayrı iş parçacığında okur; hep en yeni kare verilir."""

    def __init__(self, device, stop):
        live = device.startswith("/dev/")
        self.capture = cv2.VideoCapture(
            device, cv2.CAP_V4L2 if live else cv2.CAP_ANY)
        if live:
            # MJPG olmadan USB kameraların çoğu 1280x720'de ~10 kare verir.
            self.capture.set(cv2.CAP_PROP_FOURCC,
                             cv2.VideoWriter_fourcc(*"MJPG"))
            self.capture.set(cv2.CAP_PROP_FRAME_WIDTH, 1280)
            self.capture.set(cv2.CAP_PROP_FRAME_HEIGHT, 720)
            self.capture.set(cv2.CAP_PROP_FPS, 30)
            self.capture.set(cv2.CAP_PROP_BUFFERSIZE, 1)
        self.pause = 0 if live else 1 / (self.capture.get(5) or 30)
        self.stop = stop
        self.frame, self.number, self.failed = None, 0, False
        self.ready = threading.Condition()
        self.thread = threading.Thread(target=self._read, daemon=True)

    def _read(self):
        while not self.stop.is_set():
            ok, frame = self.capture.read()
            frame = square(cv2.flip(frame, 1)) if ok else None
            with self.ready:
                self.frame, self.failed = frame, not ok
                self.number += 1
                self.ready.notify_all()
            if not ok:
                return
            if self.pause:
                time.sleep(self.pause)

    def next(self, after):
        """(kare, numara); hata ya da çıkışta kare None."""
        with self.ready:
            while self.number <= after and not self.stop.is_set():
                self.ready.wait(0.2)
            return (None if self.stop.is_set() else self.frame), self.number


class Feed:
    """Kamera yerine stdin'den gelen JPEG kareler (telefon kamerası)."""

    def __init__(self, stop):
        self.stop = stop
        self.frame, self.number = None, 0
        self.ready = threading.Condition()

    def push(self, data, mirror):
        frame = cv2.imdecode(np.frombuffer(data, np.uint8), cv2.IMREAD_COLOR)
        if frame is None:
            return
        frame = square(cv2.flip(frame, 1) if mirror else frame)
        with self.ready:
            self.frame = frame
            self.number += 1
            self.ready.notify_all()

    next = Camera.next


class Tracking(threading.Thread):
    """Takip görüntüyü bekletmesin diye kendi iş parçacığında çalışır."""

    def __init__(self, tracker, camera, boxes):
        super().__init__(daemon=True)
        self.tracker, self.camera, self.boxes = tracker, camera, boxes
        self.result = ([], [])

    def run(self):
        seen = 0
        while True:
            frame, seen = self.camera.next(seen)
            if frame is None:
                return
            self.result = self.tracker(frame, faces=self.boxes.mode == "xray")


class Smoother:
    """Takip seyrek geldiğinde noktalar sıçramadan kayarak ilerler."""

    def __init__(self):
        self.shown = []

    def __call__(self, found):
        out, old = [], list(self.shown)
        for points in found:
            near = min(range(len(old)), default=None,
                       key=lambda i: np.linalg.norm(old[i][0] - points[0]))
            if near is not None and \
                    np.linalg.norm(old[near][0] - points[0]) < 120:
                before = old.pop(near)
                points = before + (points - before) * 0.6
            out.append(points)
        self.shown = out
        return out


def main():
    # Türkçe dil ayarında "I" harfi "i" olmaz; mediapipe kendi iç adlarını
    # küçültürken bozulup çöker. Bu süreç dilden bağımsız çalışmalı.
    os.environ["LC_ALL"] = "C.UTF-8"
    locale.setlocale(locale.LC_ALL, "C")
    parser = argparse.ArgumentParser()
    parser.add_argument("--device", default="/dev/video0")
    parser.add_argument("--selftest", action="store_true",
                        help="kamerasız: modelleri yükle ve bir kare işle")
    parser.add_argument("--stdin", action="store_true",
                        help="kareleri stdin'den al: 'frame N' satırı + N bayt")
    args = parser.parse_args()

    # Kütüphaneler stdout'a yazarsa görüntü akışı bozulmasın.
    out = os.fdopen(os.dup(1), "wb")
    os.dup2(2, 1)

    if args.selftest:
        frame = np.full((SIZE, SIZE, 3), 90, np.uint8)
        faces, hands = Tracker(still=True)(frame)
        image = render(frame, faces, hands, [Box()])
        image, _ = Effects().apply(image, hands, 0.0)
        image, _ = BookControls().apply(image, hands, 0.0)
        ok, jpg = cv2.imencode(".jpg", image)
        out.write(jpg.tobytes())
        out.flush()
        return 0 if ok else 1

    boxes = Boxes()
    stop = threading.Event()

    camera = Feed(stop) if args.stdin else Camera(args.device, stop)
    if not args.stdin and not camera.capture.isOpened():
        print("kamera açılamadı", file=sys.stderr)
        return 2

    def commands():
        stream = sys.stdin.buffer
        for line in iter(stream.readline, b""):
            if line.startswith(b"frame "):
                size = int(line[6:])
                data = stream.read(size)
                if len(data) == size:
                    camera.push(data, boxes.mirror)
            else:
                boxes.command(line.decode("utf-8", "replace"))
        stop.set()

    threading.Thread(target=commands, daemon=True).start()
    tracking = Tracking(Tracker(), camera, boxes)
    if not args.stdin:
        camera.thread.start()
    tracking.start()
    effects, books, mode = Effects(), BookControls(), None
    sounds, mouse = Sounds(), None
    faces_at, hands_at = Smoother(), Smoother()
    seen, status = 0, 0
    try:
        while not stop.is_set():
            frame, seen = camera.next(seen)
            if frame is None:
                status = 0 if stop.is_set() else 2
                break
            if mode != boxes.mode:
                mode = boxes.mode
                effects, books = Effects(), BookControls()
                effects.sounds = sounds
                if mouse is not None:
                    mouse.release()
                    mouse.mouse.close()
                    mouse = None
                if mode == "mouse":
                    try:
                        mouse = MouseControl(VirtualMouse())
                    except OSError:
                        os.write(2, b"\n@nouinput\n")
            faces, hands = tracking.result
            faces, hands = faces_at(faces), hands_at(hands)
            events = []
            if mode == "effect":
                effects.show_skeleton = boxes.skeleton
                effects.enabled = boxes.effects
                image, events = effects.apply(frame, hands, time.monotonic())
            elif mode == "book":
                image, events = books.apply(frame, hands, time.monotonic())
            elif mode == "mouse":
                image, events = frame, []
                if mouse is not None:
                    while boxes.mouse_commands:
                        mouse.command(boxes.mouse_commands.pop(0))
                    image, events = mouse.apply(frame, hands, time.monotonic())
            else:
                boxes.gesture(hands)
                with boxes.lock:
                    image = render(frame, faces, hands, boxes.items)
            if events:
                os.write(2, "".join(f"\n@{e}\n" for e in events).encode())
            ok, jpg = cv2.imencode(".jpg", image, [cv2.IMWRITE_JPEG_QUALITY, 84])
            if ok:
                out.write(jpg.tobytes())
                out.flush()
    except (BrokenPipeError, KeyboardInterrupt):
        pass
    finally:
        stop.set()
        if mouse is not None:
            mouse.release()
        # Yerel kitaplıklar hâlâ çalışırken kapanırsa çökebiliyor.
        tracking.join(timeout=2)
        if not args.stdin:
            camera.thread.join(timeout=2)
            camera.capture.release()
    return status


if __name__ == "__main__":
    sys.exit(main())

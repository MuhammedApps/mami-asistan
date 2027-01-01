"""El ile fare: hareketleri sanal fareye (/dev/uinput) çevirir.

Göreli hareket kullanılır; X11 ve Wayland'de aynı çalışır."""

import fcntl
import os
import struct

import cv2
import numpy as np

from effects import CYAN, _up, _xy, classify

EV_SYN, EV_KEY, EV_REL = 0, 1, 2
REL_X, REL_Y, REL_WHEEL = 0, 1, 8
LEFT, RIGHT = 0x110, 0x111


class VirtualMouse:
    def __init__(self, path="/dev/uinput"):
        self.fd = os.open(path, os.O_WRONLY | os.O_NONBLOCK)
        for request, codes in ((0x40045564, (EV_KEY, EV_REL)),
                               (0x40045565, (LEFT, RIGHT)),
                               (0x40045566, (REL_X, REL_Y, REL_WHEEL))):
            for code in codes:
                fcntl.ioctl(self.fd, request, code)
        os.write(self.fd, struct.pack("80sHHHHI256i", b"MAMI el faresi",
                                      3, 1, 1, 1, 0, *([0] * 256)))
        fcntl.ioctl(self.fd, 0x5501)

    def _send(self, kind, code, value):
        os.write(self.fd, struct.pack("llHHi", 0, 0, kind, code, value))

    def _sync(self):
        self._send(EV_SYN, 0, 0)

    def move(self, dx, dy):
        self._send(EV_REL, REL_X, dx)
        self._send(EV_REL, REL_Y, dy)
        self._sync()

    def button(self, code, down):
        self._send(EV_KEY, code, int(down))
        self._sync()

    def click(self, code=LEFT):
        self.button(code, True)
        self.button(code, False)

    def scroll(self, steps):
        self._send(EV_REL, REL_WHEEL, steps)
        self._sync()

    def close(self):
        fcntl.ioctl(self.fd, 0x5502)
        os.close(self.fd)


class MouseControl:
    """İşaret parmağı: imleç. Baş+işaret: sol tuş (basılı tutunca sürükler).
    Baş+orta: sağ tık. İki parmak: kaydırma. Yumruk (1 sn): kipten çık."""

    def __init__(self, mouse, gain=4.0):
        self.mouse, self.gain = mouse, gain
        self.last = None
        self.down = False
        self.right = False
        self.fist_since = None
        self.scroll_rest = 0.0
        self.done = False

    def release(self):
        if self.down:
            self.mouse.button(LEFT, False)
            self.down = False
        self.last = None

    def command(self, what):
        if what == "click":
            self.mouse.click()
        elif what == "right":
            self.mouse.click(RIGHT)
        elif what == "double":
            self.mouse.click()
            self.mouse.click()
        elif what in ("up", "down"):
            self.mouse.scroll(5 if what == "up" else -5)

    def apply(self, frame, hands, now):
        out = frame.copy()
        events = []
        if not hands:
            self.release()
            self.fist_since = None
            return out, events
        p = hands[0]
        gesture = classify(p)
        palm = float(np.linalg.norm(p[9] - p[0])) or 1.0
        pinch = np.linalg.norm(p[4] - p[8]) < palm * (0.34 if self.down else 0.25)
        middle = not pinch and np.linalg.norm(p[4] - p[12]) < palm * 0.25
        two = _up(p) == [True, True, False, False] and not pinch

        if gesture == "fist":
            self.release()
            if self.fist_since is None:
                self.fist_since = now
            elif now - self.fist_since > 1.0 and not self.done:
                self.done = True
                events.append("mouseoff")
            return out, events
        self.fist_since = None

        # İmleç eklem noktasından izlenir: parmak kapatırken sıçramaz.
        point = p[5].astype(float)
        delta = np.zeros(2) if self.last is None else point - self.last
        self.last = point
        if np.linalg.norm(delta) > 120:  # takip başka yere atladı
            delta = np.zeros(2)

        if two:
            self.scroll_rest += -delta[1] / 14
            steps = int(self.scroll_rest)
            if steps:
                self.mouse.scroll(steps)
                self.scroll_rest -= steps
        else:
            speed = float(np.linalg.norm(delta))
            if speed > 1.2:  # el titremesi imleci oynatmasın
                k = self.gain * min(1.6, 0.4 + speed / 18)
                self.mouse.move(int(round(delta[0] * k)),
                                int(round(delta[1] * k)))

        if pinch != self.down:
            self.down = pinch
            self.mouse.button(LEFT, pinch)
        if middle and not self.right:
            self.mouse.click(RIGHT)
        self.right = middle
        cv2.circle(out, _xy(p[5]), 14 if self.down else 9, CYAN, 2, cv2.LINE_AA)
        return out, events

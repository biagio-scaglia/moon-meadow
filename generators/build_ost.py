"""Colonna sonora originale di Vespera, sintetizzata da zero (serve solo numpy).

    python generators/build_ost.py

Ogni brano è un loop perfetto: note e riverbero che sforano la fine rientrano dall'inizio.
"""
from __future__ import annotations

import wave
from pathlib import Path

import numpy as np

SR = 22050  # come la SPU di una console a 32 bit: un po' ovattato, apposta
OUT = Path(__file__).resolve().parent.parent / "vespera_meadow_godot" / "assets" / "music"

NAMES = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5, "F#": 6, "G": 7, "G#": 8, "Ab": 8, "A": 9, "Bb": 10, "B": 11}


def hz(note: str) -> float:
    name, octave = note[:-1], int(note[-1])
    midi = 12 * (octave + 1) + NAMES[name]
    return 440.0 * 2.0 ** ((midi - 69) / 12.0)


# ---------------------------------------------------------------- strumenti
def _t(dur: float) -> np.ndarray:
    return np.arange(int(dur * SR)) / SR


def _env(t: np.ndarray, attack: float, release: float) -> np.ndarray:
    total = t[-1]
    return np.clip(t / attack, 0, 1) * np.clip((total - t) / release, 0, 1)


def _partials(f: float, t: np.ndarray, table, phase=0.0) -> np.ndarray:
    """table = [(rapporto, ampiezza, decadimento al secondo)]; scarta ciò che supera Nyquist."""
    out = np.zeros_like(t)
    for ratio, amp, decay in table:
        if f * ratio < SR * 0.45:
            out += amp * np.exp(-decay * t) * np.sin(2 * np.pi * f * ratio * t + phase * ratio)
    return out


def harpsichord(f: float, dur: float) -> np.ndarray:
    t = _t(dur + 0.5)
    table = [(n, 1.0 / n ** 0.75, 2.2 + 0.55 * n) for n in range(1, 16)]
    pluck = _partials(f, t, table) + 0.35 * _partials(f * 2.003, t, table)
    return pluck * _env(t, 0.002, 0.12) * 0.42


def strings(f: float, dur: float) -> np.ndarray:
    t = _t(dur + 0.25)
    vib = 1.0 + 0.006 * np.sin(2 * np.pi * 5.4 * t) * np.clip((t - 0.18) * 3.0, 0, 1)
    ph = 2 * np.pi * np.cumsum(f * vib) / SR
    out = sum(np.sin(n * ph) / n ** 1.25 for n in range(1, 11) if f * n < SR * 0.45)
    return out * _env(t, 0.09, 0.22) * 0.5


def organ(f: float, dur: float) -> np.ndarray:
    t = _t(dur + 0.2)
    table = [(1, 1.0, 0), (2, 0.55, 0), (3, 0.28, 0), (4, 0.2, 0), (6, 0.08, 0)]
    return (_partials(f, t, table) + _partials(f * 1.004, t, table)) * _env(t, 0.06, 0.2) * 0.28


def choir(f: float, dur: float) -> np.ndarray:
    t = _t(dur + 0.6)
    out = np.zeros_like(t)
    for detune, rate in ((0.995, 4.6), (1.0, 5.1), (1.006, 4.2)):
        ph = 2 * np.pi * np.cumsum(f * detune * (1 + 0.005 * np.sin(2 * np.pi * rate * t))) / SR
        for n in range(1, 9):
            fn = f * n
            # due formanti di una "a" cantata
            gain = np.exp(-((fn - 750) / 260) ** 2) + 0.6 * np.exp(-((fn - 1150) / 300) ** 2) + 0.25 / n
            out += gain * np.sin(n * ph)
    return out * _env(t, 0.5, 0.6) * 0.14


def musicbox(f: float, dur: float) -> np.ndarray:
    t = _t(dur + 1.4)
    return _partials(f, t, [(1, 1.0, 2.4), (2.0, 0.18, 4.0), (3.01, 0.22, 6.0), (6.2, 0.07, 11.0)]) * _env(t, 0.002, 0.3) * 0.55


def bell(f: float, dur: float) -> np.ndarray:
    t = _t(dur + 3.0)
    return _partials(f, t, [(1, 1.0, 0.9), (2.76, 0.42, 1.7), (5.4, 0.18, 3.0), (8.9, 0.07, 5.0)]) * _env(t, 0.004, 0.8) * 0.3


def pad(f: float, dur: float) -> np.ndarray:
    t = _t(dur + 2.0)
    out = np.zeros_like(t)
    for detune, ph in ((0.992, 0.0), (1.0, 1.7), (1.009, 3.9)):
        wob = f * detune * (1 + 0.004 * np.sin(2 * np.pi * 0.23 * t + ph))  # nastro che ondeggia
        p = 2 * np.pi * np.cumsum(wob) / SR
        out += np.sin(p) + 0.22 * np.sin(2 * p) + 0.11 * np.sin(3 * p)
    return out * _env(t, 1.6, 2.0) * 0.14


def timpani(f: float, dur: float) -> np.ndarray:
    t = _t(0.9)
    ph = 2 * np.pi * np.cumsum(f * (1 + 0.5 * np.exp(-30 * t))) / SR
    return np.sin(ph) * np.exp(-6 * t) * _env(t, 0.003, 0.1) * 0.8


# ---------------------------------------------------------------- mixer
class Track:
    def __init__(self, bpm: float, beats: int) -> None:
        self.beat = 60.0 / bpm
        self.n = int(round(beats * self.beat * SR))
        self.dry = np.zeros((self.n, 2))
        self.send = np.zeros((self.n, 2))

    def add(self, signal: np.ndarray, at_beat: float, vol: float, pan: float = 0.0, verb: float = 0.25) -> None:
        start = int(round(at_beat * self.beat * SR))
        idx = (start + np.arange(len(signal))) % self.n  # ciò che sfora rientra: loop senza stacco
        stereo = np.outer(signal * vol, [np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)])
        np.add.at(self.dry, idx, stereo)
        np.add.at(self.send, idx, stereo * verb)

    def play(self, inst, note: str, at: float, length: float, vol: float, pan: float = 0.0, verb: float = 0.25) -> None:
        self.add(inst(hz(note), length * self.beat), at, vol, pan, verb)

    def save(self, name: str, decay: float, level: float = 0.89) -> None:
        rng = np.random.default_rng(7)
        t = _t(min(decay * 2.2, self.n / SR))
        mix = self.dry.copy()
        for ch in range(2):
            ir = rng.standard_normal(len(t)) * np.exp(-6.9 * t / decay)
            ir = np.convolve(ir, np.ones(5) / 5, mode="same")  # coda più scura
            ir /= np.sqrt(np.sum(ir ** 2))
            pre = np.zeros(self.n)
            offset = int(0.025 * SR)
            pre[offset:offset + len(ir)] = ir[: self.n - offset]
            mix[:, ch] += 0.8 * np.fft.irfft(np.fft.rfft(self.send[:, ch]) * np.fft.rfft(pre), self.n)
        mix = np.tanh(mix / np.abs(mix).max() * 1.4)  # saturazione morbida
        mix *= level / np.abs(mix).max()
        OUT.mkdir(parents=True, exist_ok=True)
        with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
            w.setnchannels(2)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes((mix * 32767).astype("<i2").tobytes())
        rms = 20 * np.log10(np.sqrt(np.mean(mix ** 2)))
        print(f"{name}.wav  {self.n / SR:5.1f}s  rms {rms:.1f} dB")


def line(track: Track, inst, text: str, at: float, vol: float, pan: float = 0.0, verb: float = 0.3, legato: float = 0.95) -> None:
    """Melodia scritta come "nota:battiti", con "-" per le pause."""
    for token in text.split():
        note, length = token.split(":")
        if note != "-":
            track.play(inst, note, at, float(length) * legato, vol, pan, verb)
        at += float(length)


# ---------------------------------------------------------------- 1. Valzer della luna nera
def waltz() -> None:
    chords = {  # basso, tre voci
        "Dm": ("D2", "F3 A3 D4"), "Gm": ("G2", "G3 Bb3 D4"), "A7": ("A2", "G3 C#4 E4"), "Bb": ("Bb1", "F3 Bb3 D4"),
        "Em7b5": ("E2", "G3 Bb3 D4"), "F": ("F2", "F3 A3 C4"), "C": ("C2", "E3 G3 C4"), "A": ("A1", "E3 A3 C#4"),
        "Edim": ("E2", "G3 Bb3 E4"),
    }
    part_a = "Dm Dm Gm A7 Dm Bb Em7b5 A7".split()
    part_b = "F C Dm A Bb Gm Edim A7".split()
    interlude = "Dm Gm C F Bb Em7b5 A7 A7".split()
    bars = part_a + part_b + part_a + interlude
    tr = Track(bpm=152, beats=len(bars) * 3)

    for i, name in enumerate(bars):
        at = i * 3
        bass, voices = chords[name]
        notes = voices.split()
        tr.play(harpsichord, bass, at, 1.0, 0.75, -0.15, 0.2)
        for beat in (1, 2):
            for j, n in enumerate(notes):
                tr.play(harpsichord, n, at + beat + j * 0.03, 0.6, 0.27, -0.35, 0.2)
        high = [n[:-1] + str(int(n[-1]) + 1) for n in notes]
        if i < 24:
            for n in notes:
                tr.play(organ, n, at, 3.0, 0.16, 0.1, 0.4)
        else:  # interludio: il clavicembalo resta solo, in semicrome spezzate
            for k, n in enumerate([high[0], high[2], high[1], high[2], high[0], high[2]]):
                tr.play(harpsichord, n, at + k * 0.5, 0.45, 0.34, 0.3, 0.45)
        if 8 <= i < 16:  # parte B: arpeggio barocco in crome
            for k, n in enumerate([high[0], high[1], high[2], high[1], high[2], high[1]]):
                tr.play(harpsichord, n, at + k * 0.5, 0.45, 0.24, 0.45, 0.3)
        if 16 <= i < 24:  # ripresa: coro e timpani
            for n in notes[1:]:
                tr.play(choir, n, at, 3.0, 0.34, 0.0, 0.7)
            tr.play(timpani, bass[:-1] + "2", at, 1.0, 0.5 if i % 2 == 0 else 0.28, 0.0, 0.3)

    theme = (
        "A4:2 D5:1  F5:1.5 E5:0.5 D5:1  D5:1 Bb4:1 G4:1  A4:2 C#5:1 "
        "D5:1 E5:1 F5:1  Bb5:2 A5:1  G5:1 F5:1 D5:1  E5:2 A4:1 "
    )
    answer = (
        "C5:1 F5:1 A5:1  G5:2 E5:1  F5:1 E5:0.5 D5:0.5 A4:1  C#5:3 "
        "D5:1 F5:1 Bb5:1  A5:1.5 G5:0.5 D5:1  E5:1 G5:1 Bb5:1  A5:2 C#5:1 "
    )
    reprise = (
        "A5:2 D6:1  F6:1.5 E6:0.5 D6:1  D6:1 Bb5:1 G5:1  A5:2 C#6:1 "
        "D6:1 C#6:0.5 D6:0.5 F6:1  Bb5:2 A5:1  G5:0.5 A5:0.5 Bb5:1 G5:1  A5:2 C#5:1 "
    )
    line(tr, strings, theme, 0, 0.55, 0.25, 0.45)
    line(tr, harpsichord, answer, 24, 0.5, 0.1, 0.35)
    line(tr, strings, answer, 24, 0.3, -0.2, 0.5)
    line(tr, strings, reprise, 48, 0.4, 0.3, 0.55)
    line(tr, strings, theme, 48, 0.45, -0.25, 0.5)
    line(tr, musicbox, "D6:3 Bb5:3 G5:3 A5:3 D6:3 Bb5:3 C#6:3 E6:3", 72, 0.28, -0.45, 0.6)
    tr.save("valzer_luna_nera", decay=1.9)


# ---------------------------------------------------------------- 2. Betulla (lago e rovine)
def birch() -> None:
    tr = Track(bpm=60, beats=64)
    progression = [
        ("C2", "E3 B3 F#4"), ("B1", "D3 A3 E4"), ("C2", "G3 B3 E4"), ("A1", "E3 G#3 D#4"),
        ("F1", "A3 E4 B4"), ("E2", "G3 D4 F#4"), ("C2", "E3 B3 F#4"), ("B1", "F#3 A3 C#4"),
    ]
    for i, (bass, voices) in enumerate(progression):
        at = i * 8
        tr.play(pad, bass, at, 8, 0.75, 0.0, 0.4)
        for j, n in enumerate(voices.split()):
            tr.play(pad, n, at, 8, 0.55, (j - 1) * 0.6, 0.6)
    # motivo di campane che si ripete ma non torna mai uguale
    line(tr, bell, "B5:1.5 F#5:2.5 -:1 E5:3  -:2 D5:1 E5:1 A5:4", 2, 0.45, -0.4, 0.8)
    line(tr, bell, "G#5:1.5 D#5:2.5 -:1 E5:3  -:2 B4:1 F#5:1 E5:4", 18, 0.45, 0.4, 0.8)
    line(tr, bell, "B5:1.5 F#5:2.5 -:1 C6:3  -:2 D6:1 A5:1 F#5:4", 34, 0.4, -0.2, 0.9)
    line(tr, musicbox, "E5:0.5 F#5:0.5 B5:3 -:4 D5:0.5 E5:0.5 A5:3 -:4 E5:0.5 F#5:0.5 C#6:3", 48, 0.3, 0.55, 0.9)
    # vento sull'acqua: rumore filtrato che respira (periodico sulla durata del loop)
    rng = np.random.default_rng(11)
    spec = np.fft.rfft(rng.standard_normal(tr.n))
    freqs = np.fft.rfftfreq(tr.n, 1 / SR)
    spec *= np.exp(-((freqs - 620) / 330) ** 2)
    wind = np.fft.irfft(spec, tr.n)
    wind *= (0.55 + 0.45 * np.sin(2 * np.pi * 3 * np.arange(tr.n) / tr.n)) / np.abs(wind).max()
    tr.add(wind, 0, 0.16, -0.3, 0.3)
    tr.add(np.roll(wind, tr.n // 3), 0, 0.16, 0.3, 0.3)
    tr.save("betulla", decay=4.5, level=0.8)


# ---------------------------------------------------------------- 3. Carillon (intro)
def music_box() -> None:
    bars = "Am Am F E Am Dm E E".split() * 2
    arps = {"Am": "A3 E4 C5 E4", "F": "F3 C4 A4 C4", "E": "E3 B3 G#4 B3", "Dm": "D3 A3 F4 A3"}
    tr = Track(bpm=88, beats=len(bars) * 3)
    for i, name in enumerate(bars):
        n = arps[name].split()
        for k, note in enumerate([n[0], n[1], n[2], n[3], n[2], n[1]]):
            tr.play(musicbox, note, i * 3 + k * 0.5, 0.5, 0.2, -0.3, 0.45)
        if i >= 8:
            tr.play(pad, n[0], i * 3, 3.0, 0.3, 0.0, 0.5)
    tune = (
        "E5:1 A5:1 B5:1  C6:2 B5:1  A5:1 F5:1 C5:1  E5:2 G#5:1 "
        "A5:1 B5:1 C6:1  D6:1.5 C6:0.5 A5:1  B5:1 G#5:1 E5:1  E5:3 "
    )
    line(tr, musicbox, tune, 0, 0.6, 0.15, 0.55)
    line(tr, musicbox, tune, 24, 0.55, 0.15, 0.6)
    line(tr, strings, "C5:3 E5:3 A4:3 B4:3 C5:3 F5:3 E5:3 G#4:3", 24, 0.17, 0.35, 0.7)
    tr.save("carillon", decay=2.6, level=0.8)


if __name__ == "__main__":
    waltz()
    birch()
    music_box()

#!/usr/bin/env python3
"""Makes App/LuaEditor/Instruments/Instruments.sf2, the instruments of the
'music' library, from the FluidR3 GM SoundFont by Frank Wen (MIT license):

    apt-get download fluid-soundfont-gm && dpkg-deb -x fluid-*.deb fluid
    Scripts/make-instruments.py fluid/usr/share/sounds/sf2/FluidR3_GM.sf2

It keeps one recording every few notes, tunes each to the note it is for, and
makes all instruments seem about equally loud. Needs numpy. The result is in
the repository, so nothing runs this while building.
"""

import math
import struct
import sys
from pathlib import Path

import numpy as np

FOLDER = Path(__file__).resolve().parent.parent / "App" / "LuaEditor" / "Instruments"

# Name, program (from 0), loudness in decibels, seconds to fall silent after
# a note, and the recordings to keep, by the note that they are of.
INSTRUMENTS = [
    ("Piano", 0, -15, 0.8, [26, 34, 42, 50, 58, 66, 74, 84, 94, 104]),
    ("Music box", 10, -17, 5, [44, 55, 64, 73, 79, 88]),
    ("Bells", 9, -18, 6, [79, 87, 91, 96, 103, 108]),
    ("Marimba", 12, -14, 3, [48, 60, 66, 72, 78, 84]),
    ("Organ", 19, -18, 0.6, [36, 42, 48, 54, 60, 66, 72, 78, 84, 90]),
    ("Guitar", 24, -15, 0.9, [40, 45, 50, 55, 59, 69, 76, 84]),
    ("Bass", 32, -13, 0.5, [28, 36, 41, 46, 54, 60, 72]),
    ("Strings", 48, -18, 0.9, [31, 37, 43, 49, 52, 58, 64, 70, 76, 83]),
    ("Brass", 61, -18, 0.5, [41, 48, 54, 60, 65, 72, 77, 84]),
    ("Flute", 73, -17, 0.4, [61, 64, 67, 71, 74, 78, 80, 84, 90]),
]
# Drums by their General MIDI key: the highest peak, and seconds to keep.
DRUMS = {36: (1, 1), 37: (0.6, 0.4), 38: (0.8, 1), 39: (0.7, 1), 42: (0.35, 0.5), 45: (0.9, 1.2), 46: (0.4, 1.2),
         47: (0.85, 1), 49: (0.5, 3), 50: (0.8, 1), 51: (0.4, 2), 56: (0.5, 1), 82: (0.35, 1)}
STEADY = {"Organ", "Strings", "Brass", "Flute"}


def signed(value):
    return value - 65536 if value > 32767 else value


class SoundFont:
    def __init__(self, path):
        self.data = Path(path).read_bytes()
        self.chunks = {}
        self.walk(0, len(self.data))

    def walk(self, at, end):
        while at + 8 <= end:
            name = self.data[at:at + 4]
            size = struct.unpack_from("<I", self.data, at + 4)[0]
            if name in (b"RIFF", b"LIST"):
                self.walk(at + 12, at + 8 + size)
            else:
                self.chunks[name] = (at + 8, size)
            at += 8 + size + size % 2

    def records(self, name, form):
        at, size = self.chunks[name]
        return list(struct.iter_unpack(form, self.data[at:at + size]))

    def zones(self, bag, gen, first, last, link):
        """The generators of each zone, with those for all zones."""
        bags, gens = self.records(bag, "<HH"), self.records(gen, "<HH")
        shared, zones = {}, []
        for i in range(first, last):
            zone = dict(gens[bags[i][0]:bags[i + 1][0]])
            if link in zone:
                zones.append({**shared, **zone})
            elif i == first:
                shared = zone
        return zones

    def recordings(self, bank, program):
        """The samples of a preset for notes of middling loudness, the left
        ones of stereo pairs."""
        presets, instruments = self.records(b"phdr", "<20sHHHIII"), self.records(b"inst", "<20sH")
        samples = self.records(b"shdr", "<20sIIIIIBbHH")
        index = next(i for i, p in enumerate(presets) if (p[2], p[1]) == (bank, program))
        for zone in self.zones(b"pbag", b"pgen", presets[index][3], presets[index + 1][3], 41):
            first, last = instruments[zone[41]][1], instruments[zone[41] + 1][1]
            for part in self.zones(b"ibag", b"igen", first, last, 53):
                low, high = 0, 127
                for one in (zone, part):
                    velocities = one.get(44, 0x7F00)
                    low, high = max(low, velocities & 255), min(high, velocities >> 8)
                if low <= 100 <= high and signed(part.get(17, 0)) <= 0:
                    name, start, end, loop, loop_end, rate, root, *_ = samples[part[53]]
                    keys = part.get(43, 0x7F00)
                    sound = np.frombuffer(self.data, "<i2", end - start, self.chunks[b"smpl"][0] + 2 * start) / 32768
                    yield {"root": part.get(58, root), "low": keys & 255, "high": keys >> 8, "sound": sound,
                           "rate": rate, "loop": (loop - start, loop_end - start) if part.get(54, 0) & 1 else None}


def loudness(sound, rate):
    """Of the loudest 0.3 seconds, in decibels."""
    window = min(len(sound), int(0.3 * rate))
    sums = np.concatenate([[0], np.cumsum(sound ** 2)])
    return 10 * math.log10((sums[window:] - sums[:-window]).max() / window)


def cents_off(sound, rate, frequency):
    """How much a recording is too high, by its two lowest partials."""
    start = int(0.1 * rate)
    part = sound[start:start + rate]
    size = 1 << 19
    strengths = np.abs(np.fft.rfft(part * np.hanning(len(part)), size))
    pitches = np.fft.rfftfreq(size, 1 / rate)
    total = weight = 0
    for partial in (1, 2):
        near = np.abs(np.log2(np.maximum(pitches, 1) / (frequency * partial))) < 50 / 1200
        if not near.any():
            continue
        best = np.argmax(strengths * near)
        if strengths[best] > strengths.max() / 20:
            total += strengths[best] * 1200 * math.log2(pitches[best] / (frequency * partial))
            weight += strengths[best]
    return total / weight if weight else 0


def timecents(seconds):
    return max(-12000, round(1200 * math.log2(seconds))) & 0xFFFF


class Writer:
    def __init__(self):
        self.samples, self.headers = [], []
        self.length = 0
        self.instruments = []

    def sample(self, name, sound, rate, root, loop):
        start = self.length
        data = np.round(np.clip(sound, -1, 1) * 32767).astype("<i2")
        self.samples.append(np.concatenate([data, np.zeros(46, "<i2")]).tobytes())
        self.length += len(data) + 46
        loop = loop or (0, 0)
        self.headers.append(struct.pack("<20sIIIIIBbHH", name.encode(), start, start + len(data), start + loop[0],
                                        start + loop[1], rate, root, 0, 0, 1))
        return len(self.headers) - 1

    def save(self, path, license):
        def chunk(name, body):
            return name + struct.pack("<I", len(body)) + body + b"\0" * (len(body) % 2)

        def text(name, value):
            value = value.encode("ascii") + b"\0"
            return chunk(name, value + b"\0" * (len(value) % 2))

        phdr = pbag = pgen = inst = ibag = igen = b""
        bags = gens = 0
        for i, (name, bank, program, zones) in enumerate(self.instruments):
            phdr += struct.pack("<20sHHHIII", name.encode(), program, bank, i, 0, 0, 0)
            pbag += struct.pack("<HH", i, 0)
            pgen += struct.pack("<HH", 41, i)
            inst += struct.pack("<20sH", name.encode(), bags)
            for zone in zones:
                ibag += struct.pack("<HH", gens, 0)
                bags += 1
                # In the order that the format asks for.
                for key in sorted(zone, key=lambda k: (k == 53, k != 43, k)):
                    igen += struct.pack("<HH", key, zone[key])
                    gens += 1
        count = len(self.instruments)
        phdr += struct.pack("<20sHHHIII", b"EOP", 0, 0, count, 0, 0, 0)
        pbag += struct.pack("<HH", count, 0)
        inst += struct.pack("<20sH", b"EOI", bags)
        ibag += struct.pack("<HH", gens, 0)
        end, no_mods = b"\0" * 4, b"\0" * 10
        info = (chunk(b"ifil", struct.pack("<HH", 2, 1)) + text(b"isng", "EMU8000") + text(b"INAM", "LuaEditor instruments")
                + text(b"ICOP", "Copyright (c) 2000-2002, 2008 Frank Wen") + text(b"ICMT", license))
        pdta = b"".join(chunk(name, body) for name, body in [
            (b"phdr", phdr), (b"pbag", pbag), (b"pmod", no_mods), (b"pgen", pgen + end), (b"inst", inst),
            (b"ibag", ibag), (b"imod", no_mods), (b"igen", igen + end),
            (b"shdr", b"".join(self.headers) + struct.pack("<20sIIIIIBbHH", b"EOS", *[0] * 9))])
        body = (b"sfbk" + chunk(b"LIST", b"INFO" + info)
                + chunk(b"LIST", b"sdta" + chunk(b"smpl", b"".join(self.samples)))
                + chunk(b"LIST", b"pdta" + pdta))
        path.write_bytes(chunk(b"RIFF", body))


def main():
    source, writer = SoundFont(sys.argv[1]), Writer()
    for name, program, level, release, roots in INSTRUMENTS:
        found = {}
        for recording in source.recordings(0, program):
            found.setdefault(recording["root"], recording)
        zones = []
        for i, root in enumerate(roots):
            one = found[root]
            sound, rate, loop = one["sound"], one["rate"], one["loop"]
            gain = 10 ** ((level - loudness(sound, rate)) / 20)
            gain = min(gain, 0.99 / np.abs(sound).max())
            off = round(cents_off(sound, rate, 440 * 2 ** ((root - 69) / 12)))
            low = 0 if i == 0 else (roots[i - 1] + root) // 2 + 1
            high = 127 if i == len(roots) - 1 else (root + roots[i + 1]) // 2
            zone = {43: low | high << 8, 53: writer.sample(f"{name} {root}", sound * gain, rate, root, loop),
                    52: -off & 0xFFFF, 38: timecents(release)}
            if name == "Flute":
                # Its loops are too short to have the player's vibrato: 7 cents,
                # after a third of a second, 5 times a second.
                zone[6], zone[23], zone[24] = 7, timecents(0.33), round(1200 * math.log2(5 / 8.176)) & 0xFFFF
            if loop:
                zone[54] = 1
                if name not in STEADY:
                    # What goes round goes on dying away as it did before.
                    size = loop[0] // 3
                    levels = [10 * math.log10(np.mean(sound[a:a + size] ** 2) + 1e-12)
                              for a in (loop[0] - 2 * size, loop[0] - size)]
                    speed = max(3, (levels[0] - levels[1]) / (size / rate))
                    zone[35], zone[36], zone[37] = timecents(loop[0] / rate), timecents(100 / speed), 1000
            zones.append(zone)
            print(f"{name} {root}: {len(sound) / rate:.1f} s, {off:+d} cents, {20 * math.log10(gain):+.1f} dB")
        writer.instruments.append((name, 0, program, zones))
    zones, drums = [], {r["low"]: r for r in source.recordings(128, 0) if r["low"] == r["high"] or r["high"] == 36}
    for recording in drums.values():
        key = recording["high"]
        if key not in DRUMS:
            continue
        peak, seconds = DRUMS[key]
        sound = recording["sound"][:int(seconds * recording["rate"])].copy()
        fade = len(sound) // 4
        sound[-fade:] *= np.linspace(1, 0, fade) ** 2
        sound *= peak * 0.99 / np.abs(sound).max()
        zones.append({43: key | key << 8, 53: writer.sample(f"Drum {key}", sound, recording["rate"], key, None),
                      38: timecents(20)})
    assert len(zones) == len(DRUMS), "a drum is missing"
    writer.instruments.append(("Drums", 128, 0, sorted(zones, key=lambda z: z[43])))
    FOLDER.mkdir(exist_ok=True)
    writer.save(FOLDER / "Instruments.sf2", (FOLDER / "Instruments-license.txt").read_text())


main()

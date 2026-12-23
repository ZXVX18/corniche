"""Turns the recordings in raw/sounds into the game's sounds (game/assets/sounds).
Run: /Applications/Blender.app/Contents/Resources/5.3/python/bin/python3.13 tools/sounds.py   (any Python with numpy, plus ffmpeg)

Engines: the recording is one idling car. Its single firing pulses are cut out and laid down again at other revs, so the engine gets
faster without sounding smaller, which is what happens when you only speed a recording up. Every layer holds the same pulses in the
same places and is stored as if it ran at BASE rpm, so the game can play all layers in step and fade between them."""
import pathlib, subprocess, wave
import numpy as np

SR, BASE = 44100, 3000
ROOT = pathlib.Path(__file__).resolve().parent.parent
RAW, OUT = ROOT / "raw/sounds", ROOT / "game/assets/sounds"
OUT.mkdir(exist_ok=True)
rng = np.random.default_rng(7)


def load(pattern, channels=1):
    f = sorted(RAW.rglob(pattern))[0]
    raw = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-i", f, "-ac", str(channels), "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, np.float32).astype(float)
    return x if channels == 1 else x.reshape(-1, channels)


def save(name, x, db=-1.0, rms=None):
    """db: peak level. rms: loudness instead, with peaks softly held below 0 dB."""
    x = x - x.mean(axis=0)
    x = x / np.abs(x).max() * 10 ** (db / 20) if rms is None else np.tanh(x / np.sqrt((x ** 2).mean()) * 10 ** (rms / 20))
    with wave.open(str(OUT / name), "wb") as w:  # Godot compresses these when it imports them
        w.setnchannels(1 if x.ndim == 1 else x.shape[1])
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    print(f"{name:18s} {len(x) / SR:5.2f} s  peak {20 * np.log10(np.abs(x).max()):5.1f} dB  loudness {10 * np.log10((x ** 2).mean()):5.1f} dB")


def band(x, lo, hi):
    """Smooth band pass. Works around the end, so loops stay loops."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    shape = 1 / np.sqrt(1 + (lo / np.maximum(f, 1e-3)) ** 6) / np.sqrt(1 + (f / hi) ** 6)
    return np.fft.irfft(np.fft.rfft(x, axis=0) * (shape if x.ndim == 1 else shape[:, None]), len(x), axis=0)


def seamless(x, fade):
    """Fades the end into the beginning so that it can repeat."""
    n = int(fade * SR)
    t = np.linspace(0, np.pi / 2, n)
    t = t if x.ndim == 1 else t[:, None]
    y = x[:-n].copy()
    y[:n] = y[:n] * np.sin(t) + x[-n:] * np.cos(t)
    return y


def speed(x, k):
    return np.interp(np.arange(0, len(x) - 1, k), np.arange(len(x)), x)


def mix(*parts):
    """(sound, delay in s, gain in dB) laid over each other."""
    y = np.zeros(max(len(x) + int(at * SR) for x, at, _ in parts))
    for x, at, db in parts:
        y[int(at * SR):int(at * SR) + len(x)] += x / np.abs(x).max() * 10 ** (db / 20)
    return y


def noise(seconds, lo, hi, tilt):
    n = int(seconds * SR)
    f = np.fft.rfftfreq(n, 1 / SR)
    S = np.exp(2j * np.pi * rng.random(len(f))) / np.maximum(f, lo) ** tilt * (f > lo * .5) / np.sqrt(1 + (f / hi) ** 6)
    x = np.fft.irfft(S, n)
    return x / np.sqrt((x ** 2).mean())


# ---------- engines
idle = band(load("engine-loop-1.wav"), 35, 9000)
env = np.convolve(np.abs(idle), np.hanning(441) / 220, "same")
ac = np.fft.irfft(np.abs(np.fft.rfft(env - env.mean(), 2 * len(env))) ** 2)
period = 1500 + int(np.argmax(ac[1500:2600]))  # samples between two firings, around 22 a second
pulses, c = [], period
while c < len(idle) - 2 * period:
    c += int(np.argmax(env[c - period // 4:c + period // 4])) - period // 4
    pulses.append(idle[c - period // 2:c + period] * np.interp(np.arange(period // 2 + period), [0, period // 2 - 200, period * 1.0, period * 1.5], [0, 1, .8, 0]))
    c += period
print(f"idle: {len(pulses)} pulses, one every {period / SR * 1000:.1f} ms")


def engine(name, layers, per_turn, tune, rasp, order):
    """per_turn: firings per turn of the crank. tune: size of the exhaust, above 1 is smaller and sharper. order: how evenly the cylinders fire."""
    count = 192 * per_turn  # nearly 4 s at BASE, so you do not hear it repeat
    length = int(count / per_turn * 60 / BASE * SR)
    picks = [4 * rng.integers(len(pulses) // 4) + i % 4 for i in range(count)]
    gains = [order[i % len(order)] * rng.uniform(.93, 1.07) for i in range(count)]
    for rpm in layers:
        k = rpm / BASE
        y = np.zeros(length)
        for i in range(count):
            p = speed(pulses[picks[i]], tune / k)
            at = (int(i * length / count) + np.arange(len(p))) % length
            np.add.at(y, at, p * gains[i])
        y /= np.sqrt((y ** 2).mean())
        hiss = noise(length / SR, 900 / k, 5000 / k, .5) * (.25 + np.convolve(np.r_[np.abs(y), np.abs(y)], np.ones(200) / 200, "same")[:length])
        y = np.tanh((y + hiss * .05 * rpm / layers[-1]) * rasp * (.6 + .4 * rpm / layers[-1]))
        save(f"{name}_{rpm}.wav", band(y, 30 / k, 20000), rms=-15)


engine("engine_old", [800, 1800, 3300, 5200], 2, 1.0, .55, [1, .93, .97, .9])
engine("engine_hero", [900, 2300, 4300, 7200], 4, 1.45, .95, [1, .72, .95, .8, .98, .7, .9, .82])
start = load("generic_car_startengine.wav")
save("engine_start.wav", start, -3)

# ---------- cars
save("tyres.wav", seamless(band(load("tires_squal_loop.wav"), 250, 7000), .3), rms=-14)
save("road.wav", noise(4, 70, 900, .9), rms=-16)
save("door_open.wav", load("door_opening.wav"), -3)
save("door_close.wav", load("door_closing.wav"), -2)
crash, slam = load("qubodup-crash.ogg"), load("metal_slam_01*")
save("crash_1.wav", mix((crash, 0, 0), (slam, 0, -2), (load("metal_sheet_06*"), .03, -9)))
save("crash_2.wav", mix((speed(crash, .86), 0, 0), (load("metal_sheet_03*"), .02, -8), (speed(slam, 1.1), .01, -3)))
save("crash_3.wav", mix((speed(slam, .8), 0, 0), (speed(crash, 1.12), .01, -4), (load("metal_falling_01*"), .12, -18)))
for i, f in enumerate(["wood_falling_05*", "wood_hit_03*", "wood_falling_02*", "metal_sheet_02*"], 1):
    save(f"clatter_{i}.wav", load(f), -2)

# ---------- feet
for i, f in enumerate(["StoneL1", "StoneR1", "StoneL2", "StoneR2", "StoneL3", "StoneR3"], 1):
    save(f"step_{i}.wav", load(f"flac/Fantozzi-{f}.flac"), -2)

# ---------- street: 28 s of surf from four short takes over a bed of noise with the same colour
waves = [load(f"wave_0{i}_*", 2) for i in (1, 2, 3, 4)]
n = 28 * SR
sea = np.zeros((n, 2))
at = 0.0
while at < 27.0:
    w = waves[rng.integers(4)] * rng.uniform(.6, 1.0)
    w = w * np.interp(np.arange(len(w)), [0, .5 * SR, len(w) - .9 * SR, len(w)], [0, 1, 1, 0])[:, None]
    np.add.at(sea, (int(at * SR) + np.arange(len(w))) % n, w)
    at += rng.uniform(1.6, 2.6)
swell = 1 + .35 * np.sin(np.arange(n) / n * 2 * np.pi * 4)
sea += np.stack([noise(28, 90, 2600, .75), noise(28, 90, 2600, .75)], 1) * np.sqrt((sea ** 2).mean()) * .55 * swell[:, None]
save("sea.wav", sea, rms=-20)
save("traffic.wav", band(seamless(load("gatve*"), 3), 45, 800), rms=-20)
save("crickets.wav", seamless(band(load("crickets.mp3"), 1500, 12000), 1.0), rms=-22)
for i in range(1, 8):
    save(f"gull_{i}.wav", band(load(f"Seagull_Ambient_{i}.wav"), 350, 12000), -3)

# The tower clock. A cast bell is a handful of uneven partials, each a slightly mistuned pair that beats, and the high ones fade first.
t = np.arange(9 * SR) / SR
bell = noise(9, 900, 6000, 0) * np.exp(-t / .012) * 2.5
for ratio, loud, fade in ((.5, .55, 6.5), (1, .8, 4.2), (1.19, .7, 3.4), (1.5, .28, 2.6), (2, 1, 2.4), (2.51, .35, 1.5), (2.66, .3, 1.3), (3.01, .42, 1.1),
                          (4.07, .3, .75), (5.2, .2, .5), (6.4, .14, .35), (8.1, .1, .22)):
    for detune in (1, 1.0017):
        bell += loud * np.sin(2 * np.pi * 185 * ratio * detune * t) * np.exp(-t / fade)
save("bell.wav", bell * np.minimum(t / .002, 1) * np.minimum((9 - t) / .5, 1), -2)

# Car horns: two buzzing membranes a third apart, each a stack of overtones, and a short echo from the houses.
t = np.arange(int(.62 * SR)) / SR
for name, low, high, much in (("sedan", 415, 523, 1.0), ("wagon", 349, 440, .8), ("van", 294, 370, 1.2)):
    horn = np.zeros(len(t))
    for f in (low, high):
        wobble = f * (1 - .05 * np.exp(-t / .025))  # the pitch settles as the membrane starts to swing
        phase = 2 * np.pi * np.cumsum(wobble) / SR
        horn += sum(np.sin(phase * k + k) / k ** .75 * np.exp(-((k * f - 1900) / 2300) ** 2 * much) for k in range(1, 15))
    horn *= np.interp(t, [0, .012, .40, .46], [0, 1, .94, 0])
    save(f"horn_{name}.wav", mix((horn, 0, 0), (band(horn, 300, 1800), .055, -16), (band(horn, 300, 1300), .13, -21)), -3)

# ---------- guns, hits and fire. Each shot is a pressure wave, a burst of hot gas, a thump you feel, and then the street answering.
rng = np.random.default_rng(11)


def hiss(seconds, lo, hi, *decays):
    """Noise in a band that dies away; decays: (how loud, seconds to fall to a third)."""
    n = int(seconds * SR)
    t = np.arange(n) / SR
    x = band(rng.standard_normal(n), lo, hi)
    return x / np.sqrt((x ** 2).mean()) * sum(g * np.exp(-t / d) for g, d in decays)


def drop(seconds, high, low, slide, decay):
    """A thump: a tone that falls from high to low."""
    t = np.arange(int(seconds * SR)) / SR
    return np.sin(2 * np.pi * np.cumsum(low + (high - low) * np.exp(-t / slide)) / SR) * np.exp(-t / decay)


def lay(seconds, *parts):
    """Like mix(), but keeps the levels: (sound, delay in s, gain)."""
    y = np.zeros(int(seconds * SR))
    for x, at, gain in parts:
        i = int(at * SR)
        x = x[:max(len(y) - i, 0)]
        y[i:i + len(x)] += x * gain
    return y


def out(x, fade=.05):
    n = int(fade * SR)
    x[-n:] *= np.linspace(1, 0, n)
    return x


def street(dry, seconds, near, wet):
    """What the houses throw back: a few clear echoes, each duller than the last, over a tail whose high tones die first."""
    y = lay(seconds, (dry, 0, 1))
    for at in np.sort(rng.uniform(*near, 9)):
        y += lay(seconds, (band(dry, 90, 5200 * np.exp(-at * 11) + 700), at, .20 * wet * np.exp(-at * 9) * rng.choice([-1, 1])))
    level = np.abs(dry).max()
    for lo, hi, fade, gain in ((60, 240, .40, .036), (240, 800, .32, .030), (800, 2400, .2, .020), (2400, 7000, .09, .014)):
        swell = 1 - np.exp(-np.arange(int(seconds * SR)) / SR / .018)
        y += hiss(seconds, lo, hi, (1, fade)) * swell * gain * wet * level
    return y


def shot(seconds, wave, gas, thump, drive, wet=1.0):
    """wave: length of the pressure wave in ms. gas: (loudness, seconds). thump: (loudness, Hz, seconds)."""
    t = np.arange(int(seconds * SR)) / SR
    w = wave / 1000
    dry = (1 - t / w) * np.exp(-t / w) * 6 + hiss(seconds, 260, 15000, gas, (gas[0] * .16, gas[1] * 4)) + drop(seconds, thump[1] * 3, thump[1], .012, thump[2]) * thump[0]
    y = street(dry, seconds, (.011, .15), wet)
    return out(np.tanh(y / np.abs(y).max() * drive), .2)


for i in (1, 2, 3):
    save(f"shot_pistol_{i}.wav", shot(1.5, .42, (2.4, .0085), (2.6, 92 + 4 * i, .032), 3.4), -1)
    save(f"shot_smg_{i}.wav", shot(1.1, .36, (2.0, .007), (2.2, 104 + 5 * i, .026), 3.0, .75), -1)
for i in (1, 2):
    save(f"shot_shotgun_{i}.wav", shot(2.2, 1.0, (2.6, .021), (4.2, 56 + 4 * i, .055), 4.6, 1.25), -1)

lock, hammer = load("lock_open_01*"), [load(f"hammer_0{i}*") for i in (1, 2, 3, 4)]
save("click.wav", speed(load("metal_hit_01*"), 1.5), -6)
save("draw.wav", mix((speed(load("tools_08*"), .9), 0, 0), (hiss(.3, 700, 5000, (1, .07)), 0, -10)), -6)
save("pump.wav", speed(lock, 1.25), -3)
save("reload_pistol.wav", mix((load("tools_11*"), .10, -4), (speed(hammer[3], 1.15), .72, 0), (speed(lock, 1.6), 1.0, -2)), -3)
save("reload_smg.wav", mix((load("metal_close_01*"), .12, -4), (hammer[1], 1.05, 0), (speed(lock, 1.35), 1.5, -2)), -3)
save("reload_shotgun.wav", mix(*[(speed(load("tools_12*"), rng.uniform(.94, 1.06)), .15 + i * .34, -3) for i in range(6)], (speed(lock, 1.25), 2.2, 0)), -3)

t = np.arange(int(.7 * SR)) / SR
for i in (1, 2, 3, 4):  # stone: a crack, then crumbs
    crumbs = [(hiss(.03, 1800, 9000, (1, rng.uniform(.002, .006))), rng.uniform(.03, .32), rng.uniform(.04, .16)) for _ in range(12)]
    save(f"hit_stone_{i}.wav", lay(.5, (hiss(.2, 500, 9000, (1.6, .006), (.4, .03)), 0, 1), (speed(hammer[i - 1], .62), .001, 1.6), (drop(.2, 420, 150, .01, .02), 0, 1.5), *crumbs), -3)
for i, f in enumerate(["metal_hit_04*", "metal_sheet_05*", "metal_hit_02*", "metal_sheet_01*"], 1):
    save(f"hit_metal_{i}.wav", mix((load(f), 0, 0), (hiss(.1, 900, 9000, (1, .004)), 0, -5)), -3)
for i, (high, low) in enumerate(((4100, 1500), (3000, 950), (2500, 3300)), 1):  # a bullet that glances off
    f = low + (high - low) * np.exp(-t / .16) + 90 * np.sin(2 * np.pi * rng.uniform(24, 38) * t)
    whine = np.sin(2 * np.pi * np.cumsum(f) / SR) + .4 * np.sin(4 * np.pi * np.cumsum(f) / SR)
    save(f"ricochet_{i}.wav", out(whine * np.minimum(t / .006, 1) * np.exp(-t / .17) + hiss(.7, 1500, 9000, (.5, .012))), -5)
for i in (1, 2, 3):
    save(f"hit_body_{i}.wav", lay(.3, (drop(.3, 190 + 20 * i, 62, .012, .035), 0, 2.2), (hiss(.3, 140, 1100, (1.5, .016)), 0, 1), (hiss(.1, 1600, 5200, (.5, .006)), .004, 1)), -3)
    thuds = [(lay(.35, (drop(.35, 130, 48, .02, .05), 0, 2), (hiss(.35, 60, 420, (1.2, .035)), 0, 1)), at, g) for at, g in ((0, 1), (.09 + .03 * i, .7), (.24 + .02 * i, .35))]
    save(f"body_fall_{i}.wav", lay(.8, *thuds, (hiss(.6, 900, 4200, (.22, .12)), .02, 1)), -3)
    rings = [4300 * r * (1 + .05 * i) for r in (1, 1.47, 1.93, 2.51)]
    tink = sum(np.sin(2 * np.pi * f * t[:int(.25 * SR)]) * np.exp(-t[:int(.25 * SR)] / d) for f, d in zip(rings, (.05, .035, .025, .015)))
    save(f"shell_{i}.wav", out(lay(.5, (tink, 0, 1), (speed(tink, 1.04), .09 + .02 * i, .5), (speed(tink, .97), .15 + .025 * i, .28))), -6)

# An explosion: the same idea, much bigger, then things raining down.
boom = shot(4.2, 5.0, (3.0, .10), (6.0, 34, .42), 7.0, 3.2)
for _ in range(26):
    bit = load(rng.choice(["metal_sheet_02*", "metal_hit_03*", "metal_falling_02*", "metal_sheet_06*", "hammer_03*"]))
    boom += lay(4.2, (speed(bit, rng.uniform(.7, 1.3)), rng.uniform(.35, 2.6), rng.uniform(.01, .07)))
save("explosion.wav", out(boom, 1.0), -.5)
n = 5 * SR
flicker = np.interp(np.arange(n), np.linspace(0, n, 60), np.r_[rng.uniform(.5, 1.3, 59), 1])
fire = noise(5, 70, 420, 1.0) * flicker + noise(5, 900, 5000, .4) * .16 * flicker
for _ in range(110):
    fire += lay(5, (hiss(.03, 1200, 9000, (1, rng.uniform(.0015, .006))), rng.uniform(0, 4.95), rng.uniform(.5, 2.4)))
save("fire.wav", seamless(fire, .5), rms=-19)

save("cash.wav", mix((load("keys_05*"), 0, 0), (load("keys_06*"), .10, -3), (hiss(.4, 1800, 8000, (1, .06), (.3, .15)), .03, -9)), -5)
beat = lay(.96, (drop(.3, 90, 52, .02, .06), 0, 1), (drop(.3, 80, 44, .02, .05), .27, .7))
save("heart.wav", beat, -3)
t = np.arange(6 * SR) / SR  # the last thing you hear
end = sum(g * np.sin(2 * np.pi * 55 * r * d * t) * np.exp(-t / f) for r, g, f in ((1, 1, 3.2), (1.5, .5, 2.6), (2.02, .5, 2.0), (2.38, .35, 1.6), (4.1, .16, .8)) for d in (1, 1.004))
save("death.wav", out(end * np.minimum(t / .004, 1) + band(rng.standard_normal(len(t)), 40, 300) * np.exp(-t / .5) * 1.2, 1.5), -2)

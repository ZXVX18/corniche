"""Makes the trailer: films the scenes of film.gd one after another, writes the music, and cuts it all on the beat.
Run: /Applications/Blender.app/Contents/Resources/5.3/python/bin/python3.13 tools/trailer/trailer.py [film [scene ...]] [music] [cut]
Everything lands in shots/trailer, the finished film is shots/trailer.mp4. Needs ffmpeg."""
import pathlib, re, subprocess, sys, wave
from concurrent.futures import ThreadPoolExecutor
import numpy as np

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "shots/trailer"
OUT.mkdir(parents=True, exist_ok=True)
FPS, BEAT, SR = 30, 16, 48000  # frames per beat: 112.5 beats a minute
# scene, beats, cards: [picture, from beat, to beat]
CUT = [("town", 10, [("1a", 2, 9), ("1b", 4, 9)]), ("crossing", 4, []), ("stroll", 5, []), ("market", 5, []), ("theft", 8, [("2a", .5, 5), ("2b", 2, 5)]),
       ("fast", 8, []), ("stall", 4, []), ("pistol", 4, [("3a", 0, 3.5), ("3b", 1, 3.5)]), ("trouble", 5, []), ("shotgun", 4, []), ("walk_away", 7, []), ("chain", 5, []),
       ("night", 5, []), ("lights_out", 8, [("4a", 0, 2.2), ("4b", .7, 2.2)]), (None, 7, [("ta", .5, 7), ("tb", 2, 7), ("tc", 2, 7)])]
DROP = 32  # the beat where the music starts to run
HIT = sum(b for n, b, _ in CUT[:-2]) + 2  # and where it stops


def film(scenes):
    size = ROOT / "game/override.cfg"  # Godot records in the size the project names, whatever the window has
    size.write_text("[display]\nwindow/size/viewport_width=1920\nwindow/size/viewport_height=1080\n")

    def one(s):
        log = OUT / f"{s}.log"
        movie = [] if s == "cards" else ["--write-movie", str(OUT / f"{s}.avi"), "--fixed-fps", str(FPS), "--disable-vsync"]
        subprocess.run([str(ROOT / "tools/window.sh"), "150", str(log), "--resolution", "1920x1080", "--script", str(ROOT / "tools/trailer/film.gd"), *movie, "--", s, str(OUT)], stderr=subprocess.DEVNULL)
        text = log.read_text()
        print(s, *re.findall(r"CUT .*|SCRIPT ERROR.*", text) or ["no result"], flush=True)

    try:
        with ThreadPoolExecutor(2) as two:
            list(two.map(one, scenes or [n for n, _, _ in CUT if n] + ["cards"]))
    finally:
        size.unlink()


# ---------- music ----------
def note(name):
    step = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}[name[0]] + (1 if "#" in name else -1 if "b" in name else 0)
    return 440 * 2 ** ((step + 12 * int(name[-1]) - 57) / 12)


def pluck(f, seconds, bright=.5):
    """A plucked string: a burst of noise that runs round a loop and gets duller each time."""
    n, p = int(seconds * SR), int(SR / f)
    rng = np.random.default_rng(int(f))
    line = np.convolve(rng.uniform(-1, 1, p), [1 - bright, bright], "same")
    out = np.empty((n // p + 1) * p)
    for i in range(0, len(out), p):
        out[i:i + p] = line
        line = .4985 * (line + np.roll(line, 1))
    return out[:n] * np.minimum(np.arange(n)[::-1] / 2000, 1)


def low(x, hz):
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(np.fft.rfft(x) / (1 + (f / hz) ** 4) ** .5, len(x))


def saw(f, n):
    t = np.arange(n) / SR
    return sum(2 * ((t * f * d + k / 3) % 1) - 1 for k, d in enumerate((.996, 1.0, 1.005))) / 3


def music():
    beat = BEAT / FPS
    beats = sum(b for _, b, _ in CUT)
    song = np.zeros((2, int((beats * beat + 3) * SR)))
    rng = np.random.default_rng(3)

    def put(x, at, gain, pan=0.0):
        i = int(at * beat * SR)
        x = x[:song.shape[1] - i]
        song[0, i:i + len(x)] += x * gain * min(1 - pan, 1)
        song[1, i:i + len(x)] += x * gain * min(1 + pan, 1)

    t = np.arange(int(.5 * SR)) / SR
    kick = np.sin(2 * np.pi * np.cumsum(46 + 130 * np.exp(-t / .022)) / SR) * np.exp(-t / .13)
    doum = np.sin(2 * np.pi * np.cumsum(88 + 60 * np.exp(-t / .015)) / SR) * np.exp(-t / .16) + .1 * rng.standard_normal(len(t)) * np.exp(-t / .004)
    tek = (np.sin(2 * np.pi * 520 * t) * .4 + low(rng.standard_normal(len(t)), 7000)) * np.exp(-t / .022)
    clap = sum(np.roll(low(rng.standard_normal(len(t)), 5000) * np.exp(-t / .05), int(d * SR)) for d in (0, .011, .022)) * .5
    hat = np.diff(rng.standard_normal(len(t)), prepend=0) * np.exp(-t / .018)
    chords = [["D3", "F#3", "A3", "D4"], ["Eb3", "G3", "Bb3", "Eb4"], ["D3", "F#3", "A3", "D4"], ["C3", "Eb3", "G3", "C4"]]
    tune = [[("D4", 0), ("Eb4", 1.5), ("F#4", 2)], [("G4", 0), ("F#4", 1), ("Eb4", 1.5), ("D4", 2)], [("A4", 0), ("G4", 1.5), ("F#4", 2), ("G4", 3)], [("Eb4", 0), ("D4", 1), ("C4", 2), ("D4", 3)],
            [("D5", 0), ("C5", 1), ("Bb4", 1.5), ("A4", 2)], [("Bb4", 0), ("A4", 1), ("G4", 2)], [("A4", 0), ("G4", .5), ("F#4", 1), ("G4", 1.5), ("A4", 2)], [("Eb4", 0), ("F#4", 1), ("D4", 2)]]
    for bar in range(0, beats // 4 + 1):
        at = bar * 4
        if at >= HIT:
            break
        full = at >= DROP
        n = int(4 * beat * SR * 1.1)
        pad = low(sum(saw(note(c), n) for c in chords[bar % 4]), 900 if full else 380 + 24 * at) * np.minimum(np.arange(n) / (.25 * SR), 1) * np.minimum(np.arange(n)[::-1] / (.1 * 4 * beat * SR), 1)
        put(pad, at, .035 if full else .055)
        for name, when in tune[bar % 8]:
            put(pluck(note(name), 1.9), at + when, .34, -.15)
            put(pluck(note(name), 1.4), at + when + .75, .10, .5)  # an echo
            if full:
                n = int(.42 * SR)
                put(low(saw(note(name) * 2, n), 2600) * np.exp(-np.arange(n) / SR / .2), at + when, .075, .2)
        root = note(chords[bar % 4][0]) / 2
        if at >= DROP - 8:  # something is coming
            for q in range(4):
                put(kick, at + q, .75 if full else .35)
        if full:
            for e in range(8):
                n = int(.24 * SR)
                put(low(saw(root, n), 420) * np.exp(-np.arange(n) / SR / .16), at + e * .5, .42 if e % 2 else .26)
                put(hat, at + e * .5 + .25, .035, .3)
            for q in (1, 3):
                put(clap, at + q, .30)
            for q, hitting in ((0, doum), (.5, tek), (1.5, tek), (2, doum), (3, tek), (3.5, tek)):
                put(hitting, at + q, .42 if hitting is doum else .20, -.3)
    n = int(8 * beat * SR)  # a rush up to the drop
    rise = np.diff(rng.standard_normal(n), prepend=0) * (np.arange(n) / n) ** 2.5
    put(rise, DROP - 8, .16)
    stop = int(HIT * beat * SR)
    song[:, stop:] = 0
    song[:, stop - 400:stop] *= np.linspace(1, 0, 400)
    end = beats - 7 + .5  # the last chord, over the title
    for i, c in enumerate(["D2", "A2", "D3", "F#3", "A3", "D4"]):
        put(pluck(note(c), 4.2, .4), end + i * .06, .34, (i - 2.5) * .15)
    put(kick, end, .9)
    n = int(6 * beat * SR)
    put(low(sum(saw(note(c), n) for c in ("D2", "A2", "D3", "F#3")), 700) * np.exp(-np.arange(n) / SR / 1.6), end, .07)
    wet = np.zeros_like(song)  # a little room
    for d, g in ((.031, .30), (.047, .25), (.071, .2), (.097, .16), (.139, .12), (.191, .08)):
        i = int(d * SR)
        wet[:, i:] += song[::-1, :-i] * g
    song = np.tanh((song + .35 * wet) * 1.1)
    with wave.open(str(OUT / "music.wav"), "wb") as w:
        w.setnchannels(2), w.setsampwidth(2), w.setframerate(SR)
        w.writeframes((song.T / np.abs(song).max() * .89 * 32767).astype("<i2").tobytes())
    print("music", round(song.shape[1] / SR, 1), "s")


def cut():
    inputs, chain, at = [], [], 0
    for i, (name, beats, _) in enumerate(CUT):
        n = beats * BEAT
        if name:
            a, b = map(float, re.search(r"CUT (\S+) (\S+)", (OUT / f"{name}.log").read_text()).groups())
            assert (b - a) * FPS >= n - 1, f"{name}: {(b - a) * FPS:.0f} frames, needs {n}"
            inputs += ["-ss", f"{a:.4f}", "-t", f"{n / FPS:.4f}", "-i", str(OUT / f"{name}.avi")]
            chain.append(f"[{i}:v]fps={FPS},trim=end_frame={n},setpts=PTS-STARTPTS,format=yuv420p[v{i}];[{i}:a]aresample={SR},apad,atrim=0:{n / FPS:.4f},asetpts=PTS-STARTPTS,afade=t=in:d=0.02,afade=t=out:st={n / FPS - .04:.4f}:d=0.04[a{i}]")
        else:
            inputs += ["-f", "lavfi", "-t", f"{n / FPS:.4f}", "-i", f"color=black:s=1920x1080:r={FPS}"]
            chain.append(f"[{i}:v]format=yuv420p[v{i}];anullsrc=r={SR}:cl=stereo,atrim=0:{n / FPS:.4f}[a{i}]")
    k = len(CUT)
    chain.append("".join(f"[v{i}][a{i}]" for i in range(k)) + f"concat=n={k}:v=1:a=1[film][game]")
    last, at = "film", 0
    for name, beats, cards in CUT:
        for pic, a, b in cards:
            s, e = (at + a) * BEAT / FPS, (at + b) * BEAT / FPS
            inputs += ["-loop", "1", "-t", f"{e - s:.4f}", "-r", str(FPS), "-i", str(OUT / f"card_{pic}.png")]
            out = "" if name else f",fade=t=out:st={e - s - .5:.3f}:d=0.5:alpha=1"
            chain.append(f"[{k}:v]format=rgba,fade=t=in:d=0.12:alpha=1{out or f',fade=t=out:st={e - s - .15:.3f}:d=0.15:alpha=1'},setpts=PTS+{s:.4f}/TB[c{k}];[{last}][c{k}]overlay=enable='between(t,{s:.4f},{e:.4f})':eof_action=pass[f{k}]")
            last = f"f{k}"
            k += 1
        at += beats
    inputs += ["-i", str(OUT / "music.wav")]
    total = at * BEAT / FPS
    chain.append(f"[game]volume=1.1,asplit[g1][g2];[{k}:a]atrim=0:{total:.3f},volume=0.85[m];[m][g2]sidechaincompress=threshold=0.12:ratio=3:attack=5:release=260[mm];[g1][mm]amix=inputs=2:normalize=0,loudnorm=I=-14:TP=-2:LRA=11,aresample={SR},alimiter=limit=0.8:level=false[sound]")
    if subprocess.run(["ffmpeg", "-nostdin", "-y", "-v", "error", *inputs, "-filter_complex", ";".join(chain), "-map", f"[{last}]", "-map", "[sound]", "-t", f"{total:.3f}", "-r", str(FPS),
                    "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-maxrate", "20M", "-bufsize", "30M", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "256k", "-map_metadata", "-1", "-movflags", "+faststart", str(ROOT / "shots/trailer.mp4")]).returncode:
        sys.exit("ffmpeg could not cut the trailer")
    print("trailer", round(total, 1), "s")


todo = sys.argv[1:] or ["film", "music", "cut"]
if todo[0] == "film":
    film([a for a in todo[1:] if a not in ("music", "cut")])
if "music" in todo:
    music()
if "cut" in todo:
    cut()

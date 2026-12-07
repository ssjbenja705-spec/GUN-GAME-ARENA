# build_audio.py — biblioteca de sonido 100 % original de GUN GAME, sintetizada con numpy.
# Ejecutar con el Python de Blender (incluye numpy y audaspace para exportar OGG):
#   blender -b --factory-startup --python assets/audio/build_audio.py -- <voice_raw_dir> <out_dir>
# Genera: disparos únicos por equipamiento, interfaz, cuenta regresiva, progresión, impactos,
# eliminaciones, victoria/derrota, música de menú/espera/resultados, ambientes de mapa y la voz del
# presentador (procesada: tono más grave, ecualización, compresión y reverberación).
import sys, os, wave, math
import numpy as np

args = sys.argv[sys.argv.index("--") + 1:]
VOICE_IN, OUT = args[0], args[1]
os.makedirs(OUT, exist_ok=True)
SR = 44100
rng = np.random.default_rng(59)

try:
    import aud
except Exception:
    aud = None

def save(name, x, sr=SR):
    x = np.asarray(x, dtype=np.float32)
    peak = np.max(np.abs(x)) or 1.0
    x = (x / peak * 0.89).astype(np.float32)
    path = os.path.join(OUT, name)
    if aud is not None:
        try:
            snd = aud.Sound.buffer(x.reshape(-1, 1), sr)
            snd.write(path + ".ogg", sr, aud.CHANNELS_MONO, aud.FORMAT_S16, aud.CONTAINER_OGG, aud.CODEC_VORBIS, 128000)
            return
        except Exception as e:
            print("[audio] OGG no disponible, uso WAV:", e)
    with wave.open(path + ".wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr)
        w.writeframes((x * 32767).astype(np.int16).tobytes())

def t(d):
    return np.arange(int(d * SR)) / SR

def env(d, a=0.002, decay=6.0):
    tt = t(d)
    e = np.exp(-tt * decay)
    na = max(1, int(a * SR))
    e[:na] *= np.linspace(0, 1, na)
    return e

def noise(d):
    return rng.standard_normal(int(d * SR))

def lowpass(x, cutoff):
    a = math.exp(-2 * math.pi * cutoff / SR)
    y = np.empty_like(x); acc = 0.0
    for i in range(len(x)):
        acc = (1 - a) * x[i] + a * acc
        y[i] = acc
    return y

def lp_fast(x, cutoff):
    # filtro paso bajo rápido (convolución con ventana) para señales largas
    n = max(3, int(SR / cutoff))
    k = np.hanning(n); k /= k.sum()
    return np.convolve(x, k, mode="same")

def hp_fast(x, cutoff):
    return x - lp_fast(x, cutoff)

def sine(f, d, phase=0):
    return np.sin(2 * np.pi * np.cumsum(np.broadcast_to(f, t(d).shape)) / SR + phase)

def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[:len(p)] += p
    return out

def reverb(x, amount=0.25, length=0.8):
    ir = noise(length) * np.exp(-t(length) * 6)
    ir = lp_fast(ir, 5000)
    wet = np.convolve(x, ir)[:len(x) + int(length * SR)] * amount / (np.max(np.abs(ir)) * 8)
    return mix(x, wet)

def comp(x, drive=2.5):
    return np.tanh(x * drive) / np.tanh(drive)

# ------------------------------------------------------------------ disparos por equipamiento
def shot(body_f, noise_cut, decay, tone_mix, length, crack=0.6, sub=0.0, pitch_drop=0.5, extra=None):
    d = length
    n = lp_fast(noise(d), noise_cut) * env(d, 0.001, decay)
    f = body_f * (1 - pitch_drop * (1 - np.exp(-t(d) * 25)))
    tone = sine(f, d) * env(d, 0.001, decay * 1.4) * tone_mix
    ck = hp_fast(noise(d), 3000) * env(d, 0.0005, 60) * crack
    s = sine(55, d) * env(d, 0.002, decay * 0.8) * sub
    out = mix(n, tone, ck, s)
    if extra is not None:
        out = mix(out, extra)
    return reverb(comp(out, 2.2), 0.18, 0.5)

def energy(f0, f1, d, harm=3, decay=8):
    f = np.linspace(f0, f1, len(t(d)))
    x = sum(sine(f * (k + 1), d) / (k + 1) for k in range(harm))
    return reverb(x * env(d, 0.002, decay), 0.25, 0.6)

W = {
    "Chispa": shot(320, 4500, 22, 0.35, 0.35, 0.7),
    "Avispa": shot(420, 5200, 34, 0.25, 0.22, 0.5),
    "Rafaga": shot(260, 4000, 24, 0.3, 0.3, 0.6, 0.2),
    "Martillo": shot(110, 2200, 10, 0.4, 0.7, 0.9, 0.7),
    "Tornado": shot(210, 3800, 20, 0.3, 0.32, 0.6, 0.3),
    "Lince": shot(180, 3000, 12, 0.35, 0.6, 1.0, 0.4),
    "Colibri": shot(520, 6500, 40, 0.2, 0.18, 0.4),
    "Prisma": energy(1800, 300, 0.7, 4, 6),
    "Bisonte": shot(90, 1800, 8, 0.45, 0.8, 1.0, 0.9),
    "Trueno": shot(150, 3000, 22, 0.35, 0.3, 0.6, 0.5),
    "Halcon": shot(120, 2600, 7, 0.4, 0.9, 1.2, 0.6),
    "Pulsar": energy(900, 1100, 0.12, 3, 30),
    "Petardo": mix(shot(80, 900, 9, 0.6, 0.6, 0.2, 0.8, 0.8), energy(300, 900, 0.25, 2, 10) * 0.4),
    "Tridente": shot(240, 3600, 20, 0.3, 0.32, 0.7, 0.3),
    "Cobalto": shot(160, 3200, 14, 0.4, 0.5, 1.0, 0.5),
    "Nebula": energy(600, 1500, 0.3, 3, 12),
    "Zumbido": shot(470, 5600, 36, 0.25, 0.2, 0.45),
    "Arpon": mix(energy(2500, 200, 0.9, 5, 4), shot(100, 1500, 9, 0.2, 0.6, 1.0, 0.6) * 0.6),
    "Bengala": shot(280, 4200, 18, 0.35, 0.4, 0.8, 0.2),
    "PulsoFinal": mix(energy(120, 60, 0.6, 2, 5) * 1.2, hp_fast(noise(0.6), 800) * env(0.6, 0.002, 9) * 0.5),
    "Vibora": shot(300, 4800, 24, 0.3, 0.3, 0.75),
    "Mamba": shot(380, 5000, 32, 0.28, 0.24, 0.5, 0.1),
    "Centinela": shot(170, 3400, 16, 0.35, 0.45, 0.9, 0.45),
    "Rompeolas": shot(120, 2400, 11, 0.4, 0.6, 0.9, 0.7),
    "Cuchillos": mix(hp_fast(noise(0.25), 2500) * env(0.25, 0.03, 18) * 0.8, sine(2400, 0.12) * env(0.12, 0.001, 30) * 0.25),
}
for k, v in W.items():
    save("Fire_" + k, v)

# ------------------------------------------------------------------ interfaz y juego
def blip(f, d=0.08, decay=40, harm=2):
    return sum(sine(f * (h + 1), d) / (h + 1) for h in range(harm)) * env(d, 0.001, decay)

def arp(freqs, step=0.07, d=0.25, decay=10):
    out = np.zeros(int((step * len(freqs) + d) * SR))
    for i, f in enumerate(freqs):
        s = blip(f, d, decay, 3)
        o = int(i * step * SR)
        out[o:o + len(s)] += s
    return reverb(out, 0.2, 0.6)

save("UiHover", blip(1400, 0.04, 80))
save("UiClick", mix(blip(900, 0.07, 50), hp_fast(noise(0.03), 4000) * env(0.03, 0.0005, 120) * 0.3))
save("UiBack", blip(600, 0.08, 45))
save("UiError", mix(blip(220, 0.18, 14, 4), blip(207, 0.18, 14, 4)))
save("UiJoin", arp([660, 990], 0.06, 0.18, 18))
save("UiNotify", arp([880, 1320], 0.08, 0.22, 14))
save("Unlock", arp([523, 659, 784, 1047], 0.07, 0.4, 7))
save("CdTick", reverb(mix(sine(70, 0.45) * env(0.45, 0.002, 9), lp_fast(noise(0.45), 400) * env(0.45, 0.001, 20) * 0.6), 0.3, 0.9))
save("CdFinal", reverb(mix(sine(55, 1.6) * env(1.6, 0.002, 2.5), sine(110, 1.6) * env(1.6, 0.002, 3) * 0.5, sine(165, 1.6) * env(1.6, 0.002, 4) * 0.3), 0.35, 1.5))
riser = noise(1.2) * np.linspace(0, 1, len(t(1.2))) ** 2
save("MatchStart", reverb(mix(hp_fast(riser, 1500) * 0.5, np.concatenate([np.zeros(int(1.1 * SR)), sine(50, 1.2) * env(1.2, 0.002, 3)])), 0.3, 1.2))
save("Intro", reverb(mix(sine(40, 3) * env(3, 0.05, 1.2), lp_fast(noise(3), 300) * env(3, 0.4, 1.5) * 0.6, sine(80, 3) * env(3, 0.1, 1.8) * 0.4), 0.4, 2.0))
save("LevelUp", arp([392, 523, 659, 784], 0.06, 0.3, 9))
save("LevelDown", arp([523, 440, 349, 262], 0.08, 0.35, 8))
save("Kill", mix(blip(1568, 0.25, 12, 3), blip(2093, 0.25, 12, 2) * 0.6))
save("Hit", mix(blip(2400, 0.05, 90), hp_fast(noise(0.03), 5000) * env(0.03, 0.0005, 150) * 0.4))
save("HitHead", mix(blip(3200, 0.08, 60), blip(4000, 0.08, 60) * 0.5))
save("Reload", mix(hp_fast(noise(0.05), 2000) * env(0.05, 0.0005, 80), np.concatenate([np.zeros(int(0.35 * SR)), hp_fast(noise(0.07), 1500) * env(0.07, 0.0005, 60)])))
save("Equip", mix(hp_fast(noise(0.25), 1000) * env(0.25, 0.02, 14) * 0.6, blip(300, 0.15, 25, 3)))
save("Empty", hp_fast(noise(0.04), 2500) * env(0.04, 0.0005, 120))
save("Charge", energy(200, 1600, 0.6, 3, 1.5))
save("Melee", mix(hp_fast(noise(0.3), 600) * env(0.3, 0.06, 12) * 0.7, sine(90, 0.3) * env(0.3, 0.12, 14)))
save("Explosion", reverb(comp(mix(lp_fast(noise(1.4), 700) * env(1.4, 0.002, 3.5), sine(45, 1.4) * env(1.4, 0.002, 4) * 0.8), 3), 0.3, 1.2))
save("Impact", hp_fast(noise(0.08), 1800) * env(0.08, 0.0005, 50))
save("Spawn", arp([784, 1175, 1568], 0.05, 0.35, 8))
save("Death", mix(blip(330, 0.5, 6, 3), blip(247, 0.5, 6, 3) * 0.7))
def chord(fs, d, decay=1.2):
    return reverb(sum(sine(f, d) * env(d, 0.02, decay) / len(fs) for f in fs), 0.35, 1.5)
save("VictorySting", np.concatenate([arp([392, 523, 659], 0.12, 0.3, 6), chord([523, 659, 784, 1047], 2.5, 1.2)]))
save("DefeatSting", np.concatenate([arp([440, 392, 349], 0.16, 0.35, 5), chord([220, 262, 330], 2.2, 1.4)]))

# ------------------------------------------------------------------ música (bucles)
BPM = 96
def loop_music(chords, bars=8, bpm=BPM, pad=0.5, beat=0.6, bass=0.5, arpv=0.25):
    spb = 60 / bpm
    bar = spb * 4
    total = bar * bars
    out = np.zeros(int(total * SR))
    for b in range(bars):
        ch = chords[b % len(chords)]
        o = int(b * bar * SR)
        p = sum(sine(f, bar) for f in ch) / len(ch) * (0.6 + 0.4 * np.sin(np.pi * t(bar) / bar))
        out[o:o + len(p)] += lp_fast(p, 2500) * pad
        bs = sine(ch[0] / 2, bar) * 0.8
        out[o:o + len(bs)] += lp_fast(bs, 300) * bass
        for k in range(8):
            s = blip(ch[k % len(ch)] * 2, spb / 2, 12, 2) * arpv
            oo = o + int(k * spb / 2 * SR)
            out[oo:oo + len(s)] += s[: max(0, len(out) - oo)]
        for k in range(4):
            kick = sine(60 * np.exp(-t(0.25) * 18) + 45, 0.25) * env(0.25, 0.001, 14) * beat
            oo = o + int(k * spb * SR)
            out[oo:oo + len(kick)] += kick[: max(0, len(out) - oo)]
            if k % 2 == 1:
                sn = hp_fast(noise(0.15), 1500) * env(0.15, 0.001, 25) * beat * 0.4
                out[oo:oo + len(sn)] += sn[: max(0, len(out) - oo)]
    return reverb(out, 0.25, 1.2)[: len(out)]

Am, F, C, G, Dm, E = [220, 262, 330], [175, 220, 262], [262, 330, 392], [196, 247, 294], [147, 175, 220], [165, 208, 247]
save("MusMenu", loop_music([Am, F, C, E], 8, 84, 0.6, 0.35, 0.5, 0.18))
save("MusLobby", loop_music([Dm, Am, Dm, E], 8, 104, 0.45, 0.6, 0.6, 0.25))
save("MusResults", loop_music([C, G, Am, F], 8, 76, 0.7, 0.2, 0.4, 0.2))

# ------------------------------------------------------------------ ambientes (bucles de 20 s)
def amb_wind(d, cut, sway):
    n = lp_fast(noise(d), cut)
    m = 0.6 + 0.4 * np.sin(2 * np.pi * t(d) * sway) * np.sin(2 * np.pi * t(d) * sway * 0.37)
    x = n * m
    fade = int(SR * 1.0)
    x[:fade] *= np.linspace(0, 1, fade); x[-fade:] *= np.linspace(1, 0, fade)
    return x

ocean = mix(amb_wind(20, 500, 0.12), amb_wind(20, 1800, 0.07) * 0.3)
save("AmbOcean", ocean)
save("AmbDesert", mix(amb_wind(20, 900, 0.09), sine(48, 20) * 0.02))
save("AmbTown", mix(amb_wind(20, 700, 0.11) * 0.8, sine(60, 20) * 0.03, sine(120, 20) * 0.015))

# ------------------------------------------------------------------ presentador
for fn in sorted(os.listdir(VOICE_IN)):
    if not fn.endswith(".wav"):
        continue
    with wave.open(os.path.join(VOICE_IN, fn)) as w:
        sr = w.getframerate(); ch = w.getnchannels(); sw = w.getsampwidth()
        raw = w.readframes(w.getnframes())
    x = np.frombuffer(raw, dtype=np.int16 if sw == 2 else np.int8).astype(np.float64)
    if ch > 1:
        x = x.reshape(-1, ch).mean(axis=1)
    x /= 32768.0
    # tono más grave (remuestreo ×0.9 → voz más profunda y contundente)
    idx = np.arange(0, len(x) - 1, 0.9)
    x = np.interp(idx, np.arange(len(x)), x)
    if sr != SR:
        x = np.interp(np.arange(0, len(x), sr / SR), np.arange(len(x)), x)
    # ecualización: refuerzo de graves y presencia, compresión y una sala corta
    low = lp_fast(x, 250)
    pres = hp_fast(lp_fast(x, 4500), 1800)
    x = x + low * 0.6 + pres * 0.5
    x = comp(x * 1.5, 2.8)
    # procesamiento de radio de operador: banda 300–3400 Hz mezclada con la voz completa,
    # leve saturación, chasquidos de apertura/cierre del canal y una reverberación sutil
    radio = hp_fast(lp_fast(x, 3400), 300)
    radio = np.tanh(radio * 3.0) / np.tanh(3.0)
    x = x * 0.55 + radio * 0.75
    x = reverb(x, 0.16, 0.7)
    click = hp_fast(noise(0.06), 2500) * env(0.06, 0.0005, 60) * 0.35
    squelch = hp_fast(noise(0.12), 1800) * env(0.12, 0.001, 25) * 0.18
    lead = np.zeros(int(0.05 * SR))
    save(fn[:-4], np.concatenate([click, lead, x, squelch]))

print("[audio] listo:", len(os.listdir(OUT)), "archivos")

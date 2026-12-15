// Stage pulse: one small set of numbers that tells the visuals how the music
// moves right now. Every surface (web stage, overlay, Apple TV) draws from the
// same contract:
//
//   { energy, bass, mid, high, hit, source }   all levels 0..1
//
// Two ways to fill it:
//   - audioPulse: analyses real audio frames (bands + onset hits). Web/Electron,
//     where we can hear the song (audio file element or the align capture).
//   - lyricPulse: derived from the lyric timeline alone. Word starts are the
//     hits, word density is the energy, held notes are the sustain. No audio
//     needed, so it runs on Apple TV and anywhere capture is off. It follows
//     the performance we actually know and never drifts from the vocal.
//
// lyricPulse and smoothPulse are mirrored in Swift (Bar4BarCore/StagePulse.swift)
// and both are checked against test/pulse-vectors.json, so the two platforms
// cannot quietly disagree. This file is pure: no DOM, no Web Audio.

export const PULSE_KEYS = ['energy', 'bass', 'mid', 'high', 'hit'];

/** A silent pulse. */
export function zeroPulse(source = 'idle') {
  return { energy: 0, bass: 0, mid: 0, high: 0, hit: 0, source };
}

// ---------------------------------------------------------------------------
// Lyric pulse (mirrored in Swift: keep the constants and math identical)
// ---------------------------------------------------------------------------

/** Seconds a word-start kick lasts. Same as StageDirection.wordImpactWindow. */
export const HIT_WINDOW = 0.3;
/** Look-back window for word density. */
export const DENSITY_WINDOW = 2.0;
/** Word starts per second that count as full energy (a fast rap verse). */
export const DENSITY_FULL = 4.0;
/** A word at least this long is a held note. */
export const HOLD_MIN = 0.6;
/** Held-note length that reaches full sustain. */
export const HOLD_FULL = 1.5;

const clamp01 = (x) => (x <= 0 ? 0 : x >= 1 ? 1 : x);

/**
 * Pulse from lyric timing alone. Pure function of (lines, t): no state, so the
 * Swift port can match it exactly.
 * @param {Array<{start:number,end:number,words:Array<{start:number,end:number}>}>} lines
 * @param {number} t song time (s), already latency/lead compensated
 */
export function lyricPulse(lines, t) {
  if (!Array.isArray(lines) || !lines.length || !Number.isFinite(t)) return zeroPulse('lyrics');
  let hit = 0;
  let starts = 0;
  let hold = 0;
  const from = t - DENSITY_WINDOW;
  for (const line of lines) {
    if (line.start > t) break; // lines are time-ordered
    if (line.end < from && line.end < t - HIT_WINDOW) continue;
    for (const w of line.words || []) {
      if (!(w.start <= t)) continue;
      const age = t - w.start;
      if (age < HIT_WINDOW) {
        const u = 1 - age / HIT_WINDOW;
        hit = Math.max(hit, u * u); // fast attack, soft falloff
      }
      if (w.start > from) starts++;
      const dur = w.end - w.start;
      if (t <= w.end && dur >= HOLD_MIN) {
        hold = Math.max(hold, clamp01(dur / HOLD_FULL));
      }
    }
  }
  const density = clamp01(starts / DENSITY_WINDOW / DENSITY_FULL);
  return {
    energy: Math.max(density, 0.6 * hold),
    bass: hit,
    mid: Math.max(0.7 * density, 0.8 * hold),
    high: density * (1 - 0.5 * hold),
    hit,
    source: 'lyrics',
  };
}

// ---------------------------------------------------------------------------
// Smoothing (mirrored in Swift)
// ---------------------------------------------------------------------------

/** Rise fast so hits land on the beat; fall slowly so motion breathes. */
export const ATTACK_TAU = 0.035;
export const RELEASE_TAU = 0.22;
/** Hits fall faster than sustained levels, or every kick blurs into the next. */
export const HIT_RELEASE_TAU = 0.12;

/**
 * Move `prev` toward `target` over `dt` seconds with separate rise and fall
 * time constants. Frame-rate independent.
 */
export function smoothPulse(prev, target, dt) {
  const out = { source: target.source };
  const step = Math.min(Math.max(Number(dt) || 0, 0), 0.25);
  for (const k of PULSE_KEYS) {
    const a = prev[k] ?? 0;
    const b = target[k] ?? 0;
    const tau = b > a ? ATTACK_TAU : k === 'hit' ? HIT_RELEASE_TAU : RELEASE_TAU;
    out[k] = a + (b - a) * (1 - Math.exp(-step / tau));
  }
  return out;
}

// ---------------------------------------------------------------------------
// Audio pulse (web only)
// ---------------------------------------------------------------------------

export const AUDIO_FRAME = 2048;
/** Frame RMS below this is silence: the stage eases to rest instead of chasing noise. */
export const SILENCE_RMS = 0.004;
const BANDS = [
  ['bass', 30, 160],
  ['mid', 160, 2000],
  ['high', 2000, 9000],
];
/** Auto-gain ceiling half-life (s): loud and quiet masters both fill 0..1. */
const PEAK_HALF_LIFE = 8;
/** Floor for the auto-gain ceiling, so a near-silent passage is not blown up to full. */
const PEAK_FLOOR = 0.02;
/** Minimum spacing between detected hits (s). */
const HIT_REFRACTORY = 0.12;

function fftInPlace(re, im) {
  const n = re.length;
  for (let i = 1, j = 0; i < n; i++) {
    let bit = n >> 1;
    for (; j & bit; bit >>= 1) j ^= bit;
    j ^= bit;
    if (i < j) {
      [re[i], re[j]] = [re[j], re[i]];
      [im[i], im[j]] = [im[j], im[i]];
    }
  }
  for (let len = 2; len <= n; len <<= 1) {
    const ang = (-2 * Math.PI) / len;
    const wr = Math.cos(ang);
    const wi = Math.sin(ang);
    for (let i = 0; i < n; i += len) {
      let cr = 1;
      let ci = 0;
      for (let k = 0; k < len >> 1; k++) {
        const a = i + k;
        const b = a + (len >> 1);
        const tr = cr * re[b] - ci * im[b];
        const ti = cr * im[b] + ci * re[b];
        re[b] = re[a] - tr;
        im[b] = im[a] - ti;
        re[a] += tr;
        im[a] += ti;
        const nr = cr * wr - ci * wi;
        ci = cr * wi + ci * wr;
        cr = nr;
      }
    }
  }
}

/**
 * Stateful analyser: feed it the latest audio frame each animation frame.
 * Returns an unsmoothed target pulse (run it through smoothPulse to draw).
 */
export function createAudioPulse({ sampleRate = 44100, size = AUDIO_FRAME } = {}) {
  const n = size;
  const re = new Float64Array(n);
  const im = new Float64Array(n);
  const win = new Float64Array(n);
  for (let i = 0; i < n; i++) win[i] = 0.5 - 0.5 * Math.cos((2 * Math.PI * i) / n);
  const binHz = sampleRate / n;
  const ranges = BANDS.map(([name, lo, hi]) => [
    name,
    Math.max(1, Math.floor(lo / binHz)),
    Math.min(n / 2 - 1, Math.ceil(hi / binHz)),
  ]);
  const peak = { bass: PEAK_FLOOR, mid: PEAK_FLOOR, high: PEAK_FLOOR, all: PEAK_FLOOR };
  const prev = { bass: 0, all: 0 };
  let fluxMean = 0;
  let fluxDev = 0;
  let sinceHit = Infinity;
  let hitLevel = 0;

  return {
    /**
     * @param {Float32Array|number[]} frame mono samples, newest last
     * @param {number} dt seconds since the previous call
     */
    process(frame, dt) {
      const step = Math.min(Math.max(Number(dt) || 0, 0), 0.25);
      sinceHit += step;
      if (!frame || frame.length < n) return zeroPulse('audio');
      const off = frame.length - n;
      let sq = 0;
      for (let i = 0; i < n; i++) {
        const s = frame[off + i];
        sq += s * s;
        re[i] = s * win[i];
        im[i] = 0;
      }
      const rms = Math.sqrt(sq / n);
      if (rms < SILENCE_RMS) {
        prev.bass = 0;
        prev.all = 0;
        hitLevel = 0;
        return zeroPulse('audio');
      }
      fftInPlace(re, im);

      const raw = {};
      let total = 0;
      for (const [name, lo, hi] of ranges) {
        let e = 0;
        for (let k = lo; k <= hi; k++) e += re[k] * re[k] + im[k] * im[k];
        // Total band power as an amplitude: a sine of amplitude A reads about A
        // (Hann main lobe holds 1.5x the power of one bin of A*n/4).
        raw[name] = Math.sqrt(e / 1.5) / (n / 4);
        total += raw[name];
      }
      raw.all = total / ranges.length;

      // Auto-gain: each band against its own slowly-decaying ceiling.
      const decay = Math.pow(0.5, step / PEAK_HALF_LIFE);
      const norm = {};
      for (const k of ['bass', 'mid', 'high', 'all']) {
        peak[k] = Math.max(raw[k], peak[k] * decay, PEAK_FLOOR * 0.05);
        norm[k] = clamp01(raw[k] / Math.max(peak[k], PEAK_FLOOR * 0.05));
      }

      // Onsets: positive change in bass (kick) plus some of the overall level
      // (snare, strum), against an adaptive threshold that learns the song.
      const flux = Math.max(0, norm.bass - prev.bass) + 0.5 * Math.max(0, norm.all - prev.all);
      prev.bass = norm.bass;
      prev.all = norm.all;
      const thresh = fluxMean + 1.5 * fluxDev;
      if (flux > Math.max(0.08, thresh) && sinceHit >= HIT_REFRACTORY) {
        hitLevel = clamp01(flux / Math.max(0.12, fluxMean + 3 * fluxDev));
        sinceHit = 0;
      } else {
        hitLevel = 0;
      }
      const a = 1 - Math.exp(-step / 1.0); // ~1 s memory for the threshold
      fluxMean += (flux - fluxMean) * a;
      fluxDev += (Math.abs(flux - fluxMean) - fluxDev) * a;

      return {
        energy: norm.all,
        bass: norm.bass,
        mid: norm.mid,
        high: norm.high,
        hit: hitLevel,
        source: 'audio',
      };
    },
  };
}

// ---------------------------------------------------------------------------
// Look: how the web stage turns a pulse into light
// ---------------------------------------------------------------------------

/**
 * Visual parameters for the ambient background, from a smoothed pulse. Kept
 * calm on purpose: the lyrics are the subject, the light is the room.
 *   blobAlpha  center opacity of the album-color blobs (0.45 at rest)
 *   blobScale  radius multiplier (bass breathes the blobs)
 *   driftRate  multiplier on the slow drift (busier music moves a bit faster)
 *   edgeAlpha  opacity of the light around the screen edges (0 at rest)
 *   edgeWidth  depth of that edge light as a fraction of the short side
 */
export function pulseLook(p) {
  const energy = clamp01(p?.energy ?? 0);
  const bass = clamp01(p?.bass ?? 0);
  const mid = clamp01(p?.mid ?? 0);
  const hit = clamp01(p?.hit ?? 0);
  return {
    blobAlpha: 0.45 + 0.2 * energy,
    blobScale: 1 + 0.1 * bass,
    driftRate: 1 + 0.6 * mid,
    edgeAlpha: Math.min(0.8, 0.3 * energy + 0.5 * hit),
    edgeWidth: 0.025 + 0.04 * energy + 0.035 * hit,
  };
}

// ---------------------------------------------------------------------------
// Source choice
// ---------------------------------------------------------------------------

/**
 * Pick the pulse for this frame. Real audio wins when it carries signal; then
 * lyric timing while the song plays; otherwise rest.
 */
export function choosePulse({ audio, lyrics, playing }) {
  if (audio && audio.source === 'audio' && PULSE_KEYS.some((k) => audio[k] > 0)) return audio;
  if (playing && lyrics) return lyrics;
  return zeroPulse('idle');
}

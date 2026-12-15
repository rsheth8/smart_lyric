import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import {
  lyricPulse,
  smoothPulse,
  createAudioPulse,
  choosePulse,
  zeroPulse,
  AUDIO_FRAME,
} from '../app/pulse.js';
import { buildPulseVectors } from './pulse-vectors-build.mjs';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const SR = 44100;

// ---- parity vectors ---------------------------------------------------------

test('committed pulse vectors match the JS implementation', () => {
  const committed = JSON.parse(readFileSync(join(root, 'test/pulse-vectors.json'), 'utf8'));
  assert.deepEqual(committed, buildPulseVectors(), 'run: node scripts/gen-pulse-vectors.mjs');
});

test('Swift fixture is byte-identical to the JS vectors', () => {
  const js = readFileSync(join(root, 'test/pulse-vectors.json'), 'utf8');
  const swift = readFileSync(
    join(root, 'tvos/Bar4BarCore/Tests/Bar4BarCoreTests/Fixtures/pulse-vectors.json'),
    'utf8'
  );
  assert.equal(swift, js);
});

// ---- lyric pulse ------------------------------------------------------------

const word = (start, end) => ({ text: 'la', start, end });

test('lyricPulse kicks at each word start and falls off within the window', () => {
  const lines = [{ start: 1, end: 2, words: [word(1, 1.2), word(1.5, 1.7)] }];
  assert.equal(lyricPulse(lines, 1).hit, 1);
  assert.ok(lyricPulse(lines, 1.1).hit < 1 && lyricPulse(lines, 1.1).hit > 0.3);
  assert.equal(lyricPulse(lines, 1.35).hit, 0, 'quiet between words');
  assert.equal(lyricPulse(lines, 1.5).hit, 1, 'next word kicks again');
  assert.equal(lyricPulse(lines, 0.5).hit, 0, 'nothing before the song');
});

test('lyricPulse energy follows word density', () => {
  const fast = [{ start: 0, end: 2, words: Array.from({ length: 8 }, (_, i) => word(i * 0.25, i * 0.25 + 0.2)) }];
  const slow = [{ start: 0, end: 2, words: [word(0, 0.5), word(1, 1.5)] }];
  assert.equal(lyricPulse(fast, 1.9).energy, 1);
  assert.ok(lyricPulse(slow, 1.9).energy < 0.3);
  assert.equal(lyricPulse(fast, 10).energy, 0, 'energy leaves after the phrase');
});

test('lyricPulse holds sustain through a long note', () => {
  const lines = [{ start: 0, end: 2, words: [word(0, 2)] }];
  const p = lyricPulse(lines, 1.5);
  assert.equal(p.hit, 0);
  assert.ok(p.mid > 0.7 && p.energy > 0.5, JSON.stringify(p));
});

test('lyricPulse is safe on empty or bad input', () => {
  assert.deepEqual(lyricPulse([], 1), zeroPulse('lyrics'));
  assert.deepEqual(lyricPulse(null, 1), zeroPulse('lyrics'));
  assert.deepEqual(lyricPulse([{ start: 0, end: 1, words: [] }], NaN), zeroPulse('lyrics'));
});

// ---- smoothing --------------------------------------------------------------

test('smoothPulse rises faster than it falls, and is frame-rate independent', () => {
  const up = smoothPulse(zeroPulse(), { ...zeroPulse(), energy: 1 }, 0.05);
  const down = smoothPulse({ ...zeroPulse(), energy: 1 }, zeroPulse(), 0.05);
  assert.ok(up.energy > 1 - down.energy, 'attack beats release');

  let a = zeroPulse();
  for (let i = 0; i < 6; i++) a = smoothPulse(a, { ...zeroPulse(), mid: 1 }, 1 / 60);
  const b = smoothPulse(zeroPulse(), { ...zeroPulse(), mid: 1 }, 6 / 60);
  assert.ok(Math.abs(a.mid - b.mid) < 1e-9);
});

// ---- audio pulse ------------------------------------------------------------

function tone(hz, amp, n = AUDIO_FRAME, phase = 0) {
  const f = new Float32Array(n);
  for (let i = 0; i < n; i++) f[i] = amp * Math.sin(phase + (2 * Math.PI * hz * i) / SR);
  return f;
}

test('audioPulse puts a bass tone in bass and a treble tone in high', () => {
  const lowA = createAudioPulse({ sampleRate: SR });
  const low = lowA.process(tone(80, 0.5), 1 / 60);
  assert.ok(low.bass > 0.9 && low.high < 0.1, JSON.stringify(low));

  const highA = createAudioPulse({ sampleRate: SR });
  const high = highA.process(tone(4000, 0.5), 1 / 60);
  assert.ok(high.high > 0.9 && high.bass < 0.1, JSON.stringify(high));
});

test('audioPulse goes to rest on silence', () => {
  const a = createAudioPulse({ sampleRate: SR });
  a.process(tone(80, 0.5), 1 / 60);
  const quiet = a.process(new Float32Array(AUDIO_FRAME), 1 / 60);
  assert.deepEqual(quiet, zeroPulse('audio'));
});

test('audioPulse fires hits on kicks, not on a steady tone', () => {
  const a = createAudioPulse({ sampleRate: SR });
  const dt = 1 / 60;
  const pad = tone(500, 0.08);
  let steadyHits = 0;
  for (let i = 0; i < 120; i++) if (a.process(pad, dt).hit > 0) steadyHits++;

  // Kick every 0.5 s (30 frames) over the same pad.
  let kicks = 0;
  for (let i = 0; i < 240; i++) {
    const f = Float32Array.from(pad);
    if (i % 30 < 3) {
      const k = tone(60, 0.7);
      for (let j = 0; j < f.length; j++) f[j] += k[j];
    }
    if (a.process(f, dt).hit > 0) kicks++;
  }
  assert.ok(steadyHits <= 1, `steady tone produced ${steadyHits} hits`);
  assert.ok(kicks >= 6 && kicks <= 10, `expected ~8 kicks, got ${kicks}`);
});

test('audioPulse auto-gain fills the range for a quiet master too', () => {
  const a = createAudioPulse({ sampleRate: SR });
  const p = a.process(tone(80, 0.05), 1 / 60);
  assert.ok(p.bass > 0.9, JSON.stringify(p));
});

// ---- source choice ----------------------------------------------------------

test('choosePulse prefers live audio, then lyrics while playing, else rest', () => {
  const audio = { ...zeroPulse('audio'), bass: 0.4 };
  const lyrics = { ...zeroPulse('lyrics'), hit: 1 };
  assert.equal(choosePulse({ audio, lyrics, playing: true }), audio);
  assert.equal(choosePulse({ audio: zeroPulse('audio'), lyrics, playing: true }), lyrics);
  assert.equal(choosePulse({ audio: null, lyrics, playing: false }).source, 'idle');
});

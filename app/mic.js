// Microphone capture for auto-detect. Keeps a rolling buffer of the last N
// seconds of audio and remembers when playback started (audio onset), so the
// detector can compute song position as `now - onsetAt`.
//
// Browser/Electron-renderer only (needs getUserMedia + Web Audio). The pure
// helpers it relies on (encodeWAV, rms) live in wav.js and are unit-tested.

import { encodeWAV, rms } from './wav.js';

export class Mic {
  constructor({ seconds = 12, sampleRate = 44100, onsetThreshold = 0.02, deviceId = null, stream = null } = {}) {
    this.seconds = seconds;
    this.sampleRate = sampleRate;
    this.onsetThreshold = onsetThreshold;
    this.deviceId = deviceId; // specific input (e.g. USB line-in), or null = default
    this._providedStream = stream; // pre-acquired stream (e.g. system-audio loopback)
    this.buffer = new Float32Array(seconds * sampleRate);
    this.writeIndex = 0;
    this.filled = false;
    this.onsetAt = null; // wall-clock (s) when audio first crossed the threshold
    this.level = 0; // smoothed input RMS (0..1), for a live UI meter
    this._ctx = null;
    this._node = null;
    this._stream = null;
  }

  async start() {
    if (this._providedStream) {
      this._stream = this._providedStream;
    } else {
      // Disable all the "cleanup" DSP — for line-in / vinyl we want the raw signal,
      // and noise suppression / AGC would corrupt the fingerprint.
      const audio = { echoCancellation: false, noiseSuppression: false, autoGainControl: false };
      if (this.deviceId) audio.deviceId = { exact: this.deviceId };
      this._stream = await navigator.mediaDevices.getUserMedia({ audio });
    }
    this._ctx = new AudioContext({ sampleRate: this.sampleRate });
    const source = this._ctx.createMediaStreamSource(this._stream);
    // ScriptProcessor is deprecated but universally available and fine here.
    this._node = this._ctx.createScriptProcessor(4096, 1, 1);
    this._node.onaudioprocess = (e) => this._onAudio(e.inputBuffer.getChannelData(0));
    source.connect(this._node);
    // Keep the processor graph alive without playing the input (avoids feedback
    // when capturing speakers / loopback / line-in while music is playing).
    this._silent = this._ctx.createGain();
    this._silent.gain.value = 0;
    this._node.connect(this._silent);
    this._silent.connect(this._ctx.destination);
  }

  _onAudio(input) {
    const level = rms(input);
    // Smooth the level a little so the UI meter doesn't strobe.
    this.level = this.level * 0.6 + level * 0.4;
    // Detect the moment the record starts (rising above the noise floor).
    if (this.onsetAt == null && level > this.onsetThreshold) {
      this.onsetAt = performance.now() / 1000;
    }
    // Append into the ring buffer.
    for (let i = 0; i < input.length; i++) {
      this.buffer[this.writeIndex] = input[i];
      if (++this.writeIndex >= this.buffer.length) {
        this.writeIndex = 0;
        this.filled = true;
      }
    }
  }

  // Return the last N seconds as a WAV plus the onset time, or null if we haven't
  // heard the music start yet.
  async captureChunk() {
    if (this.onsetAt == null) return null;
    const ordered = this._orderedBuffer();
    return { wav: encodeWAV(ordered, this.sampleRate), onsetAt: this.onsetAt };
  }

  _orderedBuffer() {
    if (!this.filled) return this.buffer.slice(0, this.writeIndex);
    const out = new Float32Array(this.buffer.length);
    const tail = this.buffer.length - this.writeIndex;
    out.set(this.buffer.subarray(this.writeIndex), 0);
    out.set(this.buffer.subarray(0, this.writeIndex), tail);
    return out;
  }

  /**
   * The newest `n` samples, oldest first, reusing one array (called every
   * animation frame by the stage pulse). Null until that much has arrived.
   */
  latestFrame(n) {
    const total = this.filled ? this.buffer.length : this.writeIndex;
    if (!this._ctx || n > total) return null;
    if (!this._frame || this._frame.length !== n) this._frame = new Float32Array(n);
    const start = (this.writeIndex - n + this.buffer.length) % this.buffer.length;
    const first = Math.min(n, this.buffer.length - start);
    this._frame.set(this.buffer.subarray(start, start + first), 0);
    if (first < n) this._frame.set(this.buffer.subarray(0, n - first), first);
    return this._frame;
  }

  /** Chronological PCM from the ring buffer (for vocal alignment). */
  getOrderedPcm() {
    return this._orderedBuffer();
  }

  stop() {
    try {
      this._node && this._node.disconnect();
      this._silent && this._silent.disconnect();
      this._stream && this._stream.getTracks().forEach((t) => t.stop());
      this._ctx && this._ctx.close();
    } catch {
      /* ignore */
    }
    this.onsetAt = null;
    this.filled = false;
    this.writeIndex = 0;
    this.level = 0;
  }
}

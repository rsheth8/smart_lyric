// Where the stage pulse hears the music (browser / Electron renderer only).
//
// Two sources, newest frame on demand:
//   1. Our own <audio> element (local files): tapped through captureStream(),
//      which copies the decoded audio WITHOUT rerouting playback. A
//      createMediaElementSource tap would move the element's output into Web
//      Audio, and a suspended AudioContext would then silence the song.
//   2. Whatever capture is already running for vocal alignment (system tap,
//      loopback or mic). We only read its ring buffer; we never open a new
//      capture or ask for a permission just to draw light.
// When neither has audio, the display falls back to the lyric pulse.

import { AUDIO_FRAME } from './pulse.js';

export function createPulseFeed({ audioEl, getMic } = {}) {
  let ctx = null;
  let analyser = null;
  let source = null;
  let trackId = '';
  let buf = null;
  let failed = false;

  function rebuild() {
    if (failed || !audioEl) return;
    const capture = audioEl.captureStream || audioEl.mozCaptureStream;
    if (typeof capture !== 'function') {
      failed = true; // e.g. Safari: lyric pulse only for local files
      return;
    }
    try {
      const stream = capture.call(audioEl);
      const track = stream.getAudioTracks()[0];
      if (!track || track.id === trackId) return;
      ctx ||= new AudioContext();
      if (ctx.state === 'suspended') ctx.resume().catch(() => {});
      if (!analyser) {
        analyser = ctx.createAnalyser();
        analyser.fftSize = AUDIO_FRAME;
        analyser.smoothingTimeConstant = 0;
        // Keep the graph pulled without making a sound.
        const mute = ctx.createGain();
        mute.gain.value = 0;
        analyser.connect(mute);
        mute.connect(ctx.destination);
        buf = new Float32Array(AUDIO_FRAME);
      }
      source?.disconnect();
      source = ctx.createMediaStreamSource(new MediaStream([track]));
      source.connect(analyser);
      trackId = track.id;
    } catch {
      // Cross-origin media or an unsupported browser: no element tap.
      failed = true;
    }
  }

  // The captured track changes whenever the element loads a new file.
  audioEl?.addEventListener('playing', rebuild);

  function elementFrame() {
    if (!analyser || !audioEl || audioEl.paused || audioEl.ended) return null;
    analyser.getFloatTimeDomainData(buf);
    return { samples: buf, sampleRate: ctx.sampleRate };
  }

  function micFrame() {
    const mic = getMic?.();
    const samples = mic?.latestFrame?.(AUDIO_FRAME);
    return samples ? { samples, sampleRate: mic.sampleRate } : null;
  }

  return () => elementFrame() || micFrame();
}

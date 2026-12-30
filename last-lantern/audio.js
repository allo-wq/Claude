"use strict";
// All sound is synthesised: no audio files.
const Sound = (() => {
  let ac, sfx, music, noiseBuf, nextBeat = 0, beat = 0;
  const vol = { sfx: .7, music: .6 };
  const mood = { on: false, fight: 0, low: false, dawn: false };
  const last = {};

  function wake() {
    if (!ac) {
      const AC = window.AudioContext || window.webkitAudioContext; if (!AC) return;
      ac = new AC();
      const comp = ac.createDynamicsCompressor(); comp.connect(ac.destination);
      sfx = ac.createGain(); sfx.connect(comp); music = ac.createGain(); music.connect(comp);
      noiseBuf = ac.createBuffer(1, ac.sampleRate, ac.sampleRate);
      const d = noiseBuf.getChannelData(0); for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
      apply();
    }
    if (ac.state === "suspended") ac.resume().catch(() => {});
  }
  function apply() { if (ac) { sfx.gain.value = vol.sfx * .5; music.gain.value = vol.music * .32; } }

  function tone(out, t, type, f0, f1, len, gain, attack = .005) {
    const o = ac.createOscillator(), g = ac.createGain(); o.type = type;
    o.frequency.setValueAtTime(f0, t); o.frequency.exponentialRampToValueAtTime(Math.max(20, f1), t + len);
    g.gain.setValueAtTime(.0001, t); g.gain.exponentialRampToValueAtTime(gain, t + attack); g.gain.exponentialRampToValueAtTime(.0001, t + len);
    o.connect(g); g.connect(out); o.start(t); o.stop(t + len + .02);
  }
  function noise(out, t, type, f0, f1, len, gain) {
    const s = ac.createBufferSource(), f = ac.createBiquadFilter(), g = ac.createGain(); s.buffer = noiseBuf; s.loop = true;
    f.type = type; f.Q.value = 1.2; f.frequency.setValueAtTime(f0, t); f.frequency.exponentialRampToValueAtTime(f1, t + len);
    g.gain.setValueAtTime(gain, t); g.gain.exponentialRampToValueAtTime(.0001, t + len);
    s.connect(f); f.connect(g); g.connect(out); s.start(t, Math.random() * .5); s.stop(t + len);
  }
  const kinds = {
    spark: t => { noise(sfx, t, "bandpass", 3200, 900, .09, .35); tone(sfx, t, "triangle", 880, 330, .1, .28); },
    fizzle: t => noise(sfx, t, "highpass", 2500, 5000, .12, .12),
    hit: t => { noise(sfx, t, "lowpass", 1400, 300, .07, .4); tone(sfx, t, "square", 240, 120, .05, .1); },
    die: t => { noise(sfx, t, "bandpass", 900, 180, .28, .5); tone(sfx, t, "sawtooth", 190, 45, .25, .16); },
    ember: t => { const f = [587, 698, 880, 1047][Math.random() * 4 | 0]; tone(sfx, t, "sine", f, f * 1.01, .16, .16); },
    hurt: t => { noise(sfx, t, "lowpass", 900, 120, .3, .9); tone(sfx, t, "sawtooth", 160, 50, .35, .4); },
    flare: t => { noise(sfx, t, "lowpass", 5000, 200, .7, .9); tone(sfx, t, "sine", 130, 38, .6, .8); },
    dash: t => noise(sfx, t, "bandpass", 500, 2600, .16, .35),
    kindle: t => { noise(sfx, t, "bandpass", 400, 1800, .5, .6); [294, 440, 587].forEach((f, i) => tone(sfx, t + i * .07, "triangle", f, f, .5, .2)); },
    spit: t => tone(sfx, t, "sine", 140, 320, .16, .25),
    roar: t => { noise(sfx, t, "lowpass", 500, 90, 1.3, 1); tone(sfx, t, "sawtooth", 95, 38, 1.4, .5, .08); tone(sfx, t, "sawtooth", 101, 41, 1.4, .4, .08); },
    wave: t => { tone(sfx, t, "sine", 147, 146, 2.2, .5, .02); tone(sfx, t, "sine", 353, 350, 1.4, .16, .02); },
    clear: t => [294, 370, 440, 587].forEach((f, i) => tone(sfx, t + i * .09, "triangle", f, f, .6, .24)),
    move: t => tone(sfx, t, "triangle", 440, 420, .05, .12),
    pick: t => { tone(sfx, t, "triangle", 440, 440, .12, .25); tone(sfx, t + .08, "triangle", 660, 660, .25, .25); },
    out: t => { noise(sfx, t, "highpass", 6000, 700, 1.1, .5); tone(sfx, t, "sine", 294, 73, 1.8, .5); }
  };
  function play(name) {
    if (!ac || ac.state !== "running" || !vol.sfx) return;
    const t = ac.currentTime; if (last[name] && t - last[name] < .035) return; last[name] = t; kinds[name](t);
  }

  // A slow, wandering score in D minor that grows a pulse when shades are near and turns major at dawn.
  const minor = [146.8, 174.6, 220, 261.6, 293.7, 349.2, 440], major = [146.8, 185, 220, 293.7, 370, 440, 587.3];
  const roots = [73.4, 73.4, 58.3, 65.4], rootsDawn = [73.4, 98, 110, 73.4];
  function tick() {
    if (!ac || ac.state !== "running" || !mood.on) { nextBeat = 0; return; }
    if (nextBeat < ac.currentTime) nextBeat = ac.currentTime + .05;
    while (nextBeat < ac.currentTime + .25) {
      const t = nextBeat, bar = beat >> 3, root = (mood.dawn ? rootsDawn : roots)[bar & 3], scale = mood.dawn ? major : minor;
      if (beat % 8 === 0) [1, 1.5, 2.005, mood.dawn ? 2.52 : 2.38].forEach((m, i) => tone(music, t, i < 2 ? "triangle" : "sine", root * m, root * m, 3.6, .3 / (1 + i * .4), 1.1));
      if (Math.random() < (beat % 2 ? .22 : .5)) { const f = scale[Math.random() * scale.length | 0] * 2; tone(music, t, "sine", f, f, 1.3, .2); tone(music, t + .375, "sine", f, f, 1, .07); }
      if (mood.fight > 0) {
        if (beat % 4 === 0 || (mood.fight > 1 && beat % 8 === 6)) tone(music, t, "sine", 120, 40, .22, .9);
        if (beat % 2) noise(music, t, "highpass", 6000, 8000, .05, .14);
        tone(music, t, "triangle", root * (beat % 4 === 3 ? 1.5 : 1), root, .2, .4);
        if (mood.fight > 1) tone(music, t, "sawtooth", root * 2 * [1, 1, 1.19, 1, 1.5, 1.33, 1.19, 1][beat % 8], root * 2, .16, .13);
      }
      if (mood.low) { tone(music, t, "sine", 62, 40, .12, 1.1); tone(music, t + .14, "sine", 55, 36, .12, .8); }
      beat++; nextBeat += mood.fight > 1 ? .3 : .36;
    }
  }
  setInterval(tick, 60);
  return { wake, play, vol, apply, mood };
})();

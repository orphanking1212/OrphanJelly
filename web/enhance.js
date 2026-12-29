// Voice mode, night mode and video polish for browsers: what mpv does in the
// installed apps, with the browser's own sound and graphics tools.
(() => {
  const states = new WeakMap();
  const FRAG = `precision mediump float;
uniform sampler2D t; uniform vec2 px; uniform float level, seed; varying vec2 uv;
const vec3 L = vec3(.2126, .7152, .0722);
void main() {
  vec3 c = texture2D(t, uv).rgb; float y = dot(c, L), sum = 0., w = 0., soft = 0.;
  float r = level < 1.5 ? .025 : level < 2.5 ? .045 : .07;
  for (int j = -2; j <= 2; j++) for (int i = -2; i <= 2; i++) {
    float p = dot(texture2D(t, uv + vec2(float(i), float(j)) * px).rgb, L), d = p - y;
    float g = exp(-float(i * i + j * j) / 3.4), k = g * exp(-d * d / (2. * r * r));
    sum += p * k; w += k; soft += p * g;
  }
  float clean = sum / w, sharp = level < 1.5 ? 0. : level < 2.5 ? .35 : .5;
  c += clean - y + sharp * (clean - soft / 11.2766);
  float boost = level < 1.5 ? 0. : level < 2.5 ? .02 : .04;
  c = (c - .5) * (1. + boost) + .5; c = mix(vec3(dot(c, L)), c, 1. + 2. * boost);
  // A little noise hides the steps in smooth areas.
  c += (fract(sin(dot(uv + seed, vec2(12.9898, 78.233))) * 43758.5453) - .5) / 170.;
  gl_FragColor = vec4(c, 1.);
}`;
  const VERT = 'attribute vec2 p; varying vec2 uv; void main() { uv = p * .5 + .5; gl_Position = vec4(p, 0., 1.); }';

  function painter(canvas) {
    const gl = canvas.getContext('webgl', { alpha: false });
    if (!gl) return null;
    const prog = gl.createProgram();
    for (const [kind, text] of [[gl.VERTEX_SHADER, VERT], [gl.FRAGMENT_SHADER, FRAG]]) {
      const s = gl.createShader(kind); gl.shaderSource(s, text); gl.compileShader(s);
      if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) { console.warn('polish', gl.getShaderInfoLog(s)); return null; }
      gl.attachShader(prog, s);
    }
    gl.linkProgram(prog); gl.useProgram(prog);
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
    const at = gl.getAttribLocation(prog, 'p'); gl.enableVertexAttribArray(at); gl.vertexAttribPointer(at, 2, gl.FLOAT, false, 0, 0);
    gl.bindTexture(gl.TEXTURE_2D, gl.createTexture());
    for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
    gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, true);
    const u = (n) => gl.getUniformLocation(prog, n), px = u('px'), level = u('level'), seed = u('seed');
    return (video, lv) => {
      const w = video.videoWidth, h = video.videoHeight;
      if (canvas.width !== w || canvas.height !== h) { canvas.width = w; canvas.height = h; gl.viewport(0, 0, w, h); }
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGB, gl.RGB, gl.UNSIGNED_BYTE, video);
      gl.uniform2f(px, 1 / w, 1 / h); gl.uniform1f(level, lv); gl.uniform1f(seed, Math.random());
      gl.drawArrays(gl.TRIANGLES, 0, 3);
    };
  }

  function picture(s, video) {
    if (!s.level) { if (s.canvas) s.canvas.style.display = 'none'; return; }
    if (s.broken || s.looping) return;
    s.looping = true;
    const next = () => (video.requestVideoFrameCallback ? video.requestVideoFrameCallback(draw) : requestAnimationFrame(draw));
    function draw() {
      if (!s.level || !video.isConnected) { s.looping = false; if (s.canvas) s.canvas.style.display = 'none'; return; }
      if (video.readyState >= 2 && video.videoWidth) {
        try {
          if (!s.canvas) {
            s.canvas = document.createElement('canvas');
            s.canvas.style.cssText = 'position:absolute;inset:0;width:100%;height:100%;object-fit:contain;pointer-events:none';
            s.paint = painter(s.canvas);
            if (!s.paint) throw new Error('no WebGL');
          }
          if (s.canvas.parentNode !== video.parentNode) video.after(s.canvas);
          s.paint(video, s.level);
          s.canvas.style.display = '';
          s.drawn = (s.drawn || 0) + 1;
        } catch (e) { console.warn('polish is not possible here:', e.message); s.broken = true; s.looping = false; s.canvas?.remove(); return; }
      }
      next();
    }
    draw();
    // A paused video sends no new picture, so ask for one now.
    if (video.paused) requestAnimationFrame(draw);
  }

  // The same steps as audioProps in app_settings.dart, on the browser's own
  // sound tools. Their compressor adds loudness by itself; the gains after it
  // make up the difference to mpv's.
  function soundChain(ctx) {
    const eq = (type, f, Q, gain) => { const n = ctx.createBiquadFilter(); n.type = type; n.frequency.value = f; n.Q.value = Q; n.gain.value = gain; return n; };
    const comp = (t, r, a, rel, knee) => { const n = ctx.createDynamicsCompressor(); n.threshold.value = t; n.ratio.value = r; n.attack.value = a; n.release.value = rel; n.knee.value = knee; return n; };
    const gain = (v) => { const n = ctx.createGain(); n.gain.value = v; return n; };
    // Surround to stereo with louder dialogue. Stereo passes unchanged.
    const input = ctx.createGain(); input.channelCount = 6; input.channelCountMode = 'explicit';
    const split = ctx.createChannelSplitter(6), join = ctx.createChannelMerger(2); input.connect(split);
    for (const [from, to, v] of [[0, 0, 1], [1, 1, 1], [2, 0, .85], [2, 1, .85], [4, 0, .4], [5, 1, .4]]) { const g = gain(v); split.connect(g, from); g.connect(join, 0, to); }
    const line = (nodes) => nodes.reduce((a, b) => (a.connect(b), b), join);
    const modes = [null,
      line([eq('highpass', 80, .7, 0), eq('peaking', 250, 1, -3), eq('peaking', 1800, .8, 5), eq('peaking', 3500, 1, 4), eq('peaking', 7500, 1, -2), comp(-34, 3, .008, .22, 6), gain(1.45), comp(-1.5, 20, .001, .05, 0)]),
      line([eq('highpass', 90, .7, 0), eq('lowshelf', 160, 1, -9), eq('peaking', 1800, .8, 5), eq('peaking', 3500, 1, 3), eq('peaking', 8000, .8, -4), comp(-42, 5, .005, .35, 6), gain(1.37), comp(-24, 12, .002, .15, 3), gain(.7), comp(-3.5, 20, .001, .05, 0)])];
    return { input, modes };
  }
  window.ojSoundChain = soundChain;

  // The same volume for everything, like mpv's loudnorm in the installed apps:
  // measure how loud it is the way broadcasters do, and turn it up or down
  // slowly. Whispers and explosions keep their distance.
  function leveler(ctx) {
    const input = ctx.createGain(), amp = ctx.createGain(), stop = ctx.createDynamicsCompressor();
    stop.threshold.value = -1.5; stop.ratio.value = 20; stop.attack.value = .001; stop.release.value = .05; stop.knee.value = 0;
    // The browser's limiter lets short peaks through: leave them some room.
    const room = ctx.createGain(); room.gain.value = .85;
    input.connect(amp); amp.connect(stop); stop.connect(room);
    const shelf = ctx.createBiquadFilter(), low = ctx.createBiquadFilter(), split = ctx.createChannelSplitter(2);
    shelf.type = 'highshelf'; shelf.frequency.value = 1500; shelf.gain.value = 4;
    low.type = 'highpass'; low.frequency.value = 38; low.Q.value = -6;
    shelf.channelCount = 2; shelf.channelCountMode = 'explicit';
    input.connect(shelf); shelf.connect(low); low.connect(split);
    const ears = [0, 1].map((c) => { const a = ctx.createAnalyser(); a.fftSize = 8192; split.connect(a, c); return a; });
    const data = new Float32Array(8192);
    let past = [];
    const db = (p) => 10 * Math.log10(p) - .69, mean = (l) => l.reduce((a, b) => a + b, 0) / l.length;
    const step = () => {
      if (ctx.state !== 'running') return;
      let power = 0;
      for (const a of ears) { a.getFloatTimeDomainData(data); let sum = 0; for (const x of data) sum += x * x; power += sum / data.length; }
      // Silence, a pause and whispers do not count.
      if (power > 1e-6) past.push(power);
      if (past.length > 300) past.shift();
      if (past.length < 3) return;
      const gate = mean(past) / 10, now = db(mean(past.filter((p) => p > gate)));
      const want = Math.max(-20, Math.min(26, -16.5 - now));
      amp.gain.setTargetAtTime(10 ** (want / 20), ctx.currentTime, past.length < 15 ? .15 : 1.5);
      out.now = now; out.gain = want;
    };
    const timer = setInterval(step, 200);
    const out = { input, output: room, forget: () => { past = []; }, end: () => clearInterval(timer) };
    return out;
  }
  window.ojLeveler = leveler;

  function sound(s, video) {
    if (!s.voice && !s.even && !s.audio) return;
    if (!s.audio) {
      const ctx = new AudioContext();
      s.audio = { ctx, ...soundChain(ctx), level: leveler(ctx) };
      video.addEventListener('loadstart', () => s.audio.level.forget());
      // Until the browser allows sound, the video keeps its own, or it would go silent.
      const attach = () => { if (ctx.state === 'running' && !s.source) { s.source = ctx.createMediaElementSource(video); route(s); } };
      ctx.onstatechange = attach;
      ctx.resume().then(attach, () => {});
      const wake = () => { if (ctx.state === 'suspended') ctx.resume(); };
      s.wake = wake; for (const e of ['pointerdown', 'keydown']) addEventListener(e, wake);
      video.addEventListener('play', wake);
    }
    route(s);
  }
  function route(s) {
    if (!s.source) return;
    const { ctx, input, modes, level } = s.audio;
    s.source.disconnect(); level.output.disconnect(); for (const m of modes) m?.disconnect();
    let last = s.source;
    if (s.voice) { last.connect(input); last = modes[s.voice]; }
    if (s.even) { last.connect(level.input); last = level.output; }
    last.connect(ctx.destination);
  }

  window.ojEnhance = (video, level, voice, even) => {
    let s = states.get(video);
    if (!s) states.set(video, (s = {}));
    s.level = level; s.voice = voice; s.even = even;
    window.ojEnhanced = s;
    picture(s, video); sound(s, video);
  };
  window.ojEnhanceEnd = (video) => {
    const s = states.get(video); if (!s) return;
    s.level = 0; s.canvas?.remove(); s.audio?.level.end(); s.audio?.ctx.close();
    if (s.wake) for (const e of ['pointerdown', 'keydown']) removeEventListener(e, s.wake);
    states.delete(video);
  };
})();

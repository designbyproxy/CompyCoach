// The takeover's hero type, ported from CompyCoach/ExtrudedText.swift.
//
// Big Shoulders 900 extruded out of the ground like a block pushed toward the viewer. Each
// character's face is a crisp glyph; its side walls are painted behind it at a coarse cell size
// with noise dithering across four ramp tones, lit near the face and falling into the ground at the
// back. Light comes from the top left. On play, the characters push out of the wall one after
// another on the carry spring.
//
// The element's box is the text's cap box (top = cap height, bottom = baseline), so it lines up with
// cap-trimmed companions. The walls draw outside that box, down and to the right.
//
// Markup: <span class="extrude" data-text="10"></span>. Size comes from the element's CSS font-size.

const DEPTH = { x: 0.045, y: 0.065 }; // extrusion as a fraction of font size, away from the light
const LAYERS = 40;
const STAGGER = 0.07;
const DURATION = 1.0;

// Face goes from n-850 (flush with the wall) to n-100 (lit). Walls step n-600 → surface.
const FACE_FROM = [0x23, 0x21, 0x1f];
const FACE_TO = [0xec, 0xe4, 0xd3];
const LIGHT = "#f5f0e8";
const TONES = [[0x5a, 0x58, 0x52], [0x3f, 0x3d, 0x38], [0x2d, 0x2b, 0x28], [0x1a, 0x19, 0x17]];

// The carry spring sampled as a curve, same values as DBP.carryCurve and the CSS --e-carry.
const CARRY = [
  0, 0.017, 0.062, 0.125, 0.198, 0.276, 0.355, 0.432, 0.505, 0.573, 0.635, 0.691, 0.741, 0.784,
  0.822, 0.855, 0.882, 0.906, 0.926, 0.942, 0.955, 0.966, 0.975, 0.982, 0.988, 0.992, 0.996, 0.998,
  1, 1.001, 1.002, 1.003, 1.003, 1.003, 1.003, 1.003, 1.003, 1.002, 1.002, 1,
];

function carry(t) {
  if (t <= 0) return 0;
  if (t >= 1) return 1;
  const x = t * (CARRY.length - 1);
  const i = Math.floor(x);
  return CARRY[i] + (CARRY[i + 1] - CARRY[i]) * (x - i);
}

/** Stable white-noise threshold per cell, so the grain is random but never shimmers. */
function noise(x, y) {
  const s = Math.sin(x * 12.9898 + y * 78.233) * 43758.5453;
  return s - Math.floor(s);
}

const reduceMotion = matchMedia("(prefers-reduced-motion: reduce)");

export class Extrusion {
  constructor(el) {
    this.el = el;
    this.canvas = document.createElement("canvas");
    this.canvas.setAttribute("aria-hidden", "true");
    this.label = document.createElement("span");
    this.label.className = "sr-only";
    el.replaceChildren(this.label, this.canvas);
    this.mask = document.createElement("canvas");
    this.maskCtx = this.mask.getContext("2d", { willReadFrequently: true });
    this.ks = [];
    this.start = Infinity;
    this.frame = 0;
    this.setText(el.dataset.text || el.textContent.trim());
    let pending = 0;
    addEventListener("resize", () => {
      cancelAnimationFrame(pending);
      pending = requestAnimationFrame(() => this.layout());
    }, { passive: true });
  }

  setText(text) {
    this.text = text.toUpperCase();
    this.label.textContent = text;
    this.ks = Array(this.text.length).fill(this.ks.length ? this.ks[0] : 0);
    this.layout();
  }

  layout() {
    const size = parseFloat(getComputedStyle(this.el).fontSize);
    if (!size) return;
    const ctx = this.canvas.getContext("2d");
    const font = `900 ${size}px "Big Shoulders"`;
    ctx.font = font;
    const kern = -0.01 * size;
    const chars = [...this.text];
    this.glyphs = chars.map((ch, i) => ({
      ch,
      x: ctx.measureText(chars.slice(0, i).join("")).width + i * kern,
    }));
    this.size = size;
    this.font = font;
    this.width = ctx.measureText(this.text).width + chars.length * kern;
    this.capHeight = ctx.measureText("H").actualBoundingBoxAscent;
    this.pad = Math.ceil(size * 0.1);
    this.cell = Math.max(2, Math.round(size / 110));

    const cw = this.width + this.pad * 2;
    const ch = this.capHeight + this.pad * 2;
    const dpr = Math.min(window.devicePixelRatio || 1, 2);
    this.el.style.width = `${this.width}px`;
    this.el.style.height = `${this.capHeight}px`;
    Object.assign(this.canvas.style, {
      width: `${cw}px`, height: `${ch}px`, left: `${-this.pad}px`, top: `${-this.pad}px`,
    });
    this.canvas.width = Math.ceil(cw * dpr);
    this.canvas.height = Math.ceil(ch * dpr);
    this.dpr = dpr;
    this.mask.width = Math.ceil(cw / this.cell);
    this.mask.height = Math.ceil(ch / this.cell);
    this.draw();
  }

  /** Push the characters out of the wall, starting `delay` seconds from now. */
  play(delay = 0.3) {
    cancelAnimationFrame(this.frame);
    if (reduceMotion.matches) {
      this.ks = this.ks.map(() => 1);
      this.draw();
      return;
    }
    this.ks = this.ks.map(() => 0);
    this.start = performance.now() + delay * 1000;
    const total = (delay + DURATION + STAGGER * Math.max(this.ks.length - 1, 0) + 0.1) * 1000;
    const end = performance.now() + total;
    const tick = (now) => {
      const elapsed = (now - this.start) / 1000;
      this.ks = this.ks.map((_, i) => carry((elapsed - i * STAGGER) / DURATION));
      this.draw();
      if (now < end) this.frame = requestAnimationFrame(tick);
      else { this.ks = this.ks.map(() => 1); this.draw(); }
    };
    this.frame = requestAnimationFrame(tick);
  }

  /** Show the characters flush with the wall, ready to play. */
  reset() {
    cancelAnimationFrame(this.frame);
    this.ks = this.ks.map(() => (reduceMotion.matches ? 1 : 0));
    this.draw();
  }

  draw() {
    if (!this.glyphs) return;
    const ctx = this.canvas.getContext("2d");
    ctx.setTransform(this.dpr, 0, 0, this.dpr, 0, 0);
    ctx.clearRect(0, 0, this.canvas.width, this.canvas.height);

    if (this.paintWalls()) {
      ctx.imageSmoothingEnabled = false;
      ctx.drawImage(this.mask, 0, 0, this.mask.width * this.cell, this.mask.height * this.cell);
    }

    const d = { x: DEPTH.x * this.size, y: DEPTH.y * this.size };
    const highlight = 0.004 * this.size;
    ctx.font = this.font;
    ctx.textBaseline = "alphabetic";
    this.glyphs.forEach((g, i) => {
      const k = this.ks[i] ?? 0;
      const kc = Math.min(1, Math.max(0, k));
      // The face rides out from the wall plane (offset by the full depth) toward the light.
      const x = this.pad + g.x + (1 - k) * d.x;
      const y = this.pad + this.capHeight + (1 - k) * d.y;
      ctx.fillStyle = LIGHT;
      ctx.fillText(g.ch, x - highlight * kc, y - highlight * kc);
      const c = FACE_FROM.map((f, j) => Math.round(f + (FACE_TO[j] - f) * kc));
      ctx.fillStyle = `rgb(${c[0]},${c[1]},${c[2]})`;
      ctx.fillText(g.ch, x, y);
    });
  }

  /**
   * Paint the walls at cell resolution. Every character is stamped LAYERS times along its
   * extrusion (far first, so nearer layers win), tagged with its layer index in red and its
   * character index in green; each covered cell then maps its depth to a dithered ramp tone,
   * blended toward the flush color by how far that character has pushed out.
   */
  paintWalls() {
    const { mask, maskCtx: m, cell, ks, glyphs } = this;
    if (!ks.some((k) => k > 0.03)) return false;
    const w = mask.width, h = mask.height;
    m.setTransform(1, 0, 0, 1, 0, 0);
    m.clearRect(0, 0, w, h);
    m.setTransform(1 / cell, 0, 0, 1 / cell, 0, 0);
    m.font = this.font;
    m.textBaseline = "alphabetic";

    const d = { x: DEPTH.x * this.size, y: DEPTH.y * this.size };
    for (let layer = LAYERS; layer >= 0; layer--) {
      const t = layer / LAYERS;
      glyphs.forEach((g, i) => {
        if (ks[i] <= 0.001) return;
        const along = (1 - ks[i]) + ks[i] * t; // face at (1-k), base at 1, in units of full depth
        m.fillStyle = `rgb(${layer},${i},0)`;
        m.fillText(g.ch, this.pad + g.x + along * d.x, this.pad + this.capHeight + along * d.y);
      });
    }

    const image = m.getImageData(0, 0, w, h);
    const px = image.data;
    const steps = TONES.length - 1;
    for (let y = 0; y < h; y++) {
      for (let x = 0; x < w; x++) {
        const p = (y * w + x) * 4;
        if (px[p + 3] < 128) { px[p + 3] = 0; continue; }
        const ci = Math.min(glyphs.length - 1, Math.round(px[p + 1]));
        const kc = Math.min(1, Math.max(0, ks[ci]));
        if (kc <= 0.03) { px[p + 3] = 0; continue; }
        const tone = (Math.max(1, Math.round(px[p])) / LAYERS) * steps;
        let b = Math.floor(tone);
        if (noise(x, y) < tone - b) b += 1;
        const lit = TONES[Math.min(b, steps)];
        for (let c = 0; c < 3; c++) px[p + c] = FACE_FROM[c] + (lit[c] - FACE_FROM[c]) * kc;
        px[p + 3] = 255;
      }
    }
    m.setTransform(1, 0, 0, 1, 0, 0);
    m.putImageData(image, 0, 0);
    return true;
  }
}

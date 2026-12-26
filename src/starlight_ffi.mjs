// Browser FFI for Starlight Pipeworks (Gleam 1.19 -> JavaScript Target)
// Provides:
// 1. 60 FPS High-DPI HTML5 Canvas Cosmic & Optical Beam Renderer
// 2. Zero-dependency Web Audio API Polyphonic Lydian FM/Chord Synthesizer
// 3. Declarative DOM Event Delegation & Immutable Timeline Scrubber Sync

const GRID_W = 9;
const GRID_H = 7;
const CELL = 70;
const PAD = 28;
const LOGICAL_W = GRID_W * CELL + PAD * 2; // 686
const LOGICAL_H = GRID_H * CELL + PAD * 2; // 546

// Cosmic C-Lydian Scale (C4, D4, E4, F#4, G4, A4, B4, C5, D5, E5, F#5, G5)
const LYDIAN_FREQS = [
  261.63, 293.66, 329.63, 369.99, 392.0, 440.0,
  493.88, 523.25, 587.33, 659.25, 739.99, 783.99,
];

let appState = null;
let canvas = null;
let ctx = null;
let particles = [];
let bgStars = [];

// Frame render state
let frameTimeSec = 0;
let frameProgress = 0;
let frameHoverX = -1;
let frameHoverY = -1;
let frameHoverTool = "";
let frameSolved = false;

// Web Audio state
let audioCtx = null;
let masterGain = null;
let delaySend = null;

function initStars() {
  bgStars = [];
  for (let i = 0; i < 95; i++) {
    bgStars.push({
      x: Math.random() * LOGICAL_W,
      y: Math.random() * LOGICAL_H,
      r: 0.5 + Math.random() * 1.5,
      phase: Math.random() * Math.PI * 2,
      speed: 0.8 + Math.random() * 2.2,
      tint: i % 5 === 0 ? "#ffaff3" : i % 7 === 0 ? "#7dcfff" : "#ffffff",
    });
  }
}

export function boot_browser_app(
  initialModel,
  onTick,
  onRender,
  onClick,
  onHover,
  onAction,
  onKey,
  getTempoMs,
  getIsPlaying,
) {
  if (typeof window === "undefined") return;

  initStars();

  appState = {
    model: initialModel,
    onTick,
    onRender,
    onClick,
    onHover,
    onAction,
    onKey,
    getTempoMs,
    getIsPlaying,
    lastTickTime: performance.now(),
  };

  const setup = () => {
    canvas = document.getElementById("starlight-canvas");
    if (canvas) {
      setupCanvasHiDPI();
      bindCanvasEvents();
    }
    bindGlobalEvents();
    requestAnimationFrame(animationLoop);
  };

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", setup);
  } else {
    setup();
  }
}

function setupCanvasHiDPI() {
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  canvas.width = LOGICAL_W * dpr;
  canvas.height = LOGICAL_H * dpr;
  canvas.style.aspectRatio = `${LOGICAL_W} / ${LOGICAL_H}`;
  ctx = canvas.getContext("2d");
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
}

function clientToGrid(evt) {
  if (!canvas) return { gx: -1, gy: -1 };
  const rect = canvas.getBoundingClientRect();
  const scaleX = LOGICAL_W / rect.width;
  const scaleY = LOGICAL_H / rect.height;
  const lx = (evt.clientX - rect.left) * scaleX - PAD;
  const ly = (evt.clientY - rect.top) * scaleY - PAD;
  const gx = Math.floor(lx / CELL);
  const gy = Math.floor(ly / CELL);
  if (gx < 0 || gx >= GRID_W || gy < 0 || gy >= GRID_H) {
    return { gx: -1, gy: -1 };
  }
  return { gx, gy };
}

function bindCanvasEvents() {
  canvas.addEventListener("mousedown", (evt) => {
    unlockAudio();
    if (!appState) return;
    const { gx, gy } = clientToGrid(evt);
    if (gx >= 0 && gy >= 0) {
      evt.preventDefault();
      const isRight = evt.button === 2;
      appState.model = appState.onClick(appState.model, gx, gy, isRight);
    }
  });

  canvas.addEventListener("contextmenu", (evt) => {
    evt.preventDefault();
  });

  canvas.addEventListener("mousemove", (evt) => {
    if (!appState) return;
    const { gx, gy } = clientToGrid(evt);
    appState.model = appState.onHover(appState.model, gx, gy);
  });

  canvas.addEventListener("mouseleave", () => {
    if (!appState) return;
    appState.model = appState.onHover(appState.model, -1, -1);
  });
}

function bindGlobalEvents() {
  // Event delegation for all pure-Gleam rendered buttons
  document.addEventListener("click", (evt) => {
    unlockAudio();
    if (!appState) return;
    const target = evt.target.closest("[data-action]");
    if (!target) return;
    const action = target.getAttribute("data-action");
    if (action === "scrub-timeline") return; // Handled on input
    const value = target.getAttribute("data-value") || "";
    appState.model = appState.onAction(appState.model, action, value);
    appState.lastTickTime = performance.now();
  });

  // Persistent Time-Travel Scrubber slider
  const slider = document.getElementById("time-slider");
  if (slider) {
    slider.addEventListener("input", (evt) => {
      unlockAudio();
      if (!appState) return;
      appState.model = appState.onAction(
        appState.model,
        "scrub-timeline",
        evt.target.value,
      );
    });
  }

  // Keyboard shortcuts
  window.addEventListener("keydown", (evt) => {
    if (!appState) return;
    if (
      evt.target &&
      (evt.target.tagName === "INPUT" || evt.target.tagName === "TEXTAREA")
    ) {
      return;
    }
    unlockAudio();
    if (evt.key === " ") evt.preventDefault();
    appState.model = appState.onKey(appState.model, evt.key);
  });

  window.addEventListener("resize", () => {
    if (canvas) setupCanvasHiDPI();
  });
}

function animationLoop(now) {
  if (!appState) return;
  frameTimeSec = now * 0.001;

  const isPlaying = appState.getIsPlaying(appState.model);
  const tempoMs = Math.max(120, appState.getTempoMs(appState.model));

  let progress = 1.0;
  if (isPlaying) {
    const elapsed = now - appState.lastTickTime;
    if (elapsed >= tempoMs) {
      appState.model = appState.onTick(appState.model);
      appState.lastTickTime = now - (elapsed % tempoMs);
    }
    progress = Math.min(1.0, Math.max(0.0, (now - appState.lastTickTime) / tempoMs));
  } else {
    appState.lastTickTime = now;
  }

  if (ctx) {
    appState.onRender(appState.model, progress);
  }

  requestAnimationFrame(animationLoop);
}

// DOM HELPERS -----------------------------------------------------------------

export function set_dom_html(elementId, html) {
  if (typeof document === "undefined") return;
  const el = document.getElementById(elementId);
  if (el && el.innerHTML !== html) {
    el.innerHTML = html;
  }
}

export function sync_timeline_bar(cursor, maxIdx, tick, isPlaying) {
  if (typeof document === "undefined") return;
  const slider = document.getElementById("time-slider");
  if (slider) {
    slider.max = String(maxIdx);
    if (document.activeElement !== slider) {
      slider.value = String(cursor);
    }
  }
  const tickLabel = document.getElementById("timeline-tick-label");
  if (tickLabel) {
    tickLabel.textContent = `Beat #${tick} (履歴 ${cursor + 1}/${maxIdx + 1})`;
  }
  const playBtn = document.getElementById("timeline-play-btn");
  if (playBtn) {
    playBtn.textContent = isPlaying ? "⏸ 一時停止" : "▶ 再生";
    playBtn.className = isPlaying ? "tl-btn play active" : "tl-btn play";
  }
}

// PARTICLE SYSTEM -------------------------------------------------------------

export function spawn_burst(gx, gy, colorHex, count) {
  const cx = PAD + gx * CELL + CELL * 0.5;
  const cy = PAD + gy * CELL + CELL * 0.5;
  for (let i = 0; i < count; i++) {
    const angle = Math.random() * Math.PI * 2;
    const speed = 0.7 + Math.random() * 2.8;
    particles.push({
      x: cx,
      y: cy,
      vx: Math.cos(angle) * speed,
      vy: Math.sin(angle) * speed,
      life: 1.0,
      decay: 0.024 + Math.random() * 0.025,
      color: colorHex,
      size: 1.6 + Math.random() * 2.5,
    });
  }
  if (particles.length > 260) {
    particles = particles.slice(particles.length - 260);
  }
}

// 60 FPS CANVAS RENDERING -----------------------------------------------------

export function begin_canvas_frame(
  _tick,
  progress,
  hoverX,
  hoverY,
  hoverToolId,
  solved,
) {
  if (!ctx) return;
  frameProgress = progress;
  frameHoverX = hoverX;
  frameHoverY = hoverY;
  frameHoverTool = hoverToolId;
  frameSolved = solved;

  // Deep cosmic nebula background gradient
  const grad = ctx.createRadialGradient(
    LOGICAL_W * 0.5,
    LOGICAL_H * 0.45,
    30,
    LOGICAL_W * 0.5,
    LOGICAL_H * 0.5,
    LOGICAL_W * 0.75,
  );
  grad.addColorStop(0, solved ? "#1b1838" : "#13172e");
  grad.addColorStop(0.6, "#0c0f1f");
  grad.addColorStop(1, "#070913");
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, LOGICAL_W, LOGICAL_H);

  // Twinkling cosmic starfield
  for (const s of bgStars) {
    const alpha = 0.25 + 0.55 * (0.5 + 0.5 * Math.sin(frameTimeSec * s.speed + s.phase));
    ctx.fillStyle = s.tint;
    ctx.globalAlpha = alpha;
    ctx.beginPath();
    ctx.arc(s.x, s.y, s.r, 0, Math.PI * 2);
    ctx.fill();
  }
  ctx.globalAlpha = 1.0;

  // Grid lines & subtle coordinate axis numbers
  ctx.strokeStyle = "rgba(148, 163, 184, 0.11)";
  ctx.lineWidth = 1;
  for (let x = 0; x <= GRID_W; x++) {
    const px = PAD + x * CELL;
    ctx.beginPath();
    ctx.moveTo(px, PAD);
    ctx.lineTo(px, PAD + GRID_H * CELL);
    ctx.stroke();
  }
  for (let y = 0; y <= GRID_H; y++) {
    const py = PAD + y * CELL;
    ctx.beginPath();
    ctx.moveTo(PAD, py);
    ctx.lineTo(PAD + GRID_W * CELL, py);
    ctx.stroke();
  }

  // Axis labels (0..8, 0..6) for easy coordinate reading
  ctx.fillStyle = "rgba(148, 163, 184, 0.48)";
  ctx.font = "600 11px 'JetBrains Mono', monospace";
  ctx.textAlign = "center";
  ctx.textBaseline = "middle";
  for (let x = 0; x < GRID_W; x++) {
    ctx.fillText(String(x), PAD + x * CELL + CELL * 0.5, PAD * 0.5);
  }
  for (let y = 0; y < GRID_H; y++) {
    ctx.fillText(String(y), PAD * 0.5, PAD + y * CELL + CELL * 0.5);
  }

  // Subtle center dots in each cell
  ctx.fillStyle = "rgba(148, 163, 184, 0.15)";
  for (let x = 0; x < GRID_W; x++) {
    for (let y = 0; y < GRID_H; y++) {
      ctx.beginPath();
      ctx.arc(PAD + x * CELL + CELL * 0.5, PAD + y * CELL + CELL * 0.5, 1.5, 0, Math.PI * 2);
      ctx.fill();
    }
  }

  // Hover highlight box
  if (hoverX >= 0 && hoverY >= 0) {
    const hx = PAD + hoverX * CELL;
    const hy = PAD + hoverY * CELL;
    ctx.fillStyle = "rgba(255, 175, 243, 0.08)";
    ctx.strokeStyle = "rgba(255, 175, 243, 0.55)";
    ctx.lineWidth = 1.5;
    roundRect(ctx, hx + 2, hy + 2, CELL - 4, CELL - 4, 10);
    ctx.fill();
    ctx.stroke();
  }
}

export function draw_tile(
  x,
  y,
  kindTag,
  dirTag,
  colorHex,
  altHex,
  waveTag,
  charge,
  maxCharge,
  locked,
) {
  if (!ctx) return;
  const px = PAD + x * CELL;
  const py = PAD + y * CELL;
  const cx = px + CELL * 0.5;
  const cy = py + CELL * 0.5;

  // Base tile plate
  ctx.save();
  if (locked) {
    ctx.fillStyle = "rgba(30, 41, 59, 0.55)";
    ctx.strokeStyle = "rgba(148, 163, 184, 0.22)";
  } else {
    ctx.fillStyle = "rgba(255, 175, 243, 0.07)";
    ctx.strokeStyle = "rgba(255, 175, 243, 0.34)";
  }
  ctx.lineWidth = 1.2;
  roundRect(ctx, px + 5, py + 5, CELL - 10, CELL - 10, 11);
  ctx.fill();
  ctx.stroke();

  switch (kindTag) {
    case "pulsar":
      drawPulsar(cx, cy, dirTag, colorHex, altHex);
      break;
    case "mirror_slash":
      drawMirror(cx, cy, true);
      break;
    case "mirror_back":
      drawMirror(cx, cy, false);
      break;
    case "splitter":
      drawSplitter(cx, cy);
      break;
    case "color_prism":
      drawColorPrism(cx, cy);
      break;
    case "color_lens":
      drawColorLens(cx, cy);
      break;
    case "harmonic_bell":
      drawHarmonicBell(cx, cy);
      break;
    case "fusion_core":
      drawFusionCore(cx, cy, dirTag);
      break;
    case "phase_delay":
      drawPhaseDelay(cx, cy);
      break;
    case "resonator":
      drawResonator(cx, cy, dirTag === "req", colorHex, waveTag, charge, maxCharge);
      break;
    case "nebula_wall":
      drawNebulaWall(cx, cy);
      break;
  }

  ctx.restore();
}

function dirAngle(dirTag) {
  switch (dirTag) {
    case "East":
      return 0;
    case "South":
      return Math.PI * 0.5;
    case "West":
      return Math.PI;
    case "North":
      return -Math.PI * 0.5;
    default:
      return 0;
  }
}

function drawPulsar(cx, cy, dirTag, colorHex, altHex) {
  const pulseR = 15 + Math.sin(frameTimeSec * 4) * 1.8;
  ctx.save();
  ctx.translate(cx, cy);

  // Outer rotating dashed halo
  ctx.save();
  ctx.rotate(frameTimeSec * 0.8);
  ctx.strokeStyle = colorHex;
  ctx.globalAlpha = 0.55;
  ctx.setLineDash([5, 5]);
  ctx.lineWidth = 1.8;
  ctx.beginPath();
  ctx.arc(0, 0, pulseR + 5, 0, Math.PI * 2);
  ctx.stroke();
  ctx.restore();

  // Directional nozzle arrow
  ctx.save();
  ctx.rotate(dirAngle(dirTag));
  ctx.fillStyle = colorHex;
  ctx.shadowColor = colorHex;
  ctx.shadowBlur = 12;
  ctx.beginPath();
  ctx.moveTo(24, 0);
  ctx.lineTo(13, -7);
  ctx.lineTo(13, 7);
  ctx.closePath();
  ctx.fill();
  ctx.restore();

  // Core orb (split if dual-color pulsar!)
  ctx.shadowColor = colorHex;
  ctx.shadowBlur = 16;
  if (altHex) {
    ctx.fillStyle = colorHex;
    ctx.beginPath();
    ctx.arc(0, 0, 12, -Math.PI * 0.5, Math.PI * 0.5);
    ctx.closePath();
    ctx.fill();

    ctx.fillStyle = altHex;
    ctx.beginPath();
    ctx.arc(0, 0, 12, Math.PI * 0.5, Math.PI * 1.5);
    ctx.closePath();
    ctx.fill();
  } else {
    ctx.fillStyle = colorHex;
    ctx.beginPath();
    ctx.arc(0, 0, 12, 0, Math.PI * 2);
    ctx.fill();
  }

  ctx.fillStyle = "#ffffff";
  ctx.beginPath();
  ctx.arc(0, 0, 4.5, 0, Math.PI * 2);
  ctx.fill();
  ctx.restore();
}

function drawMirror(cx, cy, isSlash) {
  ctx.save();
  ctx.translate(cx, cy);
  ctx.shadowColor = "#7dcfff";
  ctx.shadowBlur = 12;

  const x1 = -18;
  const y1 = isSlash ? 18 : -18;
  const x2 = 18;
  const y2 = isSlash ? -18 : 18;

  // Backing glow bar
  ctx.strokeStyle = "rgba(125, 207, 255, 0.35)";
  ctx.lineWidth = 8;
  ctx.lineCap = "round";
  ctx.beginPath();
  ctx.moveTo(x1, y1);
  ctx.lineTo(x2, y2);
  ctx.stroke();

  // Crisp specular reflector
  ctx.strokeStyle = "#e0f2fe";
  ctx.lineWidth = 3.5;
  ctx.beginPath();
  ctx.moveTo(x1, y1);
  ctx.lineTo(x2, y2);
  ctx.stroke();
  ctx.restore();
}

function drawSplitter(cx, cy) {
  ctx.save();
  ctx.translate(cx, cy);
  ctx.shadowColor = "#ffaff3";
  ctx.shadowBlur = 12;

  // Diamond crystal
  ctx.fillStyle = "rgba(255, 175, 243, 0.22)";
  ctx.strokeStyle = "#ffaff3";
  ctx.lineWidth = 2.2;
  ctx.beginPath();
  ctx.moveTo(0, -18);
  ctx.lineTo(18, 0);
  ctx.lineTo(0, 18);
  ctx.lineTo(-18, 0);
  ctx.closePath();
  ctx.fill();
  ctx.stroke();

  ctx.fillStyle = "#ffffff";
  ctx.font = "700 12px 'JetBrains Mono', monospace";
  ctx.textAlign = "center";
  ctx.textBaseline = "middle";
  ctx.fillText("|>", 0, 1);
  ctx.restore();
}

function drawColorPrism(cx, cy) {
  ctx.save();
  ctx.translate(cx, cy);
  ctx.shadowColor = "#7dcfff";
  ctx.shadowBlur = 14;

  // Dispersive glass triangle
  const g = ctx.createLinearGradient(-18, 16, 18, 16);
  g.addColorStop(0, "rgba(255, 175, 243, 0.35)");
  g.addColorStop(0.5, "rgba(255, 216, 102, 0.35)");
  g.addColorStop(1, "rgba(125, 207, 255, 0.35)");

  ctx.fillStyle = g;
  ctx.lineWidth = 2.4;
  ctx.beginPath();
  ctx.moveTo(0, -19);
  ctx.lineTo(19, 15);
  ctx.lineTo(-19, 15);
  ctx.closePath();
  ctx.fill();

  // Colored edges indicating Left=Pink, Right=Cyan, Top=Gold
  ctx.strokeStyle = "#ffaff3";
  ctx.beginPath();
  ctx.moveTo(0, -19);
  ctx.lineTo(-19, 15);
  ctx.stroke();

  ctx.strokeStyle = "#7dcfff";
  ctx.beginPath();
  ctx.moveTo(0, -19);
  ctx.lineTo(19, 15);
  ctx.stroke();

  ctx.strokeStyle = "#ffd866";
  ctx.beginPath();
  ctx.moveTo(-19, 15);
  ctx.lineTo(19, 15);
  ctx.stroke();

  ctx.fillStyle = "#ffffff";
  ctx.font = "700 9.5px 'JetBrains Mono', monospace";
  ctx.textAlign = "center";
  ctx.textBaseline = "middle";
  ctx.fillText("case", 0, 5);
  ctx.restore();
}

function drawColorLens(cx, cy) {
  ctx.save();
  ctx.translate(cx, cy);
  const colors = ["#ffaff3", "#7dcfff", "#ffd866", "#bb9af7"];
  ctx.save();
  ctx.rotate(frameTimeSec * 0.7);
  for (let i = 0; i < 4; i++) {
    ctx.strokeStyle = colors[i];
    ctx.lineWidth = 4;
    ctx.beginPath();
    ctx.arc(0, 0, 16, i * Math.PI * 0.5 + 0.12, (i + 1) * Math.PI * 0.5 - 0.12);
    ctx.stroke();
  }
  ctx.restore();

  ctx.fillStyle = "rgba(187, 154, 247, 0.2)";
  ctx.beginPath();
  ctx.arc(0, 0, 11, 0, Math.PI * 2);
  ctx.fill();

  ctx.fillStyle = "#ffffff";
  ctx.font = "700 10.5px 'JetBrains Mono', monospace";
  ctx.textAlign = "center";
  ctx.textBaseline = "middle";
  ctx.fillText("fn", 0, 1);
  ctx.restore();
}

function drawHarmonicBell(cx, cy) {
  ctx.save();
  ctx.translate(cx, cy);
  ctx.shadowColor = "#ffd866";
  ctx.shadowBlur = 12;

  const ringR = 16 + Math.sin(frameTimeSec * 5) * 1.2;
  ctx.strokeStyle = "#ffd866";
  ctx.lineWidth = 2.2;
  ctx.beginPath();
  ctx.arc(0, 0, ringR, 0, Math.PI * 2);
  ctx.stroke();

  ctx.fillStyle = "rgba(255, 216, 102, 0.2)";
  ctx.beginPath();
  ctx.arc(0, 0, 12, 0, Math.PI * 2);
  ctx.fill();

  ctx.fillStyle = "#ffd866";
  ctx.font = "700 16px sans-serif";
  ctx.textAlign = "center";
  ctx.textBaseline = "middle";
  ctx.fillText("♪", 0, 1);
  ctx.restore();
}

function drawFusionCore(cx, cy, outDir) {
  ctx.save();
  ctx.translate(cx, cy);
  ctx.shadowColor = "#ffd866";
  ctx.shadowBlur = 14;

  // Hexagon reactor
  ctx.fillStyle = "rgba(255, 216, 102, 0.16)";
  ctx.strokeStyle = "#ffd866";
  ctx.lineWidth = 2.2;
  ctx.beginPath();
  for (let i = 0; i < 6; i++) {
    const a = (i * Math.PI) / 3;
    const vx = Math.cos(a) * 17;
    const vy = Math.sin(a) * 17;
    if (i === 0) ctx.moveTo(vx, vy);
    else ctx.lineTo(vx, vy);
  }
  ctx.closePath();
  ctx.fill();
  ctx.stroke();

  // Explicit output arrow
  ctx.save();
  ctx.rotate(dirAngle(outDir));
  ctx.fillStyle = "#ffaff3";
  ctx.beginPath();
  ctx.moveTo(25, 0);
  ctx.lineTo(15, -6.5);
  ctx.lineTo(15, 6.5);
  ctx.closePath();
  ctx.fill();
  ctx.restore();

  ctx.fillStyle = "#fff7ed";
  ctx.font = "700 14px 'JetBrains Mono', monospace";
  ctx.textAlign = "center";
  ctx.textBaseline = "middle";
  ctx.fillText("⊕", 0, 1);
  ctx.restore();
}

function drawPhaseDelay(cx, cy) {
  ctx.save();
  ctx.translate(cx, cy);

  ctx.save();
  ctx.rotate(-frameTimeSec * 1.4);
  ctx.strokeStyle = "#7dcfff";
  ctx.lineWidth = 2.2;
  ctx.setLineDash([6, 4]);
  ctx.beginPath();
  ctx.arc(0, 0, 16, 0, Math.PI * 2);
  ctx.stroke();
  ctx.restore();

  ctx.fillStyle = "#bae6fd";
  ctx.font = "700 11px 'JetBrains Mono', monospace";
  ctx.textAlign = "center";
  ctx.textBaseline = "middle";
  ctx.fillText("+1", 0, 1);
  ctx.restore();
}

function drawResonator(cx, cy, hasReqColor, colorHex, waveTag, charge, maxCharge) {
  ctx.save();
  ctx.translate(cx, cy);
  const isFull = maxCharge > 0 && charge >= maxCharge;

  if (isFull) {
    ctx.save();
    ctx.rotate(frameTimeSec * 1.1);
    ctx.strokeStyle = colorHex;
    ctx.globalAlpha = 0.65;
    ctx.setLineDash([8, 6]);
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.arc(0, -2, 24, 0, Math.PI * 2);
    ctx.stroke();
    ctx.restore();
  }

  // 3 segmented charge arcs around the star
  if (maxCharge > 0) {
    for (let i = 0; i < maxCharge; i++) {
      const startA = -Math.PI * 0.5 + i * ((Math.PI * 2) / maxCharge) + 0.14;
      const endA = -Math.PI * 0.5 + (i + 1) * ((Math.PI * 2) / maxCharge) - 0.14;
      ctx.strokeStyle = i < charge ? colorHex : "rgba(148, 163, 184, 0.25)";
      ctx.lineWidth = i < charge ? 3.4 : 2;
      ctx.beginPath();
      ctx.arc(0, -2, 19, startA, endA);
      ctx.stroke();
    }
  }

  // 5-pointed Lucy Starfish (`★`)
  ctx.shadowColor = colorHex;
  ctx.shadowBlur = isFull ? 20 : 10;
  ctx.fillStyle = isFull ? colorHex : hasReqColor ? colorHex : "#fde68a";
  ctx.globalAlpha = isFull ? 1.0 : 0.85;
  drawStarShape(ctx, 0, -2, 5, 13, 6);
  ctx.fill();
  ctx.globalAlpha = 1.0;

  // Mini requirement badge underneath star so requirements are clear on board!
  if (hasReqColor || waveTag) {
    const waveSym =
      waveTag === "Triangle"
        ? "△"
        : waveTag === "Bell"
          ? "♪"
          : waveTag === "Chord"
            ? "❖"
            : waveTag === "Sine"
              ? "∿"
              : "";
    const label = waveSym ? `● ${waveSym}` : "●";
    ctx.fillStyle = "rgba(15, 23, 42, 0.88)";
    roundRect(ctx, -18, 14, 36, 13, 6);
    ctx.fill();
    ctx.fillStyle = colorHex;
    ctx.font = "700 9.5px 'JetBrains Mono', sans-serif";
    ctx.textAlign = "center";
    ctx.textBaseline = "middle";
    ctx.fillText(label, 0, 20.5);
  }

  ctx.restore();
}

function drawNebulaWall(cx, cy) {
  ctx.save();
  ctx.translate(cx, cy);
  const g = ctx.createRadialGradient(-4, -4, 2, 0, 0, 22);
  g.addColorStop(0, "rgba(129, 140, 248, 0.45)");
  g.addColorStop(1, "rgba(49, 46, 129, 0.65)");
  ctx.fillStyle = g;
  ctx.strokeStyle = "rgba(165, 180, 252, 0.45)";
  ctx.lineWidth = 1.6;

  ctx.beginPath();
  ctx.moveTo(-12, -17);
  ctx.lineTo(10, -19);
  ctx.lineTo(20, -3);
  ctx.lineTo(13, 17);
  ctx.lineTo(-11, 18);
  ctx.lineTo(-20, 2);
  ctx.closePath();
  ctx.fill();
  ctx.stroke();

  // Inner crystal facet lines
  ctx.strokeStyle = "rgba(199, 210, 254, 0.25)";
  ctx.beginPath();
  ctx.moveTo(-12, -17);
  ctx.lineTo(2, 2);
  ctx.lineTo(20, -3);
  ctx.moveTo(2, 2);
  ctx.lineTo(-11, 18);
  ctx.stroke();
  ctx.restore();
}

export function draw_pulse(
  prevX,
  prevY,
  x,
  y,
  _dirTag,
  colorHex,
  waveTag,
  _holding,
  absorbed,
) {
  if (!ctx) return;

  const x1 = PAD + prevX * CELL + CELL * 0.5;
  const y1 = PAD + prevY * CELL + CELL * 0.5;
  const x2 = PAD + x * CELL + CELL * 0.5;
  const y2 = PAD + y * CELL + CELL * 0.5;

  let px, py;
  let isOrbit = prevX === x && prevY === y;

  if (isOrbit) {
    // 360-degree smooth orbital loop inside PhaseDelay or FusionCore!
    const angle = frameProgress * Math.PI * 2 - Math.PI * 0.5;
    px = x2 + Math.cos(angle) * 14;
    py = y2 + Math.sin(angle) * 14;
  } else {
    px = x1 + (x2 - x1) * frameProgress;
    py = y1 + (y2 - y1) * frameProgress;
  }

  ctx.save();

  // Absorbed impact fade & bloom near end of tick
  let alpha = 1.0;
  if (absorbed && frameProgress > 0.72) {
    alpha = Math.max(0.0, 1.0 - (frameProgress - 0.72) / 0.28);
    const ringR = 8 + ((frameProgress - 0.72) / 0.28) * 18;
    ctx.strokeStyle = colorHex;
    ctx.globalAlpha = alpha * 0.8;
    ctx.lineWidth = 2.2;
    ctx.beginPath();
    ctx.arc(x2, y2, ringR, 0, Math.PI * 2);
    ctx.stroke();
  }

  ctx.globalAlpha = alpha;

  // Laser comet trail
  if (!isOrbit) {
    const tailX = px - (x2 - x1) * 0.48;
    const tailY = py - (y2 - y1) * 0.48;
    const tailGrad = ctx.createLinearGradient(tailX, tailY, px, py);
    tailGrad.addColorStop(0, "rgba(255, 255, 255, 0)");
    tailGrad.addColorStop(1, colorHex);
    ctx.strokeStyle = tailGrad;
    ctx.lineWidth = waveTag === "Chord" ? 7.5 : 4.8;
    ctx.lineCap = "round";
    ctx.beginPath();
    ctx.moveTo(tailX, tailY);
    ctx.lineTo(px, py);
    ctx.stroke();
  }

  // Waveform outer harmonic aura
  ctx.shadowColor = colorHex;
  ctx.shadowBlur = 16;
  ctx.fillStyle = colorHex;
  ctx.strokeStyle = colorHex;

  if (waveTag === "Chord") {
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.arc(px, py, 11, 0, Math.PI * 2);
    ctx.stroke();
  } else if (waveTag === "Triangle") {
    ctx.lineWidth = 1.8;
    ctx.beginPath();
    ctx.moveTo(px, py - 10);
    ctx.lineTo(px + 9, py + 7);
    ctx.lineTo(px - 9, py + 7);
    ctx.closePath();
    ctx.stroke();
  } else if (waveTag === "Bell") {
    drawStarShape(ctx, px, py, 4, 11, 4);
    ctx.fill();
  }

  // Glowing colored orb + pure white starlight heart
  ctx.beginPath();
  ctx.arc(px, py, waveTag === "Chord" ? 7.2 : 5.6, 0, Math.PI * 2);
  ctx.fill();

  ctx.fillStyle = "#ffffff";
  ctx.beginPath();
  ctx.arc(px, py, 2.8, 0, Math.PI * 2);
  ctx.fill();

  ctx.restore();
}

export function end_canvas_frame() {
  if (!ctx) return;

  // Update & draw sparkle particles
  ctx.save();
  for (let i = particles.length - 1; i >= 0; i--) {
    const p = particles[i];
    p.x += p.vx;
    p.y += p.vy;
    p.vx *= 0.96;
    p.vy *= 0.96;
    p.life -= p.decay;
    if (p.life <= 0) {
      particles.splice(i, 1);
      continue;
    }
    ctx.globalAlpha = p.life;
    ctx.fillStyle = p.color;
    ctx.shadowColor = p.color;
    ctx.shadowBlur = 8;
    ctx.beginPath();
    ctx.arc(p.x, p.y, p.size * p.life, 0, Math.PI * 2);
    ctx.fill();
  }
  ctx.restore();

  // Coordinate tooltip badge on hovered cell
  if (frameHoverX >= 0 && frameHoverY >= 0) {
    const hx = PAD + frameHoverX * CELL;
    const hy = PAD + frameHoverY * CELL;
    ctx.save();
    ctx.fillStyle = "rgba(15, 23, 42, 0.85)";
    roundRect(ctx, hx + 6, hy + 6, 36, 16, 5);
    ctx.fill();
    ctx.fillStyle = "#ffaff3";
    ctx.font = "600 10px 'JetBrains Mono', monospace";
    ctx.textAlign = "center";
    ctx.textBaseline = "middle";
    ctx.fillText(`${frameHoverX},${frameHoverY}`, hx + 24, hy + 14);
    ctx.restore();
  }
}

function drawStarShape(c, x, y, points, outerR, innerR) {
  c.beginPath();
  for (let i = 0; i < points * 2; i++) {
    const r = i % 2 === 0 ? outerR : innerR;
    const a = (i * Math.PI) / points - Math.PI * 0.5;
    const sx = x + Math.cos(a) * r;
    const sy = y + Math.sin(a) * r;
    if (i === 0) c.moveTo(sx, sy);
    else c.lineTo(sx, sy);
  }
  c.closePath();
}

function roundRect(c, x, y, w, h, r) {
  c.beginPath();
  c.moveTo(x + r, y);
  c.arcTo(x + w, y, x + w, y + h, r);
  c.arcTo(x + w, y + h, x, y + h, r);
  c.arcTo(x, y + h, x, y, r);
  c.arcTo(x, y, x + w, y, r);
  c.closePath();
}

// WEB AUDIO POLYPHONIC COSMIC SYNTHESIZER -------------------------------------

function unlockAudio() {
  if (typeof window === "undefined") return;
  const AC = window.AudioContext || window.webkitAudioContext;
  if (!AC) return;

  if (!audioCtx) {
    audioCtx = new AC();
    const comp = audioCtx.createDynamicsCompressor();
    comp.threshold.value = -16;
    comp.ratio.value = 4;
    comp.connect(audioCtx.destination);

    masterGain = audioCtx.createGain();
    masterGain.gain.value = 0.26;
    masterGain.connect(comp);

    // Stereo Cosmic Space Delay Echo
    const delay = audioCtx.createDelay(1.0);
    delay.delayTime.value = 0.27;
    const fb = audioCtx.createGain();
    fb.gain.value = 0.3;
    const lp = audioCtx.createBiquadFilter();
    lp.type = "lowpass";
    lp.frequency.value = 1900;

    delay.connect(lp);
    lp.connect(fb);
    fb.connect(delay);
    lp.connect(masterGain);

    delaySend = audioCtx.createGain();
    delaySend.gain.value = 0.35;
    delaySend.connect(delay);
  }

  if (audioCtx.state === "suspended") {
    audioCtx.resume();
  }
}

export function play_synth_sound(kindTag, waveTag, pitch, panX, _colorHex) {
  if (!audioCtx || audioCtx.state !== "running") return;

  const now = audioCtx.currentTime;
  const baseFreq = LYDIAN_FREQS[((pitch % 12) + 12) % 12] || 261.63;
  const panVal = Math.max(-0.75, Math.min(0.75, (panX - 4) / 4.5));

  if (kindTag === "victory") {
    // Sparkling ascending Lydian constellation arpeggio!
    const arp = [523.25, 587.33, 659.25, 739.99, 783.99, 987.77, 1046.5];
    arp.forEach((freq, idx) => {
      triggerVoice(freq, "Bell", 0.22, 0.55, now + idx * 0.075, 0);
    });
    return;
  }

  if (kindTag === "fizzle") {
    triggerVoice(baseFreq * 0.5, "Sine", 0.06, 0.1, now, panVal);
    return;
  }

  const vol =
    kindTag === "resonate"
      ? 0.24
      : kindTag === "fuse"
        ? 0.25
        : kindTag === "emit"
          ? 0.08
          : 0.13;
  const dur =
    kindTag === "resonate" || kindTag === "fuse"
      ? 0.65
      : kindTag === "emit"
        ? 0.16
        : 0.28;

  triggerVoice(baseFreq, waveTag, vol, dur, now, panVal);
}

function triggerVoice(freq, waveTag, peakGain, duration, startTime, panVal) {
  if (!audioCtx) return;

  const panner = audioCtx.createStereoPanner
    ? audioCtx.createStereoPanner()
    : null;
  const env = audioCtx.createGain();
  env.gain.setValueAtTime(0.0001, startTime);
  env.gain.linearRampToValueAtTime(peakGain, startTime + 0.014);
  env.gain.exponentialRampToValueAtTime(0.0008, startTime + duration);

  if (panner) {
    panner.pan.setValueAtTime(panVal, startTime);
    env.connect(panner);
    panner.connect(masterGain);
    panner.connect(delaySend);
  } else {
    env.connect(masterGain);
    env.connect(delaySend);
  }

  if (waveTag === "Chord") {
    // Lush 3-voice major triad
    const ratios = [1.0, 1.25, 1.5];
    ratios.forEach((r) => {
      const osc = audioCtx.createOscillator();
      osc.type = "triangle";
      osc.frequency.setValueAtTime(freq * r, startTime);
      const subG = audioCtx.createGain();
      subG.gain.value = 0.42;
      osc.connect(subG);
      subG.connect(env);
      osc.start(startTime);
      osc.stop(startTime + duration + 0.04);
    });
  } else if (waveTag === "Bell") {
    // 2-Operator FM Celestial Bell
    const carrier = audioCtx.createOscillator();
    const mod = audioCtx.createOscillator();
    const modGain = audioCtx.createGain();
    carrier.type = "sine";
    mod.type = "sine";
    carrier.frequency.setValueAtTime(freq, startTime);
    mod.frequency.setValueAtTime(freq * 2.0, startTime);
    modGain.gain.setValueAtTime(freq * 1.4, startTime);
    modGain.gain.exponentialRampToValueAtTime(1.0, startTime + duration * 0.8);

    mod.connect(modGain);
    modGain.connect(carrier.frequency);
    carrier.connect(env);

    mod.start(startTime);
    carrier.start(startTime);
    mod.stop(startTime + duration + 0.04);
    carrier.stop(startTime + duration + 0.04);
  } else {
    const osc = audioCtx.createOscillator();
    osc.type = waveTag === "Triangle" ? "triangle" : "sine";
    osc.frequency.setValueAtTime(freq, startTime);
    osc.connect(env);
    osc.start(startTime);
    osc.stop(startTime + duration + 0.04);
  }
}

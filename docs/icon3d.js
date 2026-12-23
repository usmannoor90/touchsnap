// The TouchSnap icon in 3D for the website hero: drag to turn it, click (or Enter) to tap.
// When idle it shows TouchSnap's moves in turn: a tap, a double tap, and a tap-tap-drag
// that drops the instant the finger lifts. Loaded only where WebGL works (see index.html);
// the still logo stays otherwise. Same design as scripts/make-icon.swift.
import * as THREE from './vendor/three.module.min.js';
import { RoomEnvironment } from './vendor/RoomEnvironment.js';

export default function mountIcon3D(canvas) {
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true });
  renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
  renderer.shadowMap.enabled = true; renderer.shadowMap.type = THREE.PCFShadowMap; // PCF honours shadow.radius, so shadows can be soft
  renderer.toneMapping = THREE.ACESFilmicToneMapping; renderer.toneMappingExposure = 1.05;

  const scene = new THREE.Scene();
  scene.environment = new THREE.PMREMGenerator(renderer).fromScene(new RoomEnvironment(), 0.04).texture;
  const camera = new THREE.PerspectiveCamera(28, 1, 0.1, 50);
  camera.position.set(0, 0.35, 7.4); camera.lookAt(0, 0, 0);

  const key = new THREE.DirectionalLight(0xffffff, 2.2);
  key.position.set(-2.5, 4, 5); key.castShadow = true;
  key.shadow.mapSize.set(2048, 2048); key.shadow.radius = 9; key.shadow.bias = -0.0005;
  Object.assign(key.shadow.camera, { left: -2, right: 2, top: 2, bottom: -2, near: 1, far: 15 });
  scene.add(key, new THREE.AmbientLight(0xffffff, 0.25));

  function roundedRect(w, h, r) {
    const s = new THREE.Shape(), x = -w / 2, y = -h / 2;
    s.moveTo(x + r, y); s.lineTo(x + w - r, y); s.quadraticCurveTo(x + w, y, x + w, y + r);
    s.lineTo(x + w, y + h - r); s.quadraticCurveTo(x + w, y + h, x + w - r, y + h);
    s.lineTo(x + r, y + h); s.quadraticCurveTo(x, y + h, x, y + h - r);
    s.lineTo(x, y + r); s.quadraticCurveTo(x, y, x + r, y); return s;
  }
  const icon = new THREE.Group(); scene.add(icon);

  // Body: a thick, bevelled, clear-coated green slab (the macOS squircle).
  const BODY_D = 0.34, BEV = 0.09;
  const bodyGeo = new THREE.ExtrudeGeometry(roundedRect(2.2, 2.2, 0.52), { depth: BODY_D, bevelEnabled: true, bevelThickness: BEV, bevelSize: BEV, bevelSegments: 8, curveSegments: 32 });
  bodyGeo.translate(0, 0, -BODY_D);
  const body = new THREE.Mesh(bodyGeo, new THREE.MeshPhysicalMaterial({ color: 0x0a5439, roughness: 0.3, metalness: 0, clearcoat: 1, clearcoatRoughness: 0.12 }));
  body.receiveShadow = true; icon.add(body);
  const FACE = BEV;

  // Trackpad: a raised cream slab, frosted glass, tilted slightly back.
  const pad = new THREE.Group(); pad.position.set(0, -0.06, FACE); pad.rotation.x = -0.12; icon.add(pad);
  const padGeo = new THREE.ExtrudeGeometry(roundedRect(1.56, 1.08, 0.16), { depth: 0.06, bevelEnabled: true, bevelThickness: 0.03, bevelSize: 0.03, bevelSegments: 5, curveSegments: 16 });
  const padMesh = new THREE.Mesh(padGeo, new THREE.MeshPhysicalMaterial({ color: 0xe4d6b2, roughness: 0.3, clearcoat: 1, clearcoatRoughness: 0.08, sheen: 0.4, sheenColor: 0xffffff }));
  padMesh.castShadow = padMesh.receiveShadow = true; pad.add(padMesh);
  const PAD_TOP = 0.09, contact = new THREE.Vector3(0, 0.02, PAD_TOP);

  // Click rays: three short strokes fanning up from the fingertip.
  const markMat = new THREE.MeshPhysicalMaterial({ color: 0x06291c, roughness: 0.4, clearcoat: 0.6 });
  const marks = [];
  for (const deg of [45, 90, 135]) {
    const a = deg * Math.PI / 180, out = new THREE.Vector3(Math.cos(a), Math.sin(a), 0);
    const m = new THREE.Mesh(new THREE.CapsuleGeometry(0.032, 0.13, 8, 16), markMat);
    m.rotation.z = a - Math.PI / 2; m.position.copy(contact).addScaledVector(out, 0.17); m.position.z += 0.05; m.castShadow = true; pad.add(m);
    marks.push({ m, base: m.position.clone(), out });
  }
  // Pointer: a white pointing-hand cursor with a dark rim, floating above the pad, fingertip over the press point.
  // Drawn on a 20x24 grid (y down); the index fingertip at (7.5, 1) is the hotspot.
  const S = 0.033, P = (x, y) => [(x - 7.5) * S, -(y - 1) * S];
  const handShape = new THREE.Shape(); handShape.moveTo(...P(6, 2.5));
  for (const [k, a, b] of [['q', [6, 1], [7.5, 1]], ['q', [9, 1], [9, 2.5]], ['l', [9, 10]], ['q', [10.2, 9.2], [11.3, 10]], ['q', [12.6, 9.3], [13.8, 10.3]],
    ['q', [15.2, 9.8], [16.2, 11]], ['q', [17.2, 11.6], [17, 13]], ['l', [16.8, 17]], ['q', [16.5, 21], [12.5, 21]], ['l', [8.5, 21]],
    ['q', [6, 21], [4.8, 19]], ['l', [2.4, 15.2]], ['q', [1.6, 13.6], [3, 13.2]], ['q', [4.2, 13], [5.2, 14.4]], ['l', [6, 15.4]], ['l', [6, 2.5]]])
    k === 'q' ? handShape.quadraticCurveTo(...P(...a), ...P(...b)) : handShape.lineTo(...P(...a));
  const handGeo = o => new THREE.ExtrudeGeometry(handShape, { depth: 0.05, bevelEnabled: true, bevelThickness: o, bevelSize: o, bevelSegments: 6, curveSegments: 24 });
  const pointer = new THREE.Group(); pointer.position.set(contact.x, contact.y, contact.z + 0.3); pad.add(pointer);
  const face = new THREE.Mesh(handGeo(0.012), new THREE.MeshPhysicalMaterial({ color: 0xffffff, roughness: 0.2, clearcoat: 1 }));
  const rim = new THREE.Mesh(handGeo(0.028), new THREE.MeshPhysicalMaterial({ color: 0x06291c, roughness: 0.35, clearcoat: 0.5 }));
  face.position.z = 0.022; face.castShadow = rim.castShadow = true; pointer.add(rim, face);
  // knuckle creases between the folded fingers
  for (const x of [11.3, 13.8]) {
    const c = new THREE.Mesh(new THREE.CapsuleGeometry(0.006, 0.08, 4, 8), rim.material);
    const [cx, cy] = P(x, 12.2); c.position.set(cx, cy, 0.1); pointer.add(c);
  }
  const POINTER_Z = pointer.position.z;

  // Click glow: a soft disc and a light that flash where the pad is pressed.
  const glow = new THREE.Mesh(new THREE.CircleGeometry(0.26, 48), new THREE.MeshBasicMaterial({ color: 0xfff6dc, transparent: true, opacity: 0, blending: THREE.AdditiveBlending, depthWrite: false }));
  glow.position.set(contact.x, contact.y, contact.z + 0.006); pad.add(glow);
  const flash = new THREE.PointLight(0xfff1cc, 0, 2.5); flash.position.set(contact.x, contact.y, contact.z + 0.35); pad.add(flash);
  // Tap ripples: two thin rings that spread across the pad from the fingertip and fade, so each tap is visible.
  const ripples = [0, 0.12].map(delay => {
    const r = new THREE.Mesh(new THREE.RingGeometry(0.07, 0.085, 72), new THREE.MeshBasicMaterial({ color: 0x06291c, transparent: true, opacity: 0, depthWrite: false }));
    r.position.set(contact.x, contact.y, contact.z + 0.004); pad.add(r); return { r, delay };
  });

  function resize() { const s = canvas.clientWidth; renderer.setSize(s, s, false); camera.aspect = 1; camera.updateProjectionMatrix(); }
  new ResizeObserver(resize).observe(canvas); resize();

  // Interaction: drag to turn (clamped), spring back, gentle idle sway; click or Enter taps.
  const MAX = 0.75, still = matchMedia('(prefers-reduced-motion: reduce)');
  let rx = 0, ry = 0, vx = 0, vy = 0, drag = null, moved = 0, lastUser = -1e9, lastTap = 0;
  const clamp = v => Math.max(-MAX, Math.min(MAX, v));
  canvas.addEventListener('pointerdown', e => { drag = { x: e.clientX, y: e.clientY, rx, ry }; moved = 0; canvas.setPointerCapture(e.pointerId); });
  canvas.addEventListener('pointermove', e => {
    if (!drag) return; const dx = e.clientX - drag.x, dy = e.clientY - drag.y; moved = Math.max(moved, Math.hypot(dx, dy));
    rx = clamp(drag.rx + dy * 0.008); ry = clamp(drag.ry + dx * 0.008); lastUser = performance.now();
  });
  canvas.addEventListener('pointerup', () => { if (drag && moved < 6) tap(); drag = null; lastUser = performance.now(); });
  canvas.addEventListener('pointercancel', () => { drag = null; });
  canvas.addEventListener('keydown', e => {
    const k = { ArrowLeft: [0, -0.2], ArrowRight: [0, 0.2], ArrowUp: [-0.2, 0], ArrowDown: [0.2, 0] }[e.key];
    if (k) { rx = clamp(rx + k[0]); ry = clamp(ry + k[1]); lastUser = performance.now(); e.preventDefault(); }
    if (e.key === 'Enter' || e.key === ' ') { tap(); e.preventDefault(); }
  });
  // Each click is a start time; a user's quick second click plays as a double tap on its own.
  let clicks = [], dragT = -1, demo = 0;
  function tap() { if (still.matches) return; const n = performance.now(); clicks.push(n); lastTap = n; vx -= 0.025; } // small nod on each click
  // Idle demo cycles TouchSnap's three moves: single tap, double tap, tap-tap-drag (drops the instant the finger lifts).
  const DEMO = [n => [n], n => [n, n + 220], n => { dragT = n + 260; return [n]; }];

  const ease = t => 1 - Math.pow(1 - t, 3), io = t => t < 0.5 ? 4 * t * t * t : 1 - Math.pow(2 - 2 * t, 3) / 2;
  // One click at t seconds: the pad snaps down in 0.08 s, then springs back with a damped wobble,
  // light flashes at the press point, the rays fly out and ripples spread.
  const PRESS = 0.025; // how far the pad sinks on a click: shallow, so the cream pad never dives into the green body
  function click(t) {
    if (t < 0 || t >= 0.9) return null;
    if (t < 0.08) return { depth: PRESS * ease(t / 0.08), burst: 0, shine: 0, ripple: -1 };
    const u = t - 0.08, d = Math.exp(-7 * u);
    return { depth: PRESS * d * Math.cos(17 * u), burst: Math.sin(Math.min(1, u / 0.55) * Math.PI), shine: d, ripple: u };
  }
  let onScreen = true;
  new IntersectionObserver(([e]) => { onScreen = e.isIntersecting; renderer.setAnimationLoop(onScreen ? frame : null); }).observe(canvas);
  function frame(now) {
    if (!drag) {
      const idle = now - lastUser > 1500 && !still.matches;
      const tx = idle ? Math.sin(now / 1700) * 0.12 - 0.05 : -0.05, ty = idle ? Math.sin(now / 2400) * 0.25 : 0;
      vx = (vx + (tx - rx) * 0.05) * 0.86; vy = (vy + (ty - ry) * 0.05) * 0.86; rx += vx; ry += vy;
    }
    icon.rotation.set(rx, ry, 0);
    let depth = 0, burst = 0, shine = 0, ripple = -1, dx = 0, hold = 0;
    const add = p => { if (!p) return; depth = Math.max(depth, p.depth); burst = Math.max(burst, p.burst); shine = Math.max(shine, p.shine); if (p.ripple >= 0) ripple = p.ripple; };
    clicks = clicks.filter(c => now - c < 900);
    for (const c of clicks) add(click((now - c) / 1000));
    if (dragT >= 0) { const t = (now - dragT) / 1000;
      if (t > 2.6) dragT = -1;
      else if (t >= 0) {
        if (t < 1.2) { hold = ease(Math.min(1, t / 0.08)); depth = Math.max(depth, 0.6 * PRESS * hold); shine = Math.max(shine, 0.45); } // second tap stays down: dragging (pad only half-pressed so its edge stays above the body)
        else add(click(t - 1.2 + 0.08)), hold = 0; // lift: the pad springs back and the drop bursts right away
        dx = t < 0.2 ? 0 : t < 0.95 ? 0.35 * io((t - 0.2) / 0.75) : t < 1.95 ? 0.35 : 0.35 * (1 - io(Math.min(1, (t - 1.95) / 0.6)));
      } }
    if (!clicks.length && dragT < 0 && !drag && !still.matches && now - lastUser > 2500 && now - lastTap > 1800) {
      clicks.push(...DEMO[demo++ % 3](now)); lastTap = now; vx -= 0.025; }
    pad.position.z = FACE - depth;
    pointer.position.set(contact.x + dx, contact.y, POINTER_Z - 0.23 * Math.max(depth / PRESS, hold)); // pointer dips onto the pad with the click
    glow.position.x = flash.position.x = contact.x + dx;
    for (const { m, base, out } of marks) { m.position.copy(base).addScaledVector(out, 0.2 * burst); m.position.x += dx; m.scale.setScalar(1 + 0.25 * burst); } // rays fly out and come back
    for (const { r, delay } of ripples) { const v = ripple < 0 ? -1 : (ripple - delay) / 0.6; r.position.x = contact.x + dx;
      r.material.opacity = v >= 0 && v < 1 ? 0.55 * (1 - v) : 0; r.scale.setScalar(1 + 6 * Math.max(0, v)); }
    glow.material.opacity = 0.85 * shine; flash.intensity = 5 * shine;
    renderer.render(scene, camera);
  }
  renderer.setAnimationLoop(frame);
}

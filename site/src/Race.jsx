import { useEffect, useRef } from 'react';
import { Wait } from './Data.jsx';
import { Folder, Photo, Pointer, Wallpaper } from './draw.jsx';

// The same drag on two desktops. Places are in percent of a desktop, so both stay in step at any size.
const HOME = { x: 24, y: 62 }, FOLDER = { x: 76, y: 42 }, WAIT = 500; // macOS lets go about half a second after the finger
const ease = t => 1 - Math.pow(1 - t, 3), inout = t => t * t * (3 - 2 * t);

function run(root) {
  const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const desks = [...root.querySelectorAll('.desk')].map((el, i) => ({ el, mac: i === 0, file: el.querySelector('.file'), folder: el.querySelector('.folder'), cursor: el.querySelector('.cursor'), said: el.parentNode.querySelector('.said'), bar: el.parentNode.querySelector('.bar i'), x: HOME.x, y: HOME.y, state: 'home', at: 0 }));
  let hand = { ...HOME, down: false, dx: 0, dy: 0, up: 0 }, user = -1e9, demo = 0, frame = 0;
  const near = d => Math.abs(d.x - FOLDER.x) < 13 && Math.abs(d.y - FOLDER.y) < 24;
  const pick = () => { hand.down = true; for (const d of desks) Object.assign(d, { x: HOME.x, y: HOME.y, state: 'held', hit: false }); };
  const lift = now => { hand.down = false; hand.up = now; for (const d of desks) if (d.state === 'held') { d.state = d.mac ? 'lag' : 'drop'; d.at = now; if (!d.mac) land(d); } };
  const land = d => { d.hit = near(d); if (d.hit && !still) { const r = document.createElement('i'); r.className = 'ripple'; r.onanimationend = () => r.remove(); d.el.append(r); } };
  // Played by itself: reach, carry, lift over the folder, and keep moving, as people do.
  const SCRIPT = [[0, 40, 84], [700, HOME.x, HOME.y], [950, HOME.x, HOME.y, 'pick'], [1950, FOLDER.x, FOLDER.y, 'lift'], [2450, 58, 78], [4600, 40, 84]];

  const tick = now => {
    frame = requestAnimationFrame(tick);
    if (now - user > 5000 && !still && !hand.byUser) {
      if (!demo) { demo = now; for (const d of desks) Object.assign(d, { x: HOME.x, y: HOME.y, state: 'home' }); }
      const t = now - demo, i = SCRIPT.findLastIndex(s => s[0] <= t), a = SCRIPT[i], b = SCRIPT[i + 1];
      if (!b) demo = 0; else {
        const k = inout((t - a[0]) / (b[0] - a[0])); hand.x = a[1] + (b[1] - a[1]) * k; hand.y = a[2] + (b[2] - a[2]) * k; hand.dx = hand.dy = 0;
        if (a[3] === 'pick' && !hand.down) pick(); if (a[3] === 'lift' && hand.down) lift(now);
      }
    }
    for (const d of desks) {
      const since = now - d.at;
      if (d.state === 'held' || d.state === 'lag') { d.x = hand.x - hand.dx; d.y = hand.y - hand.dy; }
      if (d.state === 'lag' && since >= WAIT) { d.state = 'drop'; d.at = now; land(d); }
      if (d.state === 'drop' && now - d.at > 2100) { d.state = 'back'; d.at = now; d.from = [d.hit ? HOME.x : d.x, d.hit ? HOME.y : d.y]; }
      if (d.state === 'back') { const k = ease(Math.min(1, (now - d.at) / 450)); d.x = d.from[0] + (HOME.x - d.from[0]) * k; d.y = d.from[1] + (HOME.y - d.from[1]) * k; if (k === 1) d.state = 'home'; }
      const inside = d.state === 'drop' && d.hit, k = inside ? Math.min(1, (now - d.at) / 200) : d.state === 'back' && d.hit ? 1 - Math.min(1, (now - d.at) / 450) : 0, w = d.el.clientWidth / 100, h = d.el.clientHeight / 100, held = d.state === 'held' || d.state === 'lag';
      d.file.style.transform = `translate3d(${d.x * w}px,${d.y * h}px,0) translate(-50%,-50%) scale(${(held ? 1.08 : 1) * (1 - 0.7 * k)}) rotate(${held ? -3 : 0}deg)`; d.file.style.opacity = 1 - k;
      d.file.classList.toggle('lag', d.state === 'lag'); d.file.classList.toggle('over', held && near(d)); d.folder.classList.toggle('hot', held && near(d)); d.folder.classList.toggle('got', inside && now - d.at < 260);
      d.cursor.style.transform = `translate3d(${hand.x * w}px,${hand.y * h}px,0)`; d.cursor.style.opacity = hand.off ? 0 : 1;
      const late = d.mac ? d.state === 'lag' ? since / WAIT : d.state === 'drop' ? 1 : 0 : 0; d.bar.style.transform = `scaleX(${late})`;
      const say = d.state === 'held' ? 'Dragging' : d.state === 'lag' ? 'You let go. It is still holding on' : d.state === 'drop' ? d.mac ? d.hit ? 'Dropped about half a second later' : 'Dropped about half a second later, in the wrong place' : d.hit ? 'Dropped as you let go' : 'Dropped as you let go. Aim for the folder' : 'Drag the photo into Trip';
      if (d.words !== say) { d.words = d.said.textContent = say; d.said.dataset.tone = d.state === 'lag' || (d.mac && d.state === 'drop') ? 'late' : d.state === 'drop' && d.hit ? 'good' : ''; }
    }
  };
  // Both hands do what yours does, whichever side you use.
  const spot = (e, el) => { const r = el.getBoundingClientRect(); return [(e.clientX - r.left) / r.width * 100, (e.clientY - r.top) / r.height * 100]; };
  const off = [];
  for (const d of desks) {
    const on = (name, f) => { d.el.addEventListener(name, f); off.push(() => d.el.removeEventListener(name, f)); };
    const mine = () => { user = performance.now(); if (demo) { demo = 0; hand.down = false; for (const q of desks) if (q.state !== 'home') Object.assign(q, { state: 'back', at: user, from: [q.x, q.y], hit: false }); } };
    on('pointermove', e => { if (e.pointerType !== 'mouse' && !hand.byUser) return; mine(); [hand.x, hand.y] = spot(e, d.el); });
    on('pointerdown', e => {
      const [x, y] = spot(e, d.el); mine(); hand.x = x; hand.y = y; if (!e.target.closest('.file') && (Math.abs(x - HOME.x) > 12 || Math.abs(y - HOME.y) > 20)) return;
      e.preventDefault(); d.el.setPointerCapture(e.pointerId); hand.byUser = true; pick(); hand.dx = x - HOME.x; hand.dy = y - HOME.y;
    });
    const up = () => { if (!hand.byUser) return; user = performance.now(); hand.byUser = false; lift(user); };
    on('pointerup', up); on('pointercancel', up);
  }
  const seen = new IntersectionObserver(([e]) => { cancelAnimationFrame(frame); if (e.isIntersecting) frame = requestAnimationFrame(tick); }); seen.observe(root);
  return () => { cancelAnimationFrame(frame); seen.disconnect(); off.forEach(f => f()); };
}

const Desk = ({ mac }) => (
  <figure className="side">
    <div className="desk" role="img" aria-label={mac ? 'macOS: the photo stays stuck to the pointer for about half a second after the finger lifts, and lands in the wrong place' : 'TouchSnap: the photo drops into the folder as the finger lifts'}>
      <Wallpaper id={mac ? 'wall-a' : 'wall-b'} />
      <div className="menubar" aria-hidden="true"><b>Finder</b><span>File</span><span>Edit</span><span>View</span></div>
      <div className="folder"><Folder /><span>Trip</span></div>
      <div className="file"><Photo /><span>Beach 1.jpg</span></div>
      <Pointer className="cursor" />
    </div>
    <figcaption><h3>{mac ? 'macOS' : <><img src="logo.png" alt="" width="24" height="24" />With TouchSnap</>}</h3><p className="said">Drag the photo into Trip</p><div className="bar" aria-hidden="true"><i /></div></figcaption>
  </figure>
);

export default function Race() {
  const root = useRef(null);
  useEffect(() => run(root.current), []);
  return (
    <section className="band" id="try"><div className="in">
      <div className="top"><h2>Feel the half second</h2><p className="lead">Drag the photo into the folder, let go, and keep moving. The left side copies macOS with “Use trackpad for dragging”, which holds on for about half a second.</p></div>
      <div className="race" ref={root}><Desk mac /><Desk /></div>
      <Wait />
    </div></section>
  );
}

import { useEffect, useRef, useState } from 'react';
import { motion, useScroll, useTransform } from 'motion/react';
import { useStill } from './Data.jsx';
import { Doc, Folder, Pointer, Wallpaper } from './draw.jsx';

// The colors TouchSnap offers for its ripple.
const COLORS = [['Green', '#2fae78'], ['Ocean', '#3f8ef0'], ['Violet', '#8a63e8'], ['Rose', '#e8558b'], ['Coral', '#ef6a45'], ['Gold', '#d9a013']];

function Ripple() {
  const canvas = useRef(null), water = useRef(null), [color, setColor] = useState(4), chosen = useRef(4);
  const tap = (x, y, two) => water.current?.tap(x, y, two);
  useEffect(() => {
    let timer, gone = false; const still = matchMedia('(prefers-reduced-motion: reduce)').matches;
    const near = new IntersectionObserver(([e]) => {
      clearInterval(timer); if (!e.isIntersecting) return;
      const start = () => { if (!still) { tap(0.62, 0.42); timer = setInterval(() => tap(0.2 + Math.random() * 0.6, 0.2 + Math.random() * 0.5, Math.random() > 0.7), 3200); } };
      if (water.current) return start();
      import('./water.js').then(m => { if (gone) return; water.current ??= m.default(canvas.current); water.current.color(COLORS[chosen.current][1]); clearInterval(timer); start(); }).catch(() => {});
    }, { threshold: 0.3 });
    near.observe(canvas.current); return () => { gone = true; clearInterval(timer); near.disconnect(); water.current?.stop(); water.current = null; };
  }, []);
  const pick = i => { chosen.current = i; setColor(i); water.current?.color(COLORS[i][1]); tap(0.5, 0.4); };
  return (
    <article className="cell ripplecell">
      <div className="pic" onPointerDown={e => { if (e.target.closest('.swatches')) return; const r = canvas.current.getBoundingClientRect(); tap((e.clientX - r.left) / r.width, (e.clientY - r.top) / r.height, e.button === 2); }} onContextMenu={e => e.preventDefault()}>
        <Wallpaper id="wall-c" /><canvas ref={canvas} aria-hidden="true" />
        <div className="swatches" role="radiogroup" aria-label="Ripple color">{COLORS.map(([name, hex], i) => <button key={name} type="button" role="radio" aria-checked={i === color} aria-label={name} style={{ '--c': hex }} onClick={() => pick(i)} />)}</div>
      </div>
      <h3>See every tap</h3><p>A ripple spreads from the pointer in any app, in your color, size and speed. Tap the picture to try it.</p>
    </article>
  );
}

function Windows() {
  const box = useRef(null), calm = useStill(), { scrollYProgress: p } = useScroll({ target: box, offset: ['start end', 'end start'] });
  const left = useTransform(p, [0.1, 0.55], ['0%', '-17%']), right = useTransform(p, [0.1, 0.55], ['0%', '17%']), tiltL = useTransform(p, [0.1, 0.55], [0, -7]), tiltR = useTransform(p, [0.1, 0.55], [0, 7]);
  return (
    <article className="cell wide">
      <div className="pic fan" ref={box}>
        <motion.img src="media/settings-violet.webp" alt="TouchSnap’s window in violet, on its Shelf page" loading="lazy" width="1640" height="1280" style={calm ? { x: '-17%', rotate: -7 } : { x: left, rotate: tiltL }} />
        <motion.img src="media/settings-coral.webp" alt="TouchSnap’s window in coral, on its Tap Ripple page" loading="lazy" width="1640" height="1280" style={calm ? { x: '17%', rotate: 7 } : { x: right, rotate: tiltR }} />
        <img src="media/settings-ocean.webp" alt="TouchSnap’s window in blue, on its Appearance page: Liquid Glass, Blur, Gradient or Solid, and a color" loading="lazy" width="1640" height="1280" />
      </div>
      <h3>Make it yours</h3><p>Real Liquid Glass on macOS 26 and later, or blur, gradient and solid. Pick a style and a color for the window, the shelf and the menu icons.</p>
    </article>
  );
}

// Small films move only while you can see them.
export const useLoops = root => useEffect(() => {
    const seen = new IntersectionObserver(all => all.forEach(e => e.target.classList.toggle('live', e.isIntersecting)), { threshold: 0.25 });
    root.current.querySelectorAll('.loop').forEach(c => seen.observe(c)); return () => seen.disconnect();
}, []);

export default function Details() {
  const root = useRef(null); useLoops(root);
  return (
    <section className="band" id="details" ref={root}><div className="in">
      <h2>Small things you notice every day</h2>
      <div className="cells">
        <Ripple />
        <Windows />
        <article className="cell loop"><div className="pic keys" aria-hidden="true"><div className="finder"><header><i /><i /><i /><b><span>Projects</span><span>Website</span></b></header><div className="inside"><div>{['Clients', 'Website', 'Archive'].map(n => <span key={n}><Folder />{n}</span>)}</div><div>{[['index', 'HTML'], ['style', 'CSS'], ['notes', 'TXT']].map(([n, k]) => <span key={n}><Doc label={k} />{n}</span>)}</div></div></div><div className="caps"><kbd>delete</kbd><kbd>return</kbd></div></div><h3>Return opens, Delete goes back</h3><p>Finder keys like in Windows Explorer.</p></article>
        <article className="cell loop"><div className="pic shot" aria-hidden="true"><Wallpaper id="wall-d" /><div className="sel"><span>580 × 310</span></div><Pointer className="cross" /></div><h3>Draw and take screenshots</h3><p>Tap, tap and drag to draw a selection, also in ⌘⇧5 and drawing apps.</p></article>
        <article className="cell loop"><div className="pic palm" aria-hidden="true">{['qwertyuiop', 'asdfghjkl', 'zxcvbnm'].map(r => <div className="row" key={r}>{[...r].map(k => <kbd key={k} style={{ '--i': 'typing'.indexOf(k) }} className={'typing'.includes(k) ? 'on' : ''}>{k}</kbd>)}</div>)}<div className="pad"><i /></div></div><h3>Your palm can rest</h3><p>A resting palm never clicks. Taps right after a key press are ignored.</p></article>
      </div>
    </div></section>
  );
}

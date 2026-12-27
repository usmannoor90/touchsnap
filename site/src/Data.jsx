import { useEffect, useRef, useState, useSyncExternalStore } from 'react';
import { motion, useInView } from 'motion/react';
import { Folder, Photo, Pointer, Wallpaper } from './draw.jsx';

// Reduce Motion, but off for the first drawing: that one must match the HTML made by prerender.mjs.
const calm = () => matchMedia('(prefers-reduced-motion: reduce)');
const watch = f => { calm().addEventListener('change', f); return () => calm().removeEventListener('change', f); };
export const useStill = () => useSyncExternalStore(watch, () => calm().matches, () => false);

// How much the half second adds up to. One dot is one minute of a year.
export function Wait() {
  const [drags, setDrags] = useState(80), minutes = Math.round(drags * 0.5 * 365 / 60), hours = Math.floor(minutes / 60), rest = minutes % 60;
  const time = hours ? `${hours} h ${rest} min` : `${minutes} min`;
  return (
    <div className="wait">
      <div>
        <h3>What that adds up to</h3>
        <p className="big" aria-live="polite">{time}</p>
        <p>of waiting in a year, at half a second for each drag, every day.</p>
        <label htmlFor="drags">Tap-drags in a day <output htmlFor="drags">{drags}</output></label>
        <input id="drags" type="range" min="10" max="300" step="5" value={drags} onChange={e => setDrags(+e.target.value)} style={{ '--at': (drags - 10) / 290 }} />
      </div>
      <figure>
        <div className="dots" aria-hidden="true" style={{ '--n': minutes }}><i /><i /></div>
        <figcaption>Each dot is one minute.</figcaption>
      </figure>
    </div>
  );
}

// Every gesture as data: where the fingers are over time, and what the Mac shows. Times are parts of one loop, places are percent.
const down = (from, to) => ({ on: [0, 0, 1, 1, 0, 0], at: [0, from - 0.05, from, to, to + 0.03, 1] });
const show = (from, to = 0.94) => ({ on: [0, 0, 1, 1, 0], at: [0, from, from + 0.02, to, 1] });
const DRAG = { x: [20, 20, 68, 68, 20], y: [58, 58, 40, 40, 58], at: [0, 0.32, 0.68, 0.98, 1] };
const GESTURES = [
  { name: 'Tap', does: 'Click', note: 'Right as your finger lifts, not a moment later.', fingers: [{ x: 50, y: 48, touches: [down(0.2, 0.26)] }], pick: show(0.27) },
  { name: 'Tap twice', does: 'Double-click', note: 'Opens a file or folder. Tap three times to select a line of text.', fingers: [{ x: 50, y: 48, touches: [down(0.2, 0.25), down(0.33, 0.38)] }], pick: show(0.26), open: show(0.39) },
  { name: 'Tap with two fingers', does: 'Right-click', note: 'Anywhere, and it doesn’t misfire after a scroll.', fingers: [{ x: 42, y: 48, touches: [down(0.2, 0.26)] }, { x: 58, y: 42, touches: [down(0.2, 0.26)] }], pick: show(0.27), menu: show(0.27) },
  { name: 'Tap, then slide', does: 'Drag', note: 'It drops the moment you lift.', fingers: [{ x: 34, y: 58, to: [64, 40], touches: [down(0.12, 0.16), down(0.25, 0.68)] }], pick: show(0.17), drag: DRAG },
  { name: 'Hold fn and lift', does: 'Keep dragging', note: 'Out of trackpad? The item stays with the pointer until you let go of fn.', key: true, fingers: [{ x: 34, y: 58, to: [64, 40], touches: [down(0.12, 0.16), down(0.25, 0.48), down(0.6, 0.8)] }], pick: show(0.17), drag: { ...DRAG, x: [20, 20, 45, 45, 68, 68, 20], y: [58, 58, 49, 49, 40, 40, 58], at: [0, 0.27, 0.48, 0.6, 0.8, 0.98, 1] } },
  { name: 'Rest your palm', does: 'Nothing', note: 'A resting palm or thumb never clicks, and you can still tap beside it.', palm: true, fingers: [] },
];
const LOOP = 4;

function Finger({ f, still }) {
  const loop = at => still ? { duration: 0 } : { duration: LOOP, times: at, repeat: Infinity, ease: 'linear' };
  const slide = f.to && f.touches.at(-1).at, first = f.touches.find(t => t.at[3] - t.at[2] > 0.1);
  return (
    <motion.span className="finger" style={{ left: f.x + '%', top: f.y + '%' }}
      animate={still || !f.to ? {} : { left: [f.x, f.x, f.to[0], f.to[0]].map(v => v + '%'), top: [f.y, f.y, f.to[1], f.to[1]].map(v => v + '%') }} transition={f.to ? { ...loop([0, first.at[2] + 0.02, slide[3], 1]), ease: 'easeInOut' } : undefined}>
      {f.touches.map((t, i) => <motion.i key={i} initial={{ opacity: 0 }} animate={still ? { opacity: 1 } : { opacity: t.on }} transition={loop(t.at)} />)}
      {!still && f.touches.map((t, i) => <motion.b key={i} initial={{ opacity: 0 }} animate={{ opacity: [0, 0, 0.9, 0, 0], scale: [0.4, 0.4, 0.5, 3.4, 3.4] }} transition={{ ...loop([0, t.at[2] - 0.001, t.at[2], Math.min(0.99, t.at[2] + 0.24), 1]), ease: 'easeOut' }} />)}
    </motion.span>
  );
}

export function Gestures() {
  const [at, setAt] = useState(0), [mine, setMine] = useState(false), stage = useRef(null), seen = useInView(stage, { amount: 0.4 }), still = useStill(), g = GESTURES[at], tabs = useRef([]);
  useEffect(() => { // shows them all by itself until someone picks one
    if (mine || !seen || still) return; const timer = setTimeout(() => setAt(a => (a + 1) % GESTURES.length), LOOP * 1000); return () => clearTimeout(timer);
  }, [at, mine, seen, still]);
  const pick = i => { setMine(true); setAt(i); };
  const keys = e => { const step = { ArrowDown: 1, ArrowRight: 1, ArrowUp: -1, ArrowLeft: -1 }[e.key]; if (!step) return; e.preventDefault(); const i = (at + step + GESTURES.length) % GESTURES.length; pick(i); tabs.current[i].focus(); };
  const on = (when, extra = {}) => ({ initial: { opacity: 0 }, animate: when ? still ? { opacity: 1 } : { opacity: when.on } : { opacity: 0 }, transition: when && !still ? { duration: LOOP, times: when.at, repeat: Infinity, ease: 'linear' } : { duration: 0 }, ...extra });
  const path = g.drag, home = { left: '20%', top: '58%' }, moving = path && !still ? { initial: home, animate: { left: path.x.map(v => v + '%'), top: path.y.map(v => v + '%') }, transition: { duration: LOOP, times: path.at, repeat: Infinity, ease: 'easeInOut' } } : { initial: home };
  return (
    <section className="band" id="gestures"><div className="in">
      <div className="top"><h2>Six gestures, and you know it all</h2><p className="lead">Pressing the trackpad down, scrolling, pinching and swiping stay exactly as macOS does them.</p></div>
      <div className="gestures">
        <div role="tablist" aria-label="Gestures" aria-orientation="vertical" onKeyDown={keys}>
          {GESTURES.map((x, i) => (
            <button key={x.name} ref={el => { tabs.current[i] = el; }} type="button" role="tab" id={'g' + i} aria-selected={i === at} aria-controls="gesture" tabIndex={i === at ? 0 : -1} onClick={() => pick(i)}>
              <span>{x.name}</span><b>{x.does}</b>
            </button>
          ))}
        </div>
        <div className="gstage" role="tabpanel" id="gesture" aria-labelledby={'g' + at} ref={stage}>
          <div className="gscreen" aria-hidden="true" key={'s' + at}>
            <Wallpaper id="wall-g" />
            <div className="gfolder"><Folder /></div>
            <motion.div className="gfile" {...moving}><motion.span {...on(g.pick)} /><Photo /></motion.div>
            <motion.div className="gwin" {...on(g.open)}><header><i /><i /><i /></header><Photo /></motion.div>
            <motion.ul className="gmenu" {...on(g.menu)}><li>Cut</li><li>Copy Path</li><li>Copy Name</li><li>Open in</li></motion.ul>
            <motion.div className="gpointer" {...moving}><Pointer /></motion.div>
          </div>
          <div className={`gpad ${g.palm ? 'resting' : ''}`} aria-hidden="true" key={'p' + at}>
            {g.palm && <em />}{g.fingers.map((f, i) => <Finger key={i} f={f} still={still} />)}{g.key && <kbd>fn</kbd>}
          </div>
          <p>{g.note}</p>
        </div>
      </div>
    </div></section>
  );
}

const K = ({ children }) => <kbd className="k">{children}</kbd>;
// What Finder does alone is checked in the help pages in docs/.
const JOBS = [
  ['Move files to another folder', <>Copy with <K>⌘C</K>, move with <K>⌥⌘V</K></>, <>Cut with <K>⌘X</K>, paste with <K>⌘V</K></>],
  ['Open what you selected', <><K>⌘↓</K> or <K>⌘O</K></>, <K>Return</K>],
  ['Go back a folder', <K>⌘[</K>, <K>Delete</K>],
  ['Make an empty file', 'Save one from TextEdit, or use Terminal', <>Right-click, New File</>],
  ['Collect files from folders far apart', 'Give them all the same tag, then select the tag', 'Drop them on the shelf'],
];
export const Compare = () => (
  <section className="band" id="compare"><div className="in">
    <div className="top"><h2>Finder, with fewer steps</h2><p className="lead">The same five jobs, with Finder alone and with TouchSnap. Switch on only what you want.</p></div>
    <table className="compare">
      <thead><tr><th scope="col">You want to</th><th scope="col">Finder alone</th><th scope="col"><img src="logo.png" alt="" width="24" height="24" />With TouchSnap</th></tr></thead>
      <tbody>{JOBS.map(([job, alone, ours]) => <tr key={job}><th scope="row">{job}</th><td data-who="Finder alone">{alone}</td><td data-who="With TouchSnap">{ours}</td></tr>)}</tbody>
    </table>
  </div></section>
);

// Measured with TouchSnap 2.22.1, the app and its Finder part together. Squares are drawn to scale: the side is the root of the size.
const SIZES = [[4, 'to download'], [16, 'on your disk'], [27, 'of memory after a short break'], [75, 'of memory while you work']];
const STAYS = ['Your taps', 'Your keys', 'Your files', 'What you cut'];
export function Facts() {
  const [asks, setAsks] = useState(true);
  return (
    <section className="band" id="facts"><div className="in">
      <h2>Small, and it minds its own business</h2>
      <div className="facts">
        <article>
          <div className="pic net">
            <div className="yours"><span className="tag">Your Mac</span><ul>{STAYS.map(s => <li key={s}>{s}</li>)}</ul><svg viewBox="0 0 80 200" preserveAspectRatio="none" aria-hidden="true">{[25, 75, 125, 175].map(y => <path key={y} d={`M0 ${y}C50 ${y} 30 100 80 100`} />)}</svg><img src="logo.png" alt="TouchSnap" width="76" height="76" /></div>
            <div className={`out ${asks ? '' : 'off'}`} aria-hidden="true"><i /></div>
            <div className={`hub ${asks ? '' : 'off'}`}><b>GitHub</b><span>{asks ? '“Is there a new version?”' : 'Never asked'}</span></div>
          </div>
          <h3>What leaves your Mac: one question a day</h3>
          <p>No analytics and no account. It only asks GitHub for a new version, and you can switch that off.</p>
          <button type="button" className="switch" role="switch" aria-checked={asks} onClick={() => setAsks(a => !a)}><i />Look for a new version once a day</button>
        </article>
        <article>
          <div className="pic sizes" role="img" aria-label="4 MB to download, 16 MB on your disk, 27 MB of memory after a short break, 75 MB while you work">{SIZES.map(([mb]) => <motion.i key={mb} style={{ width: `calc(var(--u)*${Math.sqrt(mb).toFixed(2)})` }} initial={{ scale: 0 }} whileInView={{ scale: 1 }} viewport={{ once: true, amount: 0.5 }} transition={{ type: 'spring', bounce: 0, duration: 0.7 }}><b>{mb}</b></motion.i>)}</div>
          <h3>How big it is, in MB</h3>
          <dl>{SIZES.map(([mb, what]) => <div key={mb}><dt>{mb} MB</dt><dd>{what}</dd></div>)}</dl>
        </article>
      </div>
    </div></section>
  );
}

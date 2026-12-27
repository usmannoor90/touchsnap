import { useEffect, useRef, useState } from 'react';
import { Download } from './App.jsx';
import { SOURCE } from './questions.jsx';

function Icon() {
  const box = useRef(null);
  useEffect(() => {
    const near = new IntersectionObserver(([e]) => {
      if (!e.isIntersecting) return; near.disconnect();
      const canvas = Object.assign(document.createElement('canvas'), { tabIndex: 0 });
      canvas.setAttribute('role', 'img'); canvas.setAttribute('aria-label', 'TouchSnap app icon in 3D: drag to turn it, click to tap');
      const size = box.current.clientWidth; canvas.style.width = canvas.style.height = size + 'px';
      import('./icon3d.js').then(m => { box.current?.replaceChildren(canvas); m.default(canvas); }).catch(() => box.current?.replaceChildren(Object.assign(new Image(256, 256), { src: 'logo.png', alt: 'TouchSnap app icon' })));
    }, { rootMargin: '300px' });
    near.observe(box.current); return () => near.disconnect();
  }, []);
  return <div className="icon3d" ref={box} title="Drag to turn it, click to tap" dangerouslySetInnerHTML={{ __html: '<img src="logo.png" width="256" height="256" alt="TouchSnap app icon: a hand tapping a trackpad" loading="lazy">' }} />;
}

// The name standing on water, with its reflection. The water answers the pointer.
const paint = (g, w, h) => {
  g.fillStyle = '#0b0c0e'; g.fillRect(0, 0, w, h);
  g.font = '600 100px "Instrument Sans",system-ui'; if ('letterSpacing' in g) g.letterSpacing = '-5px'; // of the 100
  const size = 100 * w * 0.985 / g.measureText('TouchSnap').width, line = h * 0.74;
  const word = (from, to) => { const c = g.createLinearGradient(0, -78, 0, 0); c.addColorStop(0, from); c.addColorStop(1, to); g.fillStyle = c; g.fillText('TouchSnap', 0, 0); };
  g.save(); g.beginPath(); g.rect(0, line, w, h); g.clip(); g.translate(w * 0.006, line + size * 0.02); g.scale(size / 100, -size / 100 * 0.8); word('#0b0c0e', '#34393e'); g.restore();
  g.save(); g.translate(w * 0.006, line); g.scale(size / 100, size / 100); word('#f5f6f7', '#7d848b'); g.restore();
};

function Name() {
  const box = useRef(null), canvas = useRef(null), [live, setLive] = useState(false);
  useEffect(() => {
    const still = matchMedia('(prefers-reduced-motion: reduce)').matches, el = box.current; let water, gone = false, last = [0, 0];
    const at = e => { const r = el.getBoundingClientRect(); return [e.clientX - r.left, e.clientY - r.top, r.width, r.height]; };
    const tap = e => { const [x, y, w, h] = at(e); water?.tap(x / w, y / h, e.button === 2); };
    const move = e => { const [x, y, w, h] = at(e); if (still || e.pointerType !== 'mouse' || Math.hypot(x - last[0], y - last[1]) < 110) return; last = [x, y]; water?.tap(x / w, y / h, false, 0.4); };
    const near = new IntersectionObserver(([e]) => {
      if (!e.isIntersecting) return; near.disconnect();
      Promise.all([import('./water.js'), document.fonts.load('600 100px "Instrument Sans"')]).then(([m]) => {
        if (gone) return; water = m.default(canvas.current, paint); water.color('#2fd08c'); setLive(true); if (!still) setTimeout(() => water.tap(0.5, 0.6), 500);
      }).catch(() => {});
    }, { threshold: 0.2 });
    near.observe(el); el.addEventListener('pointerdown', tap); el.addEventListener('pointermove', move);
    return () => { gone = true; near.disconnect(); el.removeEventListener('pointerdown', tap); el.removeEventListener('pointermove', move); water?.stop(); };
  }, []);
  return <div className={`name ${live ? 'live' : ''}`} ref={box} aria-hidden="true"><span>TouchSnap</span><canvas ref={canvas} /></div>;
}

const COLUMNS = [
  ['TouchSnap', [['Trackpad', '#trackpad'], ['Finder', '#finder'], ['Gestures', '#gestures'], ['Shelf', '#shelf'], ['Install', '#install'], ['What’s new', SOURCE + '/releases']]],
  ['Guides', [['Fix the Mac drag delay', 'mac-trackpad-drag-delay/'], ['Cut and paste files on a Mac', 'cut-and-paste-files-mac/'], ['Enter and Backspace in Finder', 'mac-finder-enter-open-backspace-back/'], ['New File on right-click', 'mac-finder-new-file-right-click/'], ['Select files from different folders', 'select-files-different-folders-mac/']]],
  ['Help', [['Questions', '#faq'], ['Report a problem', SOURCE + '/issues'], ['Privacy and terms', 'privacy/'], ['Source code', SOURCE], ['Developers', SOURCE + '/blob/main/DEVELOPERS.md'], ['Support on Patreon', 'https://www.patreon.com/TouchSnap']]],
];
// Only places that really show TouchSnap today. Our own cards, not the sites' badge pictures: those would tell the sites who visits.
const LISTED = [['Listed on', 'MacBase', 'https://macbase.app/apps/touchsnap'], ['Listed on', 'MacPip', 'https://macpip.com/apps/touchsnap'], ['Listed in', 'Awesome Swift macOS Apps', 'https://github.com/jaywcjlove/awesome-swift-macos-apps']];

export default function End() {
  return (
    <footer className="dark end">
      <div className="in final">
        <Icon />
        <h2>Stop waiting on<br />your trackpad.</h2>
        <Download>Download for Mac, free</Download>
        <p>If it saves you time, you can <a href="https://www.patreon.com/TouchSnap">buy it a coffee on Patreon</a>.</p>
      </div>
      <div className="in ftop">
        <ul className="listed" aria-label="Where to find TouchSnap">
          {LISTED.map(([how, name, to]) => <li key={name}><a href={to}><small>{how}</small><b>{name}</b></a></li>)}
        </ul>
        {COLUMNS.map(([title, links]) => <nav key={title} aria-label={title}><h3>{title}</h3><ul>{links.map(([name, to]) => <li key={name}><a href={to}>{name}</a></li>)}</ul></nav>)}
      </div>
      <div className="in"><p className="mit"><span>TouchSnap is free and open source (MIT).</span><a href="#top">Back to top</a></p><Name /></div>
    </footer>
  );
}

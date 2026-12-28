import { useEffect, useRef, useState } from 'react';
import { Download } from './App.jsx';
import { SOURCE } from './questions.jsx';
import { CLIPS } from './clips.js';

// The first screen and four steps scroll over one 3D Mac, which stays in place and turns to what each step is about.
const STEPS = [
  { id: 'trackpad', clip: 'taps', title: 'Lift, and it clicks', text: 'With “Use trackpad for dragging” on, macOS holds back each tap to see if a drag is coming. TouchSnap clicks as your finger lifts.', more: 'Two fingers right-click. Tap, tap and drag moves things, and they drop as you let go.' },
  { id: 'finder', clip: 'cut', title: 'Cut files, paste them elsewhere', text: 'Press ⌘X in Finder, open another folder, press ⌘V. A pill at the notch shows what you are carrying.', more: 'Changed your mind? ⌘Z undoes the move.' },
  { clip: 'menu', title: 'A right-click menu that helps', text: 'New File, Cut, Copy Path and Open in any app, right where you click. You choose what shows.', more: 'It works in other apps’ upload and save windows too.' },
  { clip: 'path', title: 'Paste a path and you are there', text: 'A button in Finder’s toolbar, or ⌘G, opens a box. Paste or type a path, with matches as you type.', more: 'The Finder tools are optional: switch on only what you want.' },
];

const Film = ({ clip }) => <video className="film" poster={CLIPS[clip].poster} src={CLIPS[clip].file + '.mp4'} muted loop playsInline controls preload="none" aria-label={'Recording of TouchSnap: ' + clip} />;

export default function Story() {
  const stage = useRef(null), canvas = useRef(null), mac = useRef(null), [mode, setMode] = useState(''); // '' while the Mac loads, then 'live' or 'flat'; not 'wait', style.css uses that for two columns
  useEffect(() => {
    const test = document.createElement('canvas'); let gone = false;
    if (!test.getContext('webgl2')) { setMode('flat'); return; }
    // Which step is in the middle of the window, with fractions in between.
    const blocks = [...stage.current.querySelectorAll('.block')], words = blocks.slice(1).map(b => b.querySelector('.words'));
    const progress = () => {
      const middle = innerHeight / 2, at = blocks.map(b => { const r = b.getBoundingClientRect(); return r.top + r.height / 2; });
      if (at[0] >= middle) return 0;
      for (let i = 1; i < at.length; i++) if (at[i] > middle) return i - 1 + (middle - at[i - 1]) / (at[i] - at[i - 1]);
      return at.length - 1;
    };
    // The words are gone before the Mac moves (0.3 in mac.js) and come back when it stands still, so they never cross.
    const onMove = p => words.forEach((w, i) => { const o = Math.min(1, Math.max(0, (0.28 - Math.abs(p - i - 1)) / 0.08)); if (w.o !== o) { w.style.opacity = w.o = o; w.style.visibility = o ? 'visible' : 'hidden'; } });
    import('./mac.js').then(m => {
      if (gone) return;
      mac.current = m.default(canvas.current, { progress, onMove, onReady: () => setMode('live'), still: matchMedia('(prefers-reduced-motion: reduce)').matches });
    }).catch(() => setMode('flat'));
    return () => { gone = true; mac.current?.stop(); };
  }, []);
  return (
    <div className={`stage ${mode}`} ref={stage} id="top" onPointerDown={e => mac.current?.tap(e.clientX, e.clientY)}>
      {mode !== 'flat' && <div className="mac"><canvas ref={canvas} role="img" aria-label="A MacBook playing recordings of TouchSnap. Its trackpad ripples with every tap on the screen" /></div>}
      <header className="block hero">
        <h1>Your trackpad, without the wait.</h1>
        <p className="lead">Taps click as you lift. Drags drop when you let go. And Finder gets the tools you miss from Windows.</p>
        <div className="cta"><Download>Download for Mac, free</Download><a className="btn quiet" href={SOURCE}>Source on GitHub</a></div>
        {mode === 'flat' && <Film clip="taps" />}
      </header>
      {STEPS.map((s, i) => (
        <section className={`block step ${i % 2 ? 'right' : 'left'}`} id={s.id} key={s.clip}>
          <div className="pin"><div className="words"><h2>{s.title}</h2><p className="lead">{s.text}</p><p>{s.more}</p></div></div>
          {mode === 'flat' && <Film clip={s.clip} />}
        </section>
      ))}
      <p className="note">On the Mac’s screen: the real app, played by a script. The desktop and the Finder window behind it are drawn.</p>
    </div>
  );
}

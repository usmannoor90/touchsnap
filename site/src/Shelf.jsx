import { useEffect, useRef } from 'react';
import { AnimatePresence, motion } from 'motion/react';
import { Download } from './App.jsx';
import { Doc, Photo } from './draw.jsx';

const FILES = [
  { id: 'photo', name: 'Beach 1.jpg', from: 'Downloads', pic: <Photo sky="violet" /> },
  { id: 'tickets', name: 'Tickets.pdf', from: 'Desktop', pic: <Doc label="PDF" /> },
  { id: 'notes', name: 'Packing.txt', from: 'Projects', pic: <Doc label="TXT" /> },
];
const spring = { type: 'spring', bounce: 0, duration: 0.45 }, thrown = { type: 'spring', bounce: 0.18, duration: 0.5 };
const byId = id => FILES.find(f => f.id === id);
const at = e => { const p = e.changedTouches?.[0] ?? e; return [p.clientX, p.clientY]; };

// The menu is shaped like the notch, and next to the shelf's section it is a working shelf.
export function Island({ shelf, setShelf }) {
  const open = shelf.dragging || (shelf.near && shelf.kept.length > 0), moved = useRef(false);
  const send = () => setShelf(s => ({ ...s, kept: [], sent: s.kept }));
  const drop = e => { const [x, y] = at(e), r = document.getElementById('mail')?.getBoundingClientRect(); if (r && x > r.left - 30 && x < r.right + 30 && y > r.top - 30 && y < r.bottom + 30) send(); };
  return (
    <motion.div className={`island ${open ? 'open' : ''}`} layoutRoot>
      <nav aria-label="Main">
        <a className="brand" href="#top"><img src="logo.png" alt="" width="28" height="28" />TouchSnap</a>
        <div className="links"><a href="#trackpad">Trackpad</a><a href="#finder">Finder</a><a href="#shelf">Shelf</a><a href="#faq">Questions</a></div>
        <Download className="small">Download</Download>
      </nav>
      <AnimatePresence initial={false}>
        {open && (
          <motion.div className="tray" initial={{ height: 0, opacity: 0 }} animate={{ height: 'auto', opacity: 1 }} exit={{ height: 0, opacity: 0 }} transition={spring}>
            {shelf.kept.length === 0 ? <p className="empty">Drop it here to keep it</p> : (
              <div className="kept">
                <ul>{shelf.kept.map(id => <motion.li key={id} layoutId={id} transition={thrown}>{byId(id).pic}<span>{byId(id).name}</span></motion.li>)}</ul>
                <motion.button type="button" className="all" drag dragSnapToOrigin dragMomentum={false} whileDrag={{ scale: 1.06, zIndex: 5 }} onDragStart={() => { moved.current = true; }} onDragEnd={e => { drop(e); setTimeout(() => { moved.current = false; }); }} onClick={() => { if (!moved.current) send(); }}>Drag all{shelf.kept.length > 1 && <b>{shelf.kept.length}</b>}</motion.button>
              </div>
            )}
          </motion.div>
        )}
      </AnimatePresence>
    </motion.div>
  );
}

export function Shelf({ shelf, setShelf }) {
  const moved = useRef(false), root = useRef(null);
  useEffect(() => { const near = new IntersectionObserver(([e]) => setShelf(s => ({ ...s, near: e.isIntersecting })), { rootMargin: '-35% 0px' }); near.observe(root.current); return () => near.disconnect(); }, []);
  const keep = id => setShelf(s => ({ ...s, dragging: false, kept: s.kept.includes(id) ? s.kept : [...s.kept, id] }));
  const end = (id, e) => { const [x, y] = at(e); if (y < 210 && Math.abs(x - innerWidth / 2) < 430) keep(id); else setShelf(s => ({ ...s, dragging: false })); setTimeout(() => { moved.current = false; }); };
  const sent = shelf.sent || [], away = [...shelf.kept, ...sent];
  return (
    <section className="band dark" id="shelf" ref={root}><div className="in">
      <div className="top"><h2>Pick up files anywhere. Drop them once.</h2><p className="lead">The shelf opens at the notch. Collect files from different folders, then drag them into any folder or app.</p></div>
      <p className="try">{sent.length ? <>That was {sent.length === 1 ? 'one file' : `${sent.length} files`} in one drag. <button type="button" className="text" onClick={() => setShelf(s => ({ ...s, kept: [], sent: false }))}>Start again</button></> : shelf.kept.length ? 'Now drag “Drag all” from the notch into the message, or click it.' : 'Try it here: drag a file up to the notch, or click it.'}</p>
      <div className="desktop">
        {FILES.map(f => (
          <div className="folderwin" key={f.id}>
            <header><i /><i /><i /><b>{f.from}</b></header>
            <div>{!away.includes(f.id) && (
              <motion.button type="button" className="chip" layoutId={f.id} transition={thrown} drag dragSnapToOrigin dragMomentum={false} whileDrag={{ scale: 1.1, rotate: -3, zIndex: 60 }}
                onDragStart={() => { moved.current = true; setShelf(s => ({ ...s, dragging: true })); }} onDragEnd={e => end(f.id, e)} onClick={() => { if (!moved.current) keep(f.id); }} aria-label={`Put ${f.name} on the shelf`}>
                {f.pic}<span>{f.name}</span>
              </motion.button>
            )}</div>
          </div>
        ))}
        <div className={`mail ${shelf.kept.length ? 'ready' : ''}`} id="mail">
          <header><i /><i /><i /><b>New message</b></header>
          <dl><dt>To</dt><dd>Sam</dd><dt>Subject</dt><dd>Our trip</dd></dl>
          <p>Here is everything in one go.</p>
          <ul aria-live="polite">{sent.map((id, i) => <motion.li key={id} layoutId={id} transition={{ ...thrown, delay: i * 0.05 }}>{byId(id).pic}<span>{byId(id).name}</span></motion.li>)}{!sent.length && <li className="hole">Drop files here</li>}</ul>
        </div>
      </div>
    </div></section>
  );
}

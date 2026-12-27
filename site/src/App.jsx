import { useState } from 'react';
import { MotionConfig } from 'motion/react';
import Story from './Story.jsx';
import Race from './Race.jsx';
import { Island, Shelf } from './Shelf.jsx';
import Details from './Details.jsx';
import { Compare, Facts, Gestures } from './Data.jsx';
import Install from './Install.jsx';
import End from './End.jsx';
import { QUESTIONS, SOURCE } from './questions.jsx';

export const DOWNLOAD = 'https://github.com/usmannoor90/touchsnap/releases/latest/download/TouchSnap.zip';

// macOS shows a warning when TouchSnap first opens, so a download also brings the steps into view.
export const Download = ({ children, className = '' }) => (
  <a className={`btn ${className}`} href={DOWNLOAD} onClick={() => setTimeout(() => document.getElementById('steps').scrollIntoView({ block: 'center', behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth' }), 60)}>{children}</a>
);

export default function App() {
  const [shelf, setShelf] = useState({ dragging: false, kept: [], sent: false });
  return (
    <MotionConfig reducedMotion="user">
      <Island shelf={shelf} setShelf={setShelf} />
      <main>
        <Story />
        <Race />
        <Gestures />
        <Shelf shelf={shelf} setShelf={setShelf} />
        <Compare />
        <Details />
        <Facts />
        <Install />
        <section className="band" id="faq"><div className="in ask">
          <div className="stay"><h2>Questions</h2><p className="lead">Something else? <a href={SOURCE + '/issues'}>Ask on GitHub</a>.</p></div>
          <div>{QUESTIONS.map(([q, a], i) => <details key={q} name="faq" open={i === 0}><summary>{q}</summary><p>{a}</p></details>)}</div>
        </div></section>
      </main>
      <End />
    </MotionConfig>
  );
}

import { useRef, useState } from 'react';
import { Download } from './App.jsx';
import { useLoops } from './Details.jsx';
import { Folder, Pointer } from './draw.jsx';

function Brew() {
  const [copied, setCopied] = useState(false), command = 'brew tap usmannoor90/tap && brew trust --cask usmannoor90/tap/touchsnap && brew install --cask touchsnap';
  const copy = async () => { try { await navigator.clipboard.writeText(command); setCopied(true); setTimeout(() => setCopied(false), 2000); } catch { getSelection().selectAllChildren(document.getElementById('brew')); } };
  return <div className="brew"><span>Or with Homebrew</span><code id="brew" tabIndex="0" aria-label="Homebrew command">{command}</code><button type="button" onClick={copy} aria-live="polite">{copied ? 'Copied' : 'Copy'}</button></div>;
}

const CHECKS = [['Accessibility', 'Allowed'], ['Tap to click', 'Off'], ['Use trackpad for dragging', 'Off']];
export default function Install() {
  const root = useRef(null); useLoops(root);
  return (
    <section className="band" id="install" ref={root}><div className="in">
      <h2>On your Mac in three steps</h2>
      <div className="plans">
        <article className="plan">
          <div>
            <h3>Free</h3>
            <p>Everything on this page, and no account.</p>
            <Download>Download for Mac</Download>
          </div>
          <ul>
            <li>Open source, under the MIT license</li>
            <li>No analytics. It only contacts GitHub, to look for a new version once a day, and you can switch that off</li>
            <li>macOS 13 or later, on Apple silicon and Intel</li>
          </ul>
          <Brew />
        </article>
      </div>
      <ol className="steps" id="steps">
        <li className="loop">
          <div className="pic s-move" aria-hidden="true"><div className="spot"><Folder /><span>Applications</span></div><div className="app"><img src="logo.png" alt="" width="84" height="84" /><Pointer /></div></div>
          <h3>Download</h3><p>Unzip TouchSnap and move it to Applications.</p>
        </li>
        <li className="loop">
          <div className="pic s-open" aria-hidden="true"><div className="panel"><b>Privacy &amp; Security</b><div><img src="logo.png" alt="" width="34" height="34" /><span>“TouchSnap” was blocked to protect your Mac.</span></div><i>Open Anyway</i></div><Pointer /></div>
          <h3>Open it</h3><p>macOS blocks it the first time, because TouchSnap isn’t notarized by Apple. Go to System Settings → Privacy &amp; Security and click <b>Open Anyway</b>. On macOS 13 or 14, right-click the app → Open instead.</p>
        </li>
        <li className="loop">
          <div className="pic s-check" aria-hidden="true"><div className="panel">{CHECKS.map(([what, now], i) => <div key={what} style={{ '--i': i }}><u /><span>{what}</span><em>{now}</em></div>)}</div></div>
          <h3>Follow the setup</h3><p>Allow TouchSnap in Accessibility (System &amp; App Protection Override on macOS 27.3 and later), and turn off macOS “Tap to click” and “Use trackpad for dragging”. A button takes you to each.</p>
        </li>
      </ol>
      <p className="note">These three pictures are drawn. Your Mac’s windows can look a little different.</p>
    </div></section>
  );
}

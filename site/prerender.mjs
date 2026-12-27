// Puts the page's words into docs/index.html, so search engines and people without JavaScript can read it.
import { readFileSync, writeFileSync, rmSync } from 'node:fs';
import { html } from './node_modules/.ssr/server.js';

const file = '../docs/index.html', page = readFileSync(file, 'utf8');
if (!page.includes('<!--app-->') || !html.includes('<h1')) throw new Error('Nothing to put in the page');
writeFileSync(file, page.replace('<!--app-->', () => html));
rmSync('node_modules/.ssr', { recursive: true });

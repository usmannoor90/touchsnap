import { renderToStaticMarkup, renderToString } from 'react-dom/server';
import App from './App.jsx';
import { QUESTIONS } from './questions.jsx';

export const html = renderToString(<App />);

// The same questions for search engines, as plain words: no tags, and React's &amp; and the like turned back.
const chars = { amp: '&', lt: '<', gt: '>', quot: '"', '#x27': "'" };
const words = jsx => renderToStaticMarkup(jsx).replace(/<[^>]+>/g, '').replace(/&(amp|lt|gt|quot|#x27);/g, (_, c) => chars[c]);
const faq = {
  '@context': 'https://schema.org',
  '@type': 'FAQPage',
  mainEntity: QUESTIONS.map(([q, a]) => ({ '@type': 'Question', name: q, acceptedAnswer: { '@type': 'Answer', text: words(a) } })),
};
export const questions = `<script type="application/ld+json">\n${JSON.stringify(faq, null, 1).replaceAll('<', '\\u003c')}\n</script>`;

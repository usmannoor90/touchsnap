// The guides' films play while you can see them. With Reduce Motion, or without this file, they wait for a click.
if (!matchMedia('(prefers-reduced-motion: reduce)').matches) {
  const seen = new IntersectionObserver(list => list.forEach(({ target, isIntersecting }) => isIntersecting ? target.play().catch(() => { target.controls = true; }) : target.pause()), { threshold: 0.3 });
  document.querySelectorAll('video').forEach(v => { v.controls = false; seen.observe(v); });
}
// The list of contents marks the part you are reading.
const links = [...document.querySelectorAll('.toc a')], parts = links.map(a => document.getElementById(a.hash.slice(1)));
const mark = () => { const now = parts.findLastIndex(p => p.getBoundingClientRect().top < 160); links.forEach((a, i) => i === now ? a.setAttribute('aria-current', 'true') : a.removeAttribute('aria-current')); };
addEventListener('scroll', mark, { passive: true }); mark();

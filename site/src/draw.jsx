// The desktop, files and folders of the recordings, drawn once for the whole page.
const LAYERS = ['#8FC3EA', '#5A9BD8', '#356FB5', '#23508C', '#16335F'];
const layer = i => {
  const y = 100 * (0.08 + 0.19 * i), a = 11; let d = 'M0 100';
  for (let n = 0; n <= 40; n++) { const x = n / 40; d += `L${(x * 160).toFixed(1)} ${(y + a * Math.sin(x * 5.2 + i * 1.9) + a * 0.5 * Math.sin(x * 9 - i)).toFixed(1)}`; }
  return d + 'L160 100Z';
};
export const WALLPAPER = LAYERS.map((color, i) => [color, layer(i)]);

export const Wallpaper = ({ id }) => (
  <svg className="wallpaper" viewBox="0 0 160 100" preserveAspectRatio="none" aria-hidden="true">
    <defs><linearGradient id={id} x1="0" y1="0" x2="1" y2="1"><stop stopColor="#F7E3B4" /><stop offset=".5" stopColor="#A9D3EE" /><stop offset="1" stopColor="#4F8FD0" /></linearGradient></defs>
    <rect width="160" height="100" fill={`url(#${id})`} />
    {WALLPAPER.map(([color, d]) => <path key={color} d={d} fill={color} fillOpacity=".9" />)}
  </svg>
);

const SKIES = { orange: ['#F08A5B', '#FFD9A0'], violet: ['#6C6FD1', '#F3C9B0'], red: ['#C9405E', '#FFC58F'] };
export const Photo = ({ sky = 'orange' }) => (
  <svg className="ic" viewBox="0 0 64 52" aria-hidden="true">
    <defs><linearGradient id={'sky-' + sky} x2="0" y2="1"><stop stopColor={SKIES[sky][0]} /><stop offset="1" stopColor={SKIES[sky][1]} /></linearGradient></defs>
    <rect width="64" height="52" rx="5" fill="#fff" /><rect x="3" y="3" width="58" height="46" rx="2.5" fill={`url(#sky-${sky})`} />
    <circle cx="42" cy="22" r="8" fill="#FFF3D0" /><path d="M3 31h58v12H3z" fill="#2C8FB3" /><path d="M3 43h58v3.5a2.5 2.5 0 0 1-2.500 2.500h-53A2.500 2.500 0 0 1 3 46.500z" fill="#F0D9A8" />
  </svg>
);
export const Folder = () => (
  <svg className="ic" viewBox="0 0 64 52" aria-hidden="true">
    <defs><linearGradient id="fold" x2="0" y2="1"><stop stopColor="#8FD3F8" /><stop offset="1" stopColor="#58A9DE" /></linearGradient></defs>
    <path d="M2 8a5 5 0 0 1 5-5h15c2 0 3 .6 4.300 2l2 2.200c.8.9 1.600 1.300 3 1.300H57a5 5 0 0 1 5 5V20H2z" fill="#4A9BD3" />
    <rect x="2" y="13" width="60" height="36" rx="5" fill="url(#fold)" /><path d="M7 13.600h50" stroke="#fff" strokeOpacity=".5" strokeLinecap="round" />
  </svg>
);
export const Doc = ({ label }) => (
  <svg className="ic" viewBox="0 0 64 52" aria-hidden="true">
    <path d="M14 4a4 4 0 0 1 4-4h20l12 12v36a4 4 0 0 1-4 4H18a4 4 0 0 1-4-4z" fill="#fbfaf5" /><path d="M38 0l12 12H41a3 3 0 0 1-3-3z" fill="#d3d8d2" />
    <path d="M20 19h24M20 24h24M20 29h16" stroke="#c3cbc5" strokeWidth="1.800" strokeLinecap="round" /><text x="32" y="45" textAnchor="middle" fontSize="8.500" fontWeight="700" fill="#5d7267">{label}</text>
  </svg>
);
export const Pointer = props => (
  <svg viewBox="0 0 18 24" width="18" height="24" aria-hidden="true" {...props}><path d="M2 1.500v17l4.200-3.900 2.700 6.400 3.300-1.400-2.700-6.200h5.900z" fill="#0b0f0d" stroke="#fff" strokeWidth="1.500" strokeLinejoin="round" /></svg>
);

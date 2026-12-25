/* Liquid Glass on the web: a panel's edge bends what is behind it, like a lens, and its middle is clear. Only the bar's is soft: words pass under it.
   Only Chrome, Edge and other Chromium browsers can bend a backdrop; the rest keep the clear, bright-edged glass of glass.css. */
(() => {
if(!navigator.userAgentData||matchMedia('(prefers-reduced-transparency: reduce),(prefers-contrast: more)').matches)return;
const NS='http://www.w3.org/2000/svg', svg=document.createElementNS(NS,'svg'), made=new Map;let count=0;
svg.setAttribute('style','position:absolute;width:0;height:0');svg.setAttribute('aria-hidden','true');document.body.append(svg);
const corners=e=>{const s=getComputedStyle(e);return ['TopLeft','TopRight','BottomRight','BottomLeft'].map(c=>parseFloat(s['border'+c+'Radius'])||0)};

/* Where each point looks: red across, green down. Blue is how soft it is: none at the edge, all in the middle. */
function map(w,h,radii,rim){
  const c=document.createElement('canvas');c.width=w;c.height=h;
  const g=c.getContext('2d'), im=g.createImageData(w,h), most=Math.min(w,h)/2;
  for(let y=0,i=0;y<h;y++)for(let x=0;x<w;x++,i+=4){
    const px=x+.5-w/2, py=y+.5-h/2, r=Math.min(radii[py<0?(px<0?0:1):(px<0?3:2)],most);
    const qx=Math.abs(px)-w/2+r, qy=Math.abs(py)-h/2+r, ox=Math.max(qx,0), oy=Math.max(qy,0), o=Math.hypot(ox,oy);
    const deep=r-o-Math.min(Math.max(qx,qy),0);  /* how far inside the edge */
    let nx=ox/(o||1), ny=oy/(o||1);if(!o){nx=qx>qy?1:0;ny=1-nx}
    const t=Math.min(Math.max(1-deep/rim,0),1), bend=1-Math.sqrt(1-t*t);  /* the slope of a round glass edge */
    im.data[i]=128-Math.sign(px)*nx*bend*127;im.data[i+1]=128-Math.sign(py)*ny*bend*127;
    im.data[i+2]=255*(1-Math.min(t*2,1));im.data[i+3]=255}
  g.putImageData(im,0,0);return c.toDataURL()}

function lens(e){
  const w=Math.round(e.offsetWidth), h=Math.round(e.offsetHeight), radii=corners(e), soft=e.tagName==='NAV'?14:1, key=[w,h,soft,...radii].join('-');
  if(!w||!h||e.dataset.lens===key)return;
  const old=e.dataset.lens;e.dataset.lens=key;
  if(!made.has(key)){
    const id='lens'+count++, rim=Math.min(26,Math.min(w,h)*.27);made.set(key,id);
    svg.insertAdjacentHTML('beforeend',`<filter id="${id}" x="0" y="0" width="${w}" height="${h}" filterUnits="userSpaceOnUse" color-interpolation-filters="sRGB">
      <feImage href="${map(w,h,radii,rim)}" x="0" y="0" width="${w}" height="${h}" preserveAspectRatio="none" result="map"/>
      <feDisplacementMap in="SourceGraphic" in2="map" scale="${Math.round(rim*3)}" xChannelSelector="R" yChannelSelector="G" result="bent"/>
      <feGaussianBlur in="SourceGraphic" stdDeviation="${soft}" result="soft"/>
      <feColorMatrix in="map" values="0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 1 0 0" result="middle"/>
      <feComposite in="soft" in2="middle" operator="in" result="calm"/>
      <feMerge><feMergeNode in="bent"/><feMergeNode in="calm"/></feMerge></filter>`)}
  e.style.setProperty('backdrop-filter',`url(#${made.get(key)})`);
  /* a panel that changes size gets a new one each time: drop the old one once nothing uses it */
  if(old&&![...document.querySelectorAll('[data-lens]')].some(x=>x.dataset.lens===old)){document.getElementById(made.get(old))?.remove();made.delete(old)}}

/* Made when a panel first comes near the screen, and again when its size changes. Not for the big cards: only soft rings
   are behind them, so little bends, and it made scrolling half as smooth. */
const size=new ResizeObserver(all=>all.forEach(x=>lens(x.target)));
const near=new IntersectionObserver(all=>all.forEach(x=>{if(x.isIntersecting){near.unobserve(x.target);size.observe(x.target)}}),{rootMargin:'300px'});
document.querySelectorAll('nav,.news,.brew,.btn.ghost,.pill,.pill2').forEach(e=>near.observe(e));
})();

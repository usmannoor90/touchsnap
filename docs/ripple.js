/* TouchSnap's signature on the web: a sheet of green glass behind the page that answers every tap at once.
   Drawn only while a ripple is moving, then it rests. Without WebGL the CSS glow in glass.css stays. */
(() => {
const canvas=document.createElement('canvas'), gl=canvas.getContext('webgl',{alpha:false,antialias:false,powerPreference:'low-power'});
if(!gl)return;
const still=matchMedia('(prefers-reduced-motion: reduce)'), MAX=6, LIFE=2.2;
const frag=`precision highp float;
uniform vec2 size;uniform vec3 taps[${MAX}];uniform vec3 deep,glow,light;uniform float dark;uniform vec2 sun;
void main(){
  vec2 p=vec2(gl_FragCoord.x,size.y-gl_FragCoord.y);float u=max(size.x,size.y)/1000.;
  vec2 home=vec2(size.x*sun.x,min(size.y*.3,size.x*.5));
  /* the rings of the last tap, pressed into the glass */
  vec2 q=p-home;float d=length(q)/u;vec2 dir=q/max(length(q),1.);
  vec2 bend=dir*pow(.5+.5*cos(d/64.*6.2832),14.)*sin(d/64.*6.2832)*exp(-d/300.)*2.2;
  float lit=0.;
  for(int i=0;i<${MAX};i++){
    float t=taps[i].z;if(t<0.)continue;
    vec2 k=p-taps[i].xy;float r=length(k)/u;
    /* As water does: slowed by drag, never a perfect circle, its crests running forward through the wave as it stretches. */
    float a=atan(k.y,k.x)+taps[i].x;r-=(sin(a)*.5+sin(a*2.+1.)*.4+sin(a*3.+2.)*.2)*min(r,300.)*.045;
    float x=(r-560.*(1.-exp(-1.25*t)))/(40.+34.*t);
    float w=exp(-x*x*(x>0.?1.5:.6))*exp(-t*1.7)*smoothstep(${LIFE.toFixed(1)},1.3,t);
    bend+=k/max(length(k),1.)*sin(x*3.4-t*3.2)*w*1.9;lit+=w*.15;
  }
  vec2 s=(p+bend*90.*u)/size;
  float a=smoothstep(.95,0.,length((s-sun)*vec2(1.,.9)));
  float b=smoothstep(.75,0.,length((s-vec2(0.,1.))*vec2(1.,.9)));
  vec3 c=mix(deep,glow,clamp(a*.9+b*.6,0.,1.));
  float shine=dot(bend,normalize(vec2(.6,.8)));
  c+=light*(max(shine,0.)*mix(.10,.16,dark)+lit*dark)-max(-shine,0.)*mix(.10,.05,dark);
  c+=(fract(sin(dot(gl_FragCoord.xy,vec2(12.9898,78.233)))*43758.5453)-.5)/255.; /* no banding */
  gl_FragColor=vec4(c,1.);
}`;
const prog=gl.createProgram();
for(const [type,src] of [[gl.VERTEX_SHADER,'attribute vec2 v;void main(){gl_Position=vec4(v,0.,1.);}'],[gl.FRAGMENT_SHADER,frag]]){
  const s=gl.createShader(type);gl.shaderSource(s,src);gl.compileShader(s);gl.attachShader(prog,s)}
gl.linkProgram(prog);
if(!gl.getProgramParameter(prog,gl.LINK_STATUS))return;
gl.useProgram(prog);
gl.bindBuffer(gl.ARRAY_BUFFER,gl.createBuffer());
gl.bufferData(gl.ARRAY_BUFFER,new Float32Array([-1,-1,3,-1,-1,3]),gl.STATIC_DRAW);
gl.enableVertexAttribArray(0);gl.bindAttribLocation(prog,0,'v');gl.vertexAttribPointer(gl.getAttribLocation(prog,'v'),2,gl.FLOAT,false,0,0);
const at=n=>gl.getUniformLocation(prog,n), U={size:at('size'),taps:at('taps'),deep:at('deep'),glow:at('glow'),light:at('light'),dark:at('dark'),sun:at('sun')};

let taps=[],scale=1,frame=0;
const rgb=h=>[h>>16&255,h>>8&255,h&255].map(x=>x/255);
function draw(){
  frame=0;
  const now=performance.now()/1000;
  taps=taps.filter(t=>now-t.at<LIFE);
  const data=new Float32Array(MAX*3).fill(-1);
  taps.forEach((t,i)=>data.set([t.x*scale,t.y*scale,now-t.at],i*3));
  gl.uniform2f(U.size,canvas.width,canvas.height);gl.uniform3fv(U.taps,data);
  gl.drawArrays(gl.TRIANGLES,0,3);
  if(taps.length)frame=requestAnimationFrame(draw);
}
const redraw=()=>{if(!frame)frame=requestAnimationFrame(draw)};
/* The light follows the visitor's day, as in the app: low and warm in the morning, high at noon, amber in the evening, dim at night. */
function sun(){
  const d=new Date(),h=d.getHours()+d.getMinutes()/60,up=Math.sin((h-6)/12*Math.PI),low=Math.max(1-Math.abs(up)/.6,0);
  return{x:.84-.08*Math.cos((h-6)/12*Math.PI),y:up>0?.4-.32*up:.12,warm:rgb(h<12?0xffe2a8:0xffb98a),low,night:up<0?1-low:0};
}
const mix=(a,b,k)=>a.map((v,i)=>v+(b[i]-v)*k);
/* Colours follow the page's own background, so light and dark always agree with the text on top. */
function colours(){
  const [r,g,b]=getComputedStyle(document.body).backgroundColor.match(/[\d.]+/g).map(Number), dark=r+g+b<380,s=sun();
  gl.uniform2f(U.sun,s.x,s.y);
  gl.uniform3fv(U.deep,rgb(dark?0x04160f:0xf4f9f6));gl.uniform3fv(U.glow,mix(mix(rgb(dark?0x0f4a33:0xcfe9da),s.warm,s.low*(dark?.12:.18)),rgb(dark?0x0b3a3a:0xcfe3ea),s.night*.6));
  gl.uniform3fv(U.light,rgb(dark?0xa5f3cb:0xffffff));gl.uniform1f(U.dark,dark?1:0);redraw();
}
function resize(){
  scale=Math.min(devicePixelRatio||1,1.5);
  canvas.width=Math.round(innerWidth*scale);canvas.height=Math.round(canvas.clientHeight*scale)||Math.round(innerHeight*scale);
  gl.viewport(0,0,canvas.width,canvas.height);redraw();
}
function tap(x,y){
  if(still.matches)return;
  taps=[...taps.slice(1-MAX),{x,y,at:performance.now()/1000}];redraw();
}
canvas.className='ripple';canvas.setAttribute('aria-hidden','true');document.body.prepend(canvas);
canvas.addEventListener('webglcontextlost',()=>canvas.remove());
addEventListener('resize',resize);matchMedia('(prefers-color-scheme: dark)').addEventListener('change',colours);
addEventListener('pointerdown',e=>e.button===2?[-40,40].forEach(d=>tap(e.clientX+d,e.clientY)):tap(e.clientX,e.clientY),{passive:true,capture:true});
resize();colours();
/* One ripple from the icon as the page opens, to show what the glass does. */
const icon=document.getElementById('icon3d');
if(icon)setTimeout(()=>{const r=icon.getBoundingClientRect();if(r.bottom>0)tap(r.left+r.width/2,r.top+r.height/2)},700);
})();

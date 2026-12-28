// A 3D MacBook that plays the real recordings, on pale glass that answers every tap with a wave.
import {
  AmbientLight, CanvasTexture, Color, CustomBlending, DirectionalLight, ExtrudeGeometry, Group, LinearFilter, Mesh,
  MeshBasicMaterial, MeshPhysicalMaterial, MeshStandardMaterial, NoColorSpace, OneFactor, OneMinusSrcAlphaFactor, PerspectiveCamera, Plane,
  PlaneGeometry, PMREMGenerator, Raycaster, Scene, ShaderMaterial, Shape, ShapeGeometry, SRGBColorSpace, TextureLoader, Vector2,
  Vector3, Vector4, VideoTexture, WebGLRenderer, ACESFilmicToneMapping,
} from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { CLIPS } from './clips.js';
import { TAPS, WAVES } from './waves.js';

// Sizes in decimetres, after a 14-inch MacBook.
const W = 3.12, D = 2.18, T = 0.105, SCREEN = [2.99, 1.88], PAD = [1.32, 0.82], PAD_Z = 0.63, KEY = 0.1876, KEYS_Z = -0.95;

const rounded = (w, h, r) => {
  const s = new Shape(), x = w / 2, y = h / 2;
  s.moveTo(-x + r, -y); s.lineTo(x - r, -y); s.absarc(x - r, -y + r, r, -Math.PI / 2, 0); s.lineTo(x, y - r); s.absarc(x - r, y - r, r, 0, Math.PI / 2);
  s.lineTo(-x + r, y); s.absarc(-x + r, y - r, r, Math.PI / 2, Math.PI); s.lineTo(-x, -y + r); s.absarc(-x + r, -y + r, r, Math.PI, Math.PI * 1.5); return s;
};
// A slab lying flat: w wide, d deep, h high, standing on y = 0.
const slab = (w, d, h, r, bevel, curve = 20) => new ExtrudeGeometry(rounded(w - 2 * bevel, d - 2 * bevel, r - bevel), { depth: h - 2 * bevel, bevelEnabled: true, bevelThickness: bevel, bevelSize: bevel, bevelSegments: curve > 8 ? 5 : 2, curveSegments: curve }).translate(0, 0, bevel).rotateX(-Math.PI / 2);

const ROWS = [
  [['esc', 1.5], ...Array.from({ length: 12 }, (_, i) => ['F' + (i + 1), 1]), ['', 1]],
  [...'`1234567890-='].map(k => [k, 1]).concat([['delete', 1.5]]),
  [['tab', 1.5], ...[...'QWERTYUIOP[]\\'].map(k => [k, 1])],
  [['caps', 1.75], ...[...'ASDFGHJKL;\''].map(k => [k, 1]), ['return', 1.75]],
  [['shift', 2.25], ...[...'ZXCVBNM,./'].map(k => [k, 1]), ['shift', 2.25]],
  [['fn', 1], ['⌃', 1], ['⌥', 1], ['⌘', 1.25, 'cmd'], ['', 5, 'space'], ['⌘', 1.25], ['⌥', 1], ['◀', 1], ['▲▼', 1, 'down'], ['▶', 1, 'right']],
];

// The Finder recordings have a drawn wallpaper in green. Here it is blue, so that green means TouchSnap. Nothing in the window changes.
const FILM = `uniform sampler2D a,b;uniform float blend;uniform vec2 drawn;
vec3 sky(vec3 c,vec2 t,float k){vec2 q=abs(t-vec2(.5,.4648))-vec2(.4575,.4205);float out_=smoothstep(-.001,.002,max(q.x,q.y));
  float s=(max(c.r,max(c.g,c.b))-min(c.r,min(c.g,c.b)))/max(max(c.r,max(c.g,c.b)),.001);
  float m=k*out_*smoothstep(.14,.32,s)*smoothstep(-.03,.06,c.g-c.r)*smoothstep(.09,.03,c.b-c.g);float l=dot(c,vec3(.3,.59,.11));
  vec3 n=mix(vec3(.08,.19,.36),vec3(.15,.34,.60),smoothstep(.17,.32,l));n=mix(n,vec3(.33,.58,.84),smoothstep(.32,.54,l));n=mix(n,vec3(.66,.83,.94),smoothstep(.54,.84,l));return mix(c,n,m);}
vec3 film(vec2 t){return mix(sky(texture2D(a,t).rgb,t,drawn.x),sky(texture2D(b,t).rgb,t,drawn.y),blend);}`;

export default function mountMac(canvas, { progress, onMove, onReady, still }) {
  const renderer = new WebGLRenderer({ canvas, antialias: true, alpha: true, powerPreference: 'high-performance' });
  renderer.toneMapping = ACESFilmicToneMapping; renderer.toneMappingExposure = 1.05;
  const scene = new Scene(), camera = new PerspectiveCamera(30, 1, 0.1, 80);

  // A bright studio with dark gaps, so the metal has edges.
  const studio = new Scene(); studio.background = new Color(0x3a3d40);
  for (const [color, power, w, h, x, y, z] of [[0xffffff, 6, 9, 6, 0, 7, -1], [0xffffff, 5, 1.6, 8, -8, 3, 3], [0xffffff, 3, 1.2, 8, 8, 3, 2], [0xffffff, 1.8, 14, 2, 0, 2.4, -9], [0x111315, 1, 8, 3, 0, 1.5, 10]]) {
    const m = new Mesh(new PlaneGeometry(w, h), new MeshBasicMaterial({ color: new Color(color).multiplyScalar(power), side: 2 }));
    m.position.set(x, y, z); m.lookAt(0, 0, 0); studio.add(m);
  }
  scene.environment = new PMREMGenerator(renderer).fromScene(studio, 0.03).texture;
  const key = new DirectionalLight(0xffffff, 1.1); key.position.set(-3, 6, 4); scene.add(key, new AmbientLight(0xffffff, 0.2));

  const mac = new Group(); scene.add(mac);
  const metal = new MeshPhysicalMaterial({ color: 0xb4b8bc, metalness: 1, roughness: 0.36, clearcoat: 0.15, clearcoatRoughness: 0.5 });
  mac.add(new Mesh(slab(W, D, T, 0.14, 0.022), metal));
  const flat = (shape, y, z, material) => { const m = new Mesh(shape, material); m.rotation.x = -Math.PI / 2; m.position.set(0, y, z); mac.add(m); return m; };
  // The keyboard sits in a dark well.
  const keysW = 14.5 * KEY, keysD = 6 * KEY;
  flat(new ShapeGeometry(rounded(keysW + 0.05, keysD + 0.05, 0.05), 8), T + 0.0008, KEYS_Z + keysD / 2, new MeshStandardMaterial({ color: 0x08090a, roughness: 0.9 }));
  const black = new MeshPhysicalMaterial({ color: 0x0d0e10, roughness: 0.55, clearcoat: 0.25, clearcoatRoughness: 0.6 });
  const legends = document.createElement('canvas'); legends.width = 2048; legends.height = Math.round(2048 * keysD / keysW);
  const g = legends.getContext('2d'), px = 2048 / 14.5; g.fillStyle = '#eceef0'; g.textAlign = 'center'; g.textBaseline = 'middle';
  const caps = [], special = {};
  ROWS.forEach((row, j) => {
    let u = 0;
    for (const [label, wide, name = label.toLowerCase()] of row) {
      const x = (u + wide / 2 - 7.25) * KEY, z = KEYS_Z + (j + 0.5) * KEY, cap = slab(wide * KEY - 0.024, KEY - 0.024, 0.022, 0.026, 0.006, 4);
      if (/^(cmd|x|v|g|return|right|down)$/.test(name) && !special[name]) {
        const m = new Mesh(cap, black.clone()); m.position.set(x, T - 0.004, z); m.material.emissive = new Color(0x18a86c); m.material.emissiveIntensity = 0; mac.add(m); special[name] = { m, on: 0 };
      } else caps.push(cap.translate(x, T - 0.004, z));
      g.font = `500 ${label.length > 1 && !/[◀▲▶]/.test(label) ? 27 : /[◀▲▶]/.test(label) ? 22 : 46}px "Instrument Sans",system-ui`;
      g.fillText(label, (u + wide / 2) * px, (j + 0.5) * px + 2); u += wide;
    }
  });
  mac.add(new Mesh(mergeGeometries(caps), black));
  const ink = new CanvasTexture(legends); ink.colorSpace = SRGBColorSpace; ink.anisotropy = 8;
  flat(new PlaneGeometry(keysW, keysD), T + 0.0195, KEYS_Z + keysD / 2, new MeshBasicMaterial({ map: ink, transparent: true, opacity: 0.85, depthWrite: false }));
  // Speaker holes beside the keys.
  const holes = document.createElement('canvas'); holes.width = 64; holes.height = 512; const hg = holes.getContext('2d'); hg.fillStyle = '#0a0f0c';
  for (let y = 4; y < 512; y += 8) for (let x = 4 + (y % 16 ? 4 : 0); x < 64; x += 8) { hg.beginPath(); hg.arc(x, y, 1.9, 0, 7); hg.fill(); }
  const dots = new CanvasTexture(holes); dots.anisotropy = 8;
  for (const s of [-1, 1]) flat(new PlaneGeometry(0.1, 0.96), T + 0.0008, KEYS_Z + keysD / 2, new MeshBasicMaterial({ map: dots, transparent: true, opacity: 0.75, depthWrite: false })).position.x = s * (keysW / 2 + 0.115);

  // The trackpad: a thin groove, a sheet of glass, and on it the finger and its rings.
  flat(new ShapeGeometry(rounded(PAD[0] + 0.014, PAD[1] + 0.014, 0.062), 12), T + 0.0006, PAD_Z, new MeshBasicMaterial({ color: 0x3a3d40 }));
  flat(new ShapeGeometry(rounded(PAD[0], PAD[1], 0.055), 12), T + 0.0012, PAD_Z, new MeshPhysicalMaterial({ color: 0xa9adb1, metalness: 0.85, roughness: 0.42, clearcoat: 0.6, clearcoatRoughness: 0.25 }));
  const never = () => Array.from({ length: TAPS }, () => new Vector4(0, 0, -1, 1));
  const padTaps = never(), floorTaps = never();
  const finger = { x: 0, y: 0, on: 0, down: 0, two: 0 };
  const touch = new ShaderMaterial({
    transparent: true, depthWrite: false, uniforms: { taps: { value: padTaps }, size: { value: new Vector2(...PAD) }, at: { value: new Vector2() }, on: { value: 0 }, down: { value: 0 }, two: { value: 0 } },
    vertexShader: 'varying vec2 v;uniform vec2 size;void main(){v=(uv-.5)*size*vec2(1.,-1.);gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}',
    fragmentShader: `varying vec2 v;uniform vec2 size,at;uniform float on,down,two;${WAVES}
      float tip(vec2 c){float d=length(v-c),r=mix(.074,.06,down);return smoothstep(r,r-.012,d)*(.62+.38*down)+exp(-d*d*mix(110.,55.,down))*(.28+.4*down);}
      void main(){vec3 w=waves(v,.72,.055);float f=max(tip(at-vec2(.085*two,0.)),tip(at+vec2(.085*two,0.))*step(.01,two))*on;
        float edge=smoothstep(0.,.05,min(size.x*.5-abs(v.x),size.y*.5-abs(v.y)));float shine=dot(w.xy,normalize(vec2(-.5,-.85)));
        float lit=max(shine,0.)*1.1*edge,dark=max(-shine,0.)*.6*edge;vec3 tip3=mix(vec3(.13,.14,.15),vec3(.02,.42,.26),down);
        float o=max(f*.9,max(lit,dark));vec3 c=(tip3*f*.9+vec3(1.)*lit+vec3(.10,.16,.14)*dark)/max(f*.9+lit+dark,.001);gl_FragColor=vec4(c,clamp(o,0.,1.));
      }`,
  });
  flat(new PlaneGeometry(...PAD), T + 0.0025, PAD_Z, touch);

  // The lid turns around the hinge: upright at 0, closed at a quarter turn.
  const lid = new Group(); lid.position.set(0, T + 0.004, -D / 2 + 0.035); mac.add(lid);
  const back = new Mesh(slab(W, D - 0.035, 0.05, 0.14, 0.018), metal); back.rotation.x = Math.PI / 2; back.position.set(0, D / 2 - 0.0175, -0.05); lid.add(back);
  const bezel = new Mesh(new ShapeGeometry(rounded(W - 0.03, D - 0.065, 0.125), 16), new MeshPhysicalMaterial({ color: 0x030504, roughness: 0.22, clearcoat: 1, clearcoatRoughness: 0.05 }));
  bezel.position.set(0, D / 2 - 0.0175, 0.0006); lid.add(bezel);
  const hinge = new Mesh(slab(2.5, 0.06, 0.03, 0.015, 0.006, 4), new MeshStandardMaterial({ color: 0x0b0f0d, roughness: 0.6 })); hinge.position.set(0, T - 0.012, -D / 2 + 0.03); mac.add(hinge);
  const screenY = D - 0.095 - SCREEN[1] / 2;

  // Recordings. The poster shows until the film moves.
  const loader = new TextureLoader(), webm = document.createElement('video').canPlayType('video/webm; codecs="av01.0.08M.08"');
  const clips = Object.fromEntries(Object.entries(CLIPS).map(([name, c]) => {
    const video = Object.assign(document.createElement('video'), { muted: true, loop: true, playsInline: true, preload: name === 'taps' ? 'auto' : 'none', src: c.file + (webm ? '.webm' : '.mp4') });
    const film = new VideoTexture(video); film.colorSpace = NoColorSpace; film.minFilter = LinearFilter; film.generateMipmaps = false;
    const poster = loader.load(c.poster, () => { if (name === 'taps') onReady?.(); }); poster.colorSpace = NoColorSpace;
    return [name, { ...c, video, film, poster, last: 0 }];
  }));
  const picture = c => c.video.readyState >= 2 && !still ? c.film : c.poster;
  const u = { a: { value: clips.taps.poster }, b: { value: clips.taps.poster }, blend: { value: 0 }, bright: { value: 0 }, drawn: { value: new Vector2() } };
  const screen = new Mesh(new PlaneGeometry(...SCREEN), new ShaderMaterial({
    uniforms: u, vertexShader: 'varying vec2 v;varying vec3 eye,n;void main(){v=uv;vec4 m=modelMatrix*vec4(position,1.);eye=cameraPosition-m.xyz;n=mat3(modelMatrix)*vec3(0.,0.,1.);gl_Position=projectionMatrix*viewMatrix*m;}',
    fragmentShader: `varying vec2 v;varying vec3 eye,n;uniform float bright;${FILM}
      float box(vec2 p,vec2 h,float r){vec2 q=abs(p)-h+r;return length(max(q,0.))+min(max(q.x,q.y),0.)-r;}
      void main(){vec2 p=(v-.5)*vec2(${SCREEN.join(',')});float e=fwidth(p.x);
        vec3 c=film(v)*bright;
        c*=1.-smoothstep(e,-e,box(p-vec2(0.,${SCREEN[1] / 2}),vec2(.337,.118),.035));
        float sheen=pow(1.-abs(dot(normalize(eye),normalize(n))),3.)*.25+smoothstep(.35,.0,abs(p.x*.8+p.y-1.15))*.018;
        gl_FragColor=vec4(c+sheen,smoothstep(e,-e,box(p,vec2(${SCREEN[0] / 2},${SCREEN[1] / 2}),.06)));}`, transparent: true,
  }));
  screen.position.set(0, screenY, 0.0016); lid.add(screen);

  // The floor: pale glass, in the page's own color. It mirrors the screen, and the rings bend what it mirrors.
  const floor = new Mesh(new PlaneGeometry(24, 24), new ShaderMaterial({
    transparent: true, depthWrite: false, blending: CustomBlending, blendSrc: OneFactor, blendDst: OneMinusSrcAlphaFactor,
    uniforms: { ...u, taps: { value: floorTaps }, origin: { value: new Vector3() }, right: { value: new Vector3() }, up: { value: new Vector3() }, turn: { value: 0 } },
    vertexShader: 'varying vec3 p;void main(){p=(modelMatrix*vec4(position,1.)).xyz;gl_Position=projectionMatrix*viewMatrix*vec4(p,1.);}',
    fragmentShader: `varying vec3 p;uniform float bright,turn;${FILM}uniform vec3 origin,right,up;${WAVES}
      float box(vec2 q,vec2 h,float r){q=abs(q)-h+r;return length(max(q,0.))+min(max(q.x,q.y),0.)-r;}
      void main(){vec3 w=waves(p.xz,5.2,.34);vec3 n=normalize(vec3(-w.x*.16,1.,-w.y*.16)),e=normalize(p-cameraPosition),r=reflect(e,n);
        float far=length(p.xz-vec2(0.,.4)),fade=exp(-far*far*.045),mirror=0.;vec3 c=vec3(0.);
        vec3 plane=cross(right,up);float k=dot(origin-p,plane)/dot(r,plane);
        if(k>0.){vec3 q=p+r*k-origin;vec2 t=vec2(dot(q,right)/${SCREEN[0]}+.5,dot(q,up)/${SCREEN[1]}+.5);float soft=.012+.02*far;
          float m=smoothstep(soft,-soft,box(t-.5,vec2(.5),.03));
          if(m>.001){vec3 f=vec3(0.);for(int i=0;i<7;i++){float g=float(i)*2.4;f+=film(clamp(t+vec2(cos(g),sin(g))*soft*sqrt(float(i)/6.),0.,1.));}
            mirror=m*bright*.07*fade;c=f/7.*mirror;}}
        float shine=dot(w.xy,normalize(vec2(-.45,-.9))),light=clamp(max(shine,0.)*1.5*fade,0.,1.),dim=max(-shine,0.)*.5*fade;
        vec2 l=mat2(cos(turn),sin(turn),-sin(turn),cos(turn))*p.xz;float d=box(l,vec2(${W / 2},${D / 2}),.14);
        float shade=.26*exp(-max(d,0.)*2.8)+.42*exp(-max(d,0.)*14.);float dark=1.-(1.-shade)*(1.-dim);
        c=mix(c,vec3(.05,.07,.10)*dark,1.-mirror)+vec3(1.)*light*.9;float o=1.-(1.-mirror)*(1.-dark)*(1.-light*.9);
        gl_FragColor=vec4(min(c,vec3(o)),o);}`,
  }));
  floor.rotation.x = -Math.PI / 2; floor.renderOrder = 1; /* after the Mac, so hidden glass costs nothing */ scene.add(floor);

  // Where the camera stands for each part of the page. shift moves the Mac aside to make room for the words.
  const wide = [
    { from: [0, 0.3, 1], far: 8.3, look: [0, 0.75, 0], shift: [0, -0.31], turn: 0, clip: 'taps' },
    { from: [-0.1, 0.62, 1], far: 7.7, look: [0, 0.8, 0.2], shift: [0.19, -0.045], turn: 0.3, clip: 'taps' },
    { from: [0.12, 0.2, 1], far: 7.3, look: [0, 0.92, 0], shift: [-0.185, 0], turn: -0.2, clip: 'cut' },
    { from: [-0.12, 0.17, 1], far: 7.2, look: [0, 0.94, 0], shift: [0.185, 0], turn: 0.2, clip: 'menu' },
    { from: [0.1, 0.36, 1], far: 7.3, look: [0, 0.85, 0.1], shift: [-0.185, 0], turn: -0.24, clip: 'path' },
  ];
  const tall = wide.map((s, i) => ({ ...s, shift: [0, i ? 0.17 : -0.2], turn: s.turn * 0.5, far: s.far * (i ? 0.98 : 0.95) }));
  const mix = (a, b, k) => a + (b - a) * k, ease = x => x * x * (3 - 2 * x), clamp = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
  const damp = (a, b, speed, dt) => mix(a, b, 1 - Math.exp(-speed * dt));

  let w = 0, h = 0, ratio = 1;
  const resize = () => { w = canvas.clientWidth; h = canvas.clientHeight; if (w && h) { renderer.setPixelRatio(Math.min(devicePixelRatio, 1.75) * ratio); renderer.setSize(w, h, false); camera.aspect = w / h; } };
  const sizes = new ResizeObserver(resize); sizes.observe(canvas); resize();

  const ring = (list, x, y, power = 1) => { list.pop(); list.unshift(new Vector4(x, y, 0, power)); };
  const ray = new Raycaster(), ground = new Plane(new Vector3(0, 1, 0), 0), hit = new Vector3(), mouse = { x: 0, y: 0 }, lean = { x: 0, y: 0 };
  const point = new Vector3();
  let current = 'taps', before = 'taps', change = 1, p = progress(), open = still ? 1 : 0, started = 0, then = 0, slow = 0, settled = false, running = false;

  function play(name) { for (const k in clips) { const v = clips[k].video; if (k === name && !still) v.play().catch(() => {}); else if (!v.paused) v.pause(); } }

  // Play the trackpad and the keys along with the film.
  function follow(c, dt) {
    const t = c.video.currentTime, from = t < c.last ? -1 : c.last; c.last = t;
    const path = c.path; let there = 0;
    if (path && t <= path.at(-1)[0] + 0.6) {
      const i = Math.max(0, path.findLastIndex(q => q[0] <= t)), q = path[i], n = path[Math.min(i + 1, path.length - 1)], k = n[0] > q[0] ? ease(clamp((t - q[0]) / (n[0] - q[0]))) : 0;
      finger.x = (mix(q[1], n[1], k) - 0.5) * PAD[0] * 0.8; finger.y = (mix(q[2], n[2], k) - 0.5) * PAD[1] * 0.74; there = 1;
      const next = c.taps.find(a => a[0] + 0.12 > t); finger.two = damp(finger.two, next?.[1] === 2 && next[0] - t < 0.5 ? 1 : 0, 14, dt);
      const pressed = c.taps.some(a => t > a[0] - 0.09 && t < a[0]) || c.hold?.some(a => t > a[0] - 0.05 && t < a[1]);
      const between = c.taps.some(a => t >= a[0] && t < a[0] + 0.45) && !pressed;
      finger.down = damp(finger.down, pressed ? 1 : 0, 26, dt); there = between ? 0.15 : 1;
      for (const [at, n2] of c.taps) if (at > from && at <= t && t - at < 0.4) for (const s of n2 === 2 ? [-1, 1] : [0]) {
        ring(padTaps, finger.x + s * 0.085, finger.y);
        point.set(finger.x + s * 0.3, 0, PAD_Z + finger.y); mac.localToWorld(point); ring(floorTaps, point.x, point.z, n2 === 2 ? 0.7 : 1);
      }
    }
    finger.on = damp(finger.on, there, 16, dt);
    const lit = c.keys?.find(q => t >= q[0] && t < q[1] - 0.25)?.[2].split(' ') ?? [];
    for (const name in special) { const k = special[name]; k.on = damp(k.on, lit.includes(name) ? 1 : 0, 18, dt); }
  }

  function frame(now) {
    const dt = Math.min(0.05, (now - then) / 1000 || 0.016); then = now; started ||= now;
    // A Mac that can't keep up gets fewer pixels, not fewer frames. If that doesn't help (Low Power Mode caps the rate), it gets them back.
    if (!settled && now - started > 2500 && dt < 0.05) { slow = dt > 0.024 ? slow + 1 : Math.max(0, slow - 1); if (slow > 60) { settled = ratio < 1; ratio = settled ? 1 : 0.65; slow = 0; resize(); } }
    const goal = progress(); p = still ? Math.round(goal) : Math.abs(goal - p) > 1.5 ? goal : damp(p, goal, 9, dt); onMove(p);
    if (!still) open = damp(open, now - started > 250 ? 1 : 0, 2.6, dt);
    const shots = w / h <= 1 ? tall : wide, i = Math.min(shots.length - 2, Math.floor(p)), k = ease(clamp((p - i - 0.3) / 0.4)), A = shots[i], B = shots[i + 1];
    const wanted = (k > 0.5 ? B : A).clip;
    if (wanted !== current) { before = current; current = wanted; change = 0; clips[current].video.currentTime = 0; clips[current].last = 0; play(current); }
    change = Math.min(1, change + dt / 0.45);
    u.a.value = picture(clips[before]); u.b.value = picture(clips[current]); u.blend.value = ease(change); u.drawn.value.set(before === 'taps' ? 0 : 1, current === 'taps' ? 0 : 1); u.bright.value = clamp((open - 0.25) / 0.5);
    follow(clips[current], dt);

    // Beside the words, a window squarer than 16:10 needs a smaller Mac, or it grows into them.
    const far = s => s.far * Math.max(1, (shots === tall || s === wide[0] ? 1.02 : 1.6) / camera.aspect);
    lean.x = damp(lean.x, mouse.x, 4, dt); lean.y = damp(lean.y, mouse.y, 4, dt);
    mac.rotation.y = mix(A.turn, B.turn, k) + lean.x * 0.05; lid.rotation.x = mix(Math.PI / 2 - 0.004, -0.33, open);
    point.set(...A.from.map((v, n) => mix(v, B.from[n], k))); point.y -= lean.y * 0.05; point.normalize().multiplyScalar(mix(far(A), far(B), k));
    const look = A.look.map((v, n) => mix(v, B.look[n], k)); camera.position.set(point.x + look[0], point.y + look[1], point.z + look[2]); camera.lookAt(...look);
    camera.setViewOffset(w, h, -mix(A.shift[0], B.shift[0], k) * w, mix(A.shift[1], B.shift[1], k) * h, w, h);

    for (const list of [padTaps, floorTaps]) for (const q of list) if (q.z >= 0) q.z = q.z > 4 ? -1 : q.z + dt;
    touch.uniforms.at.value.set(finger.x, finger.y); touch.uniforms.on.value = finger.on; touch.uniforms.down.value = finger.down; touch.uniforms.two.value = finger.two;
    for (const name in special) { const q = special[name]; q.m.position.y = T - 0.004 - 0.01 * q.on; q.m.material.emissiveIntensity = 0.85 * q.on; }
    scene.updateMatrixWorld();
    const f = floor.material.uniforms, e = screen.matrixWorld.elements; f.origin.value.setFromMatrixPosition(screen.matrixWorld); f.right.value.set(e[0], e[1], e[2]).normalize(); f.up.value.set(e[4], e[5], e[6]).normalize(); f.turn.value = mac.rotation.y;
    renderer.render(scene, camera);
  }
  const run = on => { if (on === running) return; running = on; then = 0; renderer.setAnimationLoop(on ? frame : null); on ? play(current) : play(null); };
  const seen = new IntersectionObserver(([e]) => run(e.isIntersecting)); seen.observe(canvas);
  const move = e => { if (e.pointerType === 'mouse' && !still) { mouse.x = e.clientX / innerWidth * 2 - 1; mouse.y = e.clientY / innerHeight * 2 - 1; } };
  addEventListener('pointermove', move, { passive: true });
  return {
    // A click anywhere on the scene sends a wave over the floor.
    tap(x, y) {
      if (still) return; const box = canvas.getBoundingClientRect(); ray.setFromCamera(new Vector2((x - box.left) / w * 2 - 1, 1 - (y - box.top) / h * 2), camera);
      if (ray.ray.intersectPlane(ground, hit) && hit.length() < 12) ring(floorTaps, hit.x, hit.z, 1.2);
    },
    stop() { run(false); seen.disconnect(); sizes.disconnect(); removeEventListener('pointermove', move); renderer.dispose(); },
  };
}

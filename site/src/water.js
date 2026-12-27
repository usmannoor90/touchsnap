// A picture under water that answers taps, with rings in the color you pick: the wallpaper, or what paint(g, width, height) draws.
import { CanvasTexture, Color, Mesh, NoColorSpace, OrthographicCamera, PlaneGeometry, Scene, ShaderMaterial, Vector2, Vector4, WebGLRenderer } from 'three';
import { TAPS, WAVES } from './waves.js';
import { WALLPAPER } from './draw.jsx';

export default function mountWater(canvas, paint) {
  const renderer = new WebGLRenderer({ canvas }), scene = new Scene(), camera = new OrthographicCamera(-1, 1, 1, -1, 0, 1);
  const picture = Object.assign(document.createElement('canvas'), { width: 1280, height: 800 }), g = picture.getContext('2d'), sky = g.createLinearGradient(0, 0, 1280, 800);
  sky.addColorStop(0, '#F7E3B4'); sky.addColorStop(0.5, '#A9D3EE'); sky.addColorStop(1, '#4F8FD0'); g.fillStyle = sky; g.fillRect(0, 0, 1280, 800); g.scale(8, 8); g.globalAlpha = 0.9;
  for (const [color, d] of WALLPAPER) { g.fillStyle = color; g.fill(new Path2D(d)); }
  const map = new CanvasTexture(picture); map.colorSpace = NoColorSpace;
  const taps = Array.from({ length: TAPS }, () => new Vector4(0, 0, -1, 1)), uniforms = { taps: { value: taps }, map: { value: map }, size: { value: new Vector2(1, 1) }, tint: { value: new Color() } };
  scene.add(new Mesh(new PlaneGeometry(2, 2), new ShaderMaterial({
    uniforms, vertexShader: 'varying vec2 v;void main(){v=uv;gl_Position=vec4(position.xy,0.,1.);}',
    fragmentShader: `varying vec2 v;uniform sampler2D map;uniform vec2 size;uniform vec3 tint;${WAVES}
      void main(){vec2 p=vec2(v.x,1.-v.y)*size;vec3 w=waves(p,.95,.05);vec3 c=texture2D(map,v+vec2(-w.x,w.y)*.06/size).rgb;
        float shine=dot(w.xy,normalize(vec2(-.6,-.8)));c=mix(c,tint,clamp(w.z*.75,0.,.8));c+=max(shine,0.)*.5-max(-shine,0.)*.22;gl_FragColor=vec4(c,1.);}`,
  })));
  let then = 0, running = false;
  const frame = now => {
    const dt = Math.min(0.05, (now - then) / 1000); then = now; let busy = false;
    for (const t of taps) if (t.z >= 0) { t.z = t.z > 3.2 ? -1 : t.z + dt; busy = true; }
    renderer.render(scene, camera); if (!busy) { running = false; renderer.setAnimationLoop(null); }
  };
  const wake = () => { if (!running) { running = true; then = performance.now(); renderer.setAnimationLoop(frame); } };
  const sizes = new ResizeObserver(() => { const w = canvas.clientWidth, h = canvas.clientHeight; renderer.setPixelRatio(Math.min(devicePixelRatio, 2)); renderer.setSize(w, h, false); if (paint) { picture.width = canvas.width; picture.height = canvas.height; paint(g, picture.width, picture.height); map.dispose(); map.needsUpdate = true; } uniforms.size.value.set(w / 420, h / 420); wake(); });
  sizes.observe(canvas);
  return {
    color(hex) { uniforms.tint.value.setStyle(hex).convertLinearToSRGB(); },
    // x and y from 0 to 1.
    tap(x, y, two, power = 1) { const s = uniforms.size.value; for (const k of two ? [-0.07, 0.07] : [0]) { taps.pop(); taps.unshift(new Vector4(x * s.x + k, y * s.y, 0, power)); } wake(); },
    stop() { sizes.disconnect(); renderer.dispose(); },
  };
}

export const TAPS = 6;

// Rings that move like water: slowed by drag, never a perfect circle, crests running through the wave.
export const WAVES = `uniform vec4 taps[${TAPS}];
vec3 waves(vec2 p,float reach,float width){vec2 bend=vec2(0.);float lit=0.;
  for(int i=0;i<${TAPS};i++){float t=taps[i].z;if(t<0.||t>3.2)continue;vec2 k=p-taps[i].xy;float r=length(k);
    float a=atan(k.y,k.x)+taps[i].x*7.;r-=(sin(a)*.5+sin(a*2.+1.)*.4+sin(a*3.+2.)*.2)*min(r,reach*.6)*.04;
    float x=(r-reach*(1.-exp(-1.15*t)))/(width*(1.+.9*t));
    float w=exp(-x*x*(x>0.?1.5:.55))*exp(-t*1.25)*smoothstep(3.2,2.,t)*taps[i].w;
    bend+=k/max(length(k),.001)*sin(x*3.4-t*3.)*w;lit+=w;}
  return vec3(bend,lit);}`;

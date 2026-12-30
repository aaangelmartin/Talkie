(function(){
const P={mic:'<rect x="6" y="2" width="4" height="7.5" rx="2"/><path d="M3.5 7.5a4.5 4.5 0 0 0 9 0M8 12v2"/>',check:'<path d="M3 8.5l3.2 3.2L13 5"/>',x:'<path d="M4 4l8 8M12 4l-8 8"/>',ret:'<path d="M13 4v4.5H4M6.5 6L4 8.5 6.5 11"/>',copy:'<rect x="5.5" y="5.5" width="8" height="8" rx="1.5"/><path d="M10.5 3.5h-7a1 1 0 0 0-1 1v6"/>',undo:'<path d="M3 6.5h6.5a3.3 3.3 0 0 1 0 6.5H6M5.5 4L3 6.5 5.5 9"/>',warn:'<path d="M8 2.5l6 11H2zM8 7v3M8 12v.1"/>',down:'<path d="M5 6.5l3 3 3-3"/>',book:'<path d="M3 3h4a1.5 1.5 0 0 1 1 1.5V13a2 2 0 0 0-1.500-1H3zM13 3H9.500A1.500 1.500 0 0 0 8 4.500V13a2 2 0 0 1 1.500-1H13z"/>',hist:'<circle cx="8" cy="8" r="5.500"/><path d="M8 5v3.200l2 1.300"/>',gear:'<circle cx="8" cy="8" r="2.200"/><path d="M8 2v1.800M8 12.200V14M2 8h1.800M12.200 8H14M3.800 3.800l1.200 1.200M11 11l1.200 1.200M12.200 3.800L11 5M5 11l-1.200 1.200"/>',bt:'<path d="M5 5.500l6 5L8 13V3l3 2.500-6 5"/>'};
const icon=n=>'<svg class="i" viewBox="0 0 16 16" aria-hidden="true">'+P[n]+'</svg>';
const W=[.2,.35,.6,.9,.7,1,.8,.55,.85,.65,.95,.75,.5,.7,.4,.6,.3,.2];
/* meter: 18 voice bars growing from the centre */
function meter(el,live){const N=18;el.setAttribute('viewBox','0 0 88 24');if(el.classList.contains('big'))el.setAttribute('preserveAspectRatio','xMidYMid meet');el.innerHTML=W.map((v,i)=>'<rect x="'+(i*5)+'" width="2.500" rx="1.250"/>').join('');const d=[...el.children];
 const draw=k=>d.forEach((q,i)=>{const v=k(i),h=Math.max(2.5,v*23);q.setAttribute('height',h);q.setAttribute('y',12-h/2);q.style.fill=v>.12?'var(--ink)':'var(--glass-off)'});
 draw(i=>W[i]);if(!live)return;const m=matchMedia('(prefers-reduced-motion: reduce)');let id=0,t=0;
 const go=()=>{clearInterval(id);if(m.matches)return draw(i=>W[i]);id=setInterval(()=>{t++;draw(i=>Math.abs(Math.sin(t*.5+i*.8)*Math.sin(t*.19+i*.33))*(.45+.55*Math.sin((i+.5)/N*Math.PI)))},80)};m.addEventListener('change',go);go()}
/* sounds: contacts [start s, pitch, gain] and static [start s, length s, from Hz, to Hz, gain]. Same parts as Tone.samples() */
const S={press:[[0,1,1],[.019,1.7,.55]],start:[[0,.05,1500,1500,.5],[.05,1.7,.6]],done:[[0,.07,1500,1100,.45],[.066,1.25,.8]],sent:[[0,1,.8],[.02,.13,500,2600,.5],[.15,1.6,1]],cancel:[[0,1,.8],[.085,.62,.9]],error:[[0,.55,1],[.14,.55,1]]};
let ac;function sound(n){ac=ac||new(window.AudioContext||webkitAudioContext)();ac.resume();const R=48000,b=ac.createBuffer(1,R*.29,R),m=b.getChannelData(0);let peak=0;
 S[n].forEach(q=>{let l=0,d=0;const pass=(x,c,w)=>{const f=2*Math.sin(Math.PI*Math.min(c,7000)/R);l+=f*d;d+=f*(x-l-w*d);return d*w},r=()=>Math.random()*2-1,a=q[0]*R|0;
  if(q.length==3)for(let i=0;i<R*.06&&a+i<m.length;i++){const t=i/R;m[a+i]+=q[2]*Math.min(1,t/.0004)*(1.5*pass(r(),2100*q[1],.9)*Math.exp(-t*150)+.5*Math.sin(2*Math.PI*165*q[1]*t)*Math.exp(-t*75))}
  else{const c=q[1]*R|0;for(let i=0;i<c&&a+i<m.length;i++)m[a+i]+=q[4]*Math.min(1,Math.min(i,c-i)/190)*pass(r(),q[2]*(q[3]/q[2])**(i/c),.7)}});
 m.forEach(v=>peak=Math.max(peak,Math.abs(v)));m.forEach((v,i)=>m[i]=v/peak*.2);const o=ac.createBufferSource();o.buffer=b;o.connect(ac.destination);o.start()}
const head=(on,s)=>'<div class="t-head"><i class="t-light'+(on?' rec':'')+'"></i><span>Talkie</span><i class="t-light '+s+'"></i></div>';
const pill=o=>'<div class="t-pill" role="status">'+head(o.on,o.link?'link':o.off?'':'ready')+'<div class="t-face"><span class="t-glass">'+(o.meter?'<svg class="t-meter" data-live="'+o.meter+'"></svg>':'')+(o.icon?icon(o.icon):'')+'<span>'+o.text+'</span>'+(o.time?'<span class="t">'+o.time+'</span>':'')+'</span><button class="t-talk'+(o.busy?'':' can')+'" aria-label="'+(o.on?'Stop':'Talk')+'"></button></div></div>';
function init(root){(root||document).querySelectorAll('.t-meter').forEach(e=>meter(e,+(e.dataset.live||0)));(root||document).querySelectorAll('[data-i]').forEach(e=>{e.innerHTML=icon(e.dataset.i)+e.innerHTML});(root||document).querySelectorAll('.t-switch').forEach(e=>e.onclick=()=>e.setAttribute('aria-checked',e.getAttribute('aria-checked')!='true'))}
window.Talkie={icon,head,meter,sound,pill,init,sounds:S};
})();

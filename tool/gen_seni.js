// Lukisan semua tema (assets/seni), digambar seluruhnya dari kode ini. Bagian
// tema Lukisan Jepang ada di seni_jepang.js, dan Batik Jawa di seni_jawa.js.
//   node tool/gen_seni.js [awalan]   perlu paket playwright (Chromium)
// [awalan] membatasi berkas yang dibuat, misalnya kertas-sampul-pagi.
// Halaman: <kertas|malam|ukiyo|sumi|sogan|kelir>-hp dan -lebar; sampul kartu utama: -sampul, dengan
// -pagi, -siang, -sore, -malam untuk waktu selain bawaannya.
// Halaman dibuat kalem karena ada teks langsung di atasnya; test/v163_test.dart
// mengukur kontrasnya.
function rng(s){return()=>{s|=0;s=s+0x6D2B79F5|0;let t=Math.imul(s^s>>>15,1|s);t=t+Math.imul(t^t>>>7,61|t)^t;return((t^t>>>14)>>>0)/4294967296}}
const f=n=>n.toFixed(1);
function smooth(p){let d=`M${f(p[0][0])},${f(p[0][1])}`;for(let i=0;i<p.length-1;i++){const a=p[Math.max(0,i-1)],b=p[i],c=p[i+1],e=p[Math.min(p.length-1,i+2)];d+=`C${f(b[0]+(c[0]-a[0])/6)},${f(b[1]+(c[1]-a[1])/6)} ${f(c[0]-(e[0]-b[0])/6)},${f(c[1]-(e[1]-b[1])/6)} ${f(c[0])},${f(c[1])}`}return d}
let uid=0;
const lin=(stops,v=true)=>{const id='g'+uid++;return[id,`<linearGradient id="${id}" x1="0" y1="0" x2="${v?0:1}" y2="${v?1:0}">${stops.map(([o,c,a=1])=>`<stop offset="${o}" stop-color="${c}" stop-opacity="${a}"/>`).join('')}</linearGradient>`]};
const rad=(stops)=>{const id='g'+uid++;return[id,`<radialGradient id="${id}">${stops.map(([o,c,a=1])=>`<stop offset="${o}" stop-color="${c}" stop-opacity="${a}"/>`).join('')}</radialGradient>`]};

// Kabut tipis di bagian halaman yang dilewati teks saat digulir.
function haze(W,H,c,a,y0,y1){const [g,gd]=lin([[0,c,0],[.04,c,a],[.93,c,a],[1,c,0]]);return `<defs>${gd}</defs><rect y="${y0}" width="${W}" height="${y1-y0}" fill="url(#${g})"/>`}
// Kabut pagi yang menebal ke bawah, tanpa garis tepi.
function mist(W,c,a,y0,y1){const [g,gd]=lin([[0,c,0],[.55,c,a],[1,c,a]]);return `<defs>${gd}</defs><rect y="${y0}" width="${W}" height="${y1-y0}" fill="url(#${g})"/>`}
// ---------- MALAM ----------
function moon(x,y,r){
 const [h,hd]=rad([[.45,'#ffd58a',.55],[.7,'#e9a95a',.16],[1,'#e9a95a',0]]);
 const [m,md]=rad([[0,'#ffe9b8'],[.7,'#f2c67c'],[1,'#d99a4e']]);
 const id='c'+uid++;
 return `<defs>${hd}${md}<clipPath id="${id}"><circle cx="${x}" cy="${y}" r="${r}"/></clipPath></defs>
 <circle cx="${x}" cy="${y}" r="${r*2.1}" fill="url(#${h})"/><circle cx="${x}" cy="${y}" r="${r}" fill="url(#${m})"/>
 <g clip-path="url(#${id})"><rect x="${x-r}" y="${y-r}" width="${2*r}" height="${2*r}" filter="url(#crater)" opacity=".55"/></g>
 <circle cx="${x}" cy="${y}" r="${r}" fill="none" stroke="#ffedc4" stroke-opacity=".7" stroke-width="1"/>`}
function hill(W,H,y,peaks,cols,o={}){const q=o.calm?.42:1;
 // peaks: [x, tinggi, lebar]; garis marmer mengikuti bentuknya
 const top=x=>y-peaks.reduce((s,[px,h,w])=>s+h*Math.exp(-(((x-px)/w)**2)),0)+Math.sin(x*.03+y)*3;
 const line=(k)=>{const p=[];for(let x=-20;x<=W+20;x+=14){const t=top(x);p.push([x,t+k*(16+10*Math.sin(x*.012+k*.35+y))+Math.sin(x*.025+k*.8)*k*1.6])}return p};
 const [g,gd]=lin([[0,cols[0]],[1,cols[1]]]);const id='c'+uid++;
 const d=smooth(line(0))+`L${W+20},${H+20}L-20,${H+20}Z`;
 let s=`<defs>${gd}<clipPath id="${id}"><path d="${d}"/></clipPath></defs><path d="${d}" fill="url(#${g})"/><g clip-path="url(#${id})" fill="none">`;
 const n=o.n??9;for(let k=n;k>=1;k--){const kk=k*(o.gap??.55);s+=`<path d="${smooth(line(kk))}" stroke="${k%3==0?(o.gold??'#d9a860'):(k%2?cols[2]:cols[1])}" stroke-width="${k%3==0?.9:(k%2?5:3)}" stroke-opacity="${k%3==0?(.75*(1-k/(n+4))*q).toFixed(2):.5}"/>`}
 return s+`</g><path d="${smooth(line(0))}" fill="none" stroke="${o.gold??'#e6b871'}" stroke-width="1.2" stroke-opacity="${(o.edge??.9)*(o.calm?.5:1)}"/>`}
function flower(x,y,r,rot,seed=1){
 const R=rng(seed*97+7);const [g,gd]=rad([[0,'#c9485f'],[.35,'#ea8f98'],[.8,'#f9c9c8'],[1,'#fde4de']]);
 // gradien radial memakai lingkaran satuan r
 let s=`<defs><radialGradient id="${g}" gradientUnits="userSpaceOnUse" cx="0" cy="0" r="${r}"><stop offset="0" stop-color="#bf3d57"/><stop offset=".35" stop-color="#e98592"/><stop offset=".85" stop-color="#f8c2c3"/><stop offset="1" stop-color="#fde2dc"/></radialGradient></defs><g transform="translate(${f(x)},${f(y)}) rotate(${rot}) scale(1,${(.82+R()*.18).toFixed(2)})">`;
 for(let i=0;i<5;i++)s+=`<path transform="rotate(${i*72+R()*6})" d="M0,0C${-.62*r},${-.25*r} ${-.62*r},${-.95*r} ${-.13*r},${-r}L0,${-.86*r}L${.13*r},${-r}C${.62*r},${-.95*r} ${.62*r},${-.25*r} 0,0Z" fill="url(#${g})" stroke="#fff0ea" stroke-opacity=".55" stroke-width="${r*.03}"/>`;
 for(let i=0;i<11;i++){const a=i/11*6.28+R()*.3,l=r*(.26+R()*.16);s+=`<path d="M0,0L${f(Math.cos(a)*l)},${f(Math.sin(a)*l)}" stroke="#ffd9a0" stroke-width="${r*.025}"/><circle cx="${f(Math.cos(a)*l)}" cy="${f(Math.sin(a)*l)}" r="${r*.045}" fill="#ffd27a"/>`}
 return s+`<circle r="${r*.09}" fill="#e8a24e"/></g>`}
const petal=(x,y,r,a)=>`<path transform="translate(${x},${y}) rotate(${a})" d="M0,0C${r*.5},${-r*.6} ${r*1.5},${-r*.5} ${r*1.9},0C${r*1.4},${r*.45} ${r*.5},${r*.4} 0,0Z" fill="#f3a9ae" stroke="#ffdcd6" stroke-width=".5"/>`;
function sakura(x,y,s,flip=1){ // cabang dari kiri atas
 const limb=(p,w)=>{let o='';for(let i=0;i<p.length-1;i++){const k=1-i/(p.length);o+=`<path d="M${p[i]}L${p[i+1]}" stroke="#2a1a1c" stroke-width="${w*k}" stroke-linecap="round"/><path d="M${p[i][0]},${p[i][1]-w*k*.25}L${p[i+1][0]},${p[i+1][1]-w*k*.2}" stroke="#a9713f" stroke-opacity=".75" stroke-width="${Math.max(.5,w*k*.12)}" stroke-linecap="round"/>`}return o};
 const curve=(a,b,c,n=12)=>[...Array(n+1)].map((_,i)=>{const t=i/n;return[+((1-t)**2*a[0]+2*t*(1-t)*b[0]+t*t*c[0]).toFixed(1),+((1-t)**2*a[1]+2*t*(1-t)*b[1]+t*t*c[1]).toFixed(1)]});
 let o=`<g transform="translate(${x},${y}) scale(${s*flip},${s})">`;
 o+=limb(curve([-10,78],[60,70],[185,28]),11)+limb(curve([70,66],[110,75],[165,82]),5)+limb(curve([40,71],[70,30],[120,8]),6)+limb(curve([10,76],[20,110],[62,138]),5)+limb(curve([120,52],[170,50],[212,62]),4);
 const fl=[[18,40,23],[62,18,20],[100,46,22],[44,70,19],[10,102,22],[52,122,18],[86,84,16],[132,24,17],[150,64,18],[186,30,14],[206,62,13],[120,4,14],[34,4,19],[76,142,12],[168,86,11],[8,8,18],[158,40,9],[112,74,10]];
 fl.forEach(([a,b,r],i)=>o+=flower(a,b,r,i*47,i+1));
 [[70,52],[176,52],[142,88],[30,142],[196,44]].forEach(([a,b])=>o+=`<circle cx="${a}" cy="${b}" r="4" fill="#e07f8d"/><circle cx="${a-1}" cy="${b-1}" r="1.6" fill="#ffd5d2"/>`);
 return o+'</g>'}
function pagoda(x,y,s){
 let o=`<g transform="translate(${x},${y}) scale(${s})">`;const [w,wd]=lin([[0,'#ffd98f'],[1,'#e58f3a']]);const [rf,rd]=lin([[0,'#46546b'],[1,'#141c2b']]);
 o+=`<defs>${wd}${rd}</defs><path d="M0,-150V-118" stroke="#e6b871" stroke-width="2"/><circle cy="-134" r="3" fill="#e6b871"/><circle cy="-125" r="4" fill="#e6b871"/>`;
 [[-92,34,20],[-54,42,24],[-12,50,28]].forEach(([t,w2,h])=>{
  o+=`<rect x="${-w2*.62}" y="${t}" width="${w2*1.24}" height="${h}" fill="#1b1a22"/>`;
  for(let i=0;i<5;i++)o+=`<rect x="${-w2*.55+i*w2*.225}" y="${t+5}" width="${w2*.17}" height="${h-9}" fill="url(#${w})" opacity="${i%2?.95:.75}"/>`;
  o+=`<path d="M${-w2*.7},${t+h}H${w2*.7}" stroke="#e6b871" stroke-width="1.4"/>`;
  o+=`<path d="M${-w2*1.25},${t+4}C${-w2*.8},${t} ${-w2*.5},${t-10} ${-w2*.2},${t-26}H${w2*.2}C${w2*.5},${t-10} ${w2*.8},${t} ${w2*1.25},${t+4}C${w2*.8},${t+9} ${-w2*.8},${t+9} ${-w2*1.25},${t+4}Z" fill="url(#${rf})" stroke="#e6b871" stroke-width="1"/>`;
  for(let i=-4;i<=4;i++)o+=`<path d="M${i*w2*.045},${t-25}Q${i*w2*.13},${t-8} ${i*w2*.25},${t+5}" stroke="#0c1220" stroke-opacity=".7" fill="none" stroke-width="1"/>`});
 return o+'</g>'}
const bird=(x,y,s)=>`<path transform="translate(${x},${y}) scale(${s})" d="M-12,-5C-7,-7 -3,-4 0,0C4,-6 9,-8 14,-6C9,-4 5,0 2,4C0,5 -2,4 -3,2C-5,-2 -8,-4 -12,-5Z" fill="#141820" stroke="#d9a860" stroke-width=".5"/>`;
function cloudN(x,y,s,op=.5){return `<g transform="translate(${x},${y}) scale(${s})" opacity="${op}" fill="#2b3548" stroke="#c99a5a" stroke-width="1"><path d="M-70,20C-90,10 -70,-8 -52,0C-50,-24 -14,-30 -4,-10C10,-28 44,-20 42,2C62,-6 84,8 66,20Z"/><path d="M-40,14C-44,0 -24,-10 -14,4M4,12C0,-6 26,-12 30,6" fill="none" stroke-opacity=".6"/></g>`}
function koi(x,y,s,rot,seed,flip=1){
 const R=rng(seed);const n=40,L=150;const spine=t=>[t*L,Math.sin(t*3.0)*-13];const wid=t=>t<.12?Math.sqrt(t/.12)*13+4:17*(1-((t-.12)/.88)**1.7)+3.2;
 const up=[],dn=[];for(let i=0;i<=n;i++){const t=i/n,[a,b]=spine(t);up.push([a,b-wid(t)]);dn.unshift([a,b+wid(t)*.92])}
 const body=smooth([...up,...dn])+'Z';const id='c'+uid++;const [g,gd]=lin([[0,'#fff6e8'],[.6,'#f3dfc6'],[1,'#b58d74']]);const [fg,fd]=lin([[0,'#fff3e2',.85],[1,'#f0c9a4',.2]],false);
 const fin=(d,rays)=>`<path d="${d}" fill="url(#${fg})" stroke="#ffe3bf" stroke-opacity=".7" stroke-width=".8"/>`+rays.map(r=>`<path d="${r}" fill="none" stroke="#fff" stroke-opacity=".45" stroke-width=".7"/>`).join('');
 const [tx,ty]=spine(1);
 let o=`<g transform="translate(${x},${y}) rotate(${rot}) scale(${s*flip},${s})"><defs>${gd}${fd}<clipPath id="${id}"><path d="${body}"/></clipPath></defs>`;
 o+=`<ellipse cx="80" cy="26" rx="84" ry="12" fill="#000" opacity=".35" filter="url(#soft)"/>`;
 o+=fin(`M${tx-6},${ty}C${tx+18},${ty-18} ${tx+44},${ty-40} ${tx+66},${ty-34}C${tx+52},${ty-16} ${tx+48},${ty-6} ${tx+40},${ty+2}C${tx+54},${ty+10} ${tx+64},${ty+24} ${tx+72},${ty+34}C${tx+40},${ty+34} ${tx+14},${ty+16} ${tx-6},${ty+4}Z`,[0,1,2,3].flatMap(i=>[`M${tx},${ty}Q${tx+24},${ty-10-i*3} ${tx+60-i*5},${ty-30+i*8}`,`M${tx},${ty+2}Q${tx+24},${ty+8+i*3} ${tx+64-i*6},${ty+30-i*6}`]));
 o+=fin(`M42,2C46,26 58,40 78,44C76,28 70,14 60,2Z`,[`M48,6Q56,28 74,41`,`M53,5Q62,24 75,36`])+fin(`M96,-6C102,14 112,22 126,22C122,10 116,0 108,-8Z`,[`M101,-2Q110,12 122,19`]);
 o+=`<path d="M50,-26C64,-46 92,-44 108,-24C94,-26 70,-26 54,-24Z" fill="url(#${fg})" stroke="#ffe3bf" stroke-width=".8"/>`;
 o+=`<path d="${body}" fill="url(#${g})"/><g clip-path="url(#${id})">`;
 [[28,-10,15,11],[58,-20,22,13],[92,-16,18,12],[120,-6,14,8],[74,-2,10,6]].forEach(([a,b,rx,ry],i)=>{const p=[];for(let k=0;k<9;k++){const an=k/9*6.283,q=.8+R()*.45;p.push([a+Math.cos(an)*rx*q,b+Math.sin(an)*ry*q])}p.push(p[0]);o+=`<path d="${smooth(p)}Z" fill="${i%2?'#d9481f':'#e8642a'}"/>`});
 for(let i=0;i<4;i++)o+=`<circle cx="${54+R()*60}" cy="${-22+R()*10}" r="${2+R()*4}" fill="#1c1a20" opacity=".8"/>`;
 for(let r=-5;r<=5;r++)for(let c=5;c<24;c++){const a=c*6+(r&1?3:0),[,b]=spine(a/L);o+=`<path d="M${a},${f(b+r*4-2.4)}q-4,2.4 0,4.8" fill="none" stroke="#7d3a20" stroke-opacity=".32" stroke-width=".7"/>`}
 o+=`<path d="M27,-24Q34,-8 27,12" fill="none" stroke="#a8684a" stroke-width="1.2" stroke-opacity=".7"/><ellipse cx="80" cy="-24" rx="70" ry="5" fill="#fff" opacity=".35"/></g>`;
 return o+`<circle cx="12" cy="-6" r="3" fill="#14121a"/><circle cx="11.2" cy="-7" r="1" fill="#fff"/><path d="M1,2q-7,3 -10,9M3,5q-4,5 -4,11" fill="none" stroke="#f3dfc6" stroke-width=".9"/></g>`}
function lotus(x,y,s){const [g,gd]=lin([[0,'#fbd3cc'],[1,'#cf6076']]);let o=`<g transform="translate(${x},${y}) scale(${s})"><defs>${gd}</defs>`;
 const P=(a,l,w)=>`<path transform="rotate(${a})" d="M0,4C${-w},${-l*.35} ${-w*.7},${-l*.8} 0,${-l}C${w*.7},${-l*.8} ${w},${-l*.35} 0,4Z" fill="url(#${g})" stroke="#ffe6dc" stroke-width=".8" stroke-opacity=".8"/>`;
 [[-82,46,13],[82,46,13],[-60,50,15],[60,50,15],[-36,50,16],[36,50,16],[-14,50,15],[14,50,15],[0,44,14],[-70,32,12],[70,32,12],[-44,34,13],[44,34,13],[-20,32,12],[20,32,12]].forEach(p=>o+=P(...p));
 return o+`<ellipse cy="-6" rx="9" ry="5" fill="#f2bd62"/></g>`}
function pad(x,y,s){return `<g transform="translate(${x},${y}) scale(${s},${s*.45})"><path d="M0,0L40,-22A46,46 0 1 0 44,14Z" fill="#1d2a2a" stroke="#b98d50" stroke-width="1.4"/>${[0,40,80,120,160,200,240,280].map(a=>`<path d="M0,0L${f(Math.cos(a/57.3)*-42)},${f(Math.sin(a/57.3)*42)}" stroke="#b98d50" stroke-opacity=".5"/>`).join('')}</g>`}
const defsN=`<filter id="crater" x="0" y="0" width="1" height="1"><feTurbulence type="fractalNoise" baseFrequency=".022" numOctaves="4" seed="4"/><feColorMatrix values="0 0 0 0 .55  0 0 0 0 .32  0 0 0 0 .13  1.9 0 0 0 -.75"/></filter><filter id="soft"><feGaussianBlur stdDeviation="5"/></filter>`;
const N={far:['#4b5265','#262f42','#5a6074'],mid:['#2a3a55','#141d2e','#35496a'],near:['#1b2a42','#0a101b','#2a4060'],water:['#16253c','#070c15','#2b4568']};
// Langit fajar dan senja untuk sampul malam: [warna langit, kabut].
const NT={pagi:[[[0,'#18213c'],[.4,'#4a4a70'],[.72,'#d99a92'],[1,'#f3cda6']],'#e9c3c0'],sore:[[[0,'#1b1733'],[.4,'#5a2f56'],[.7,'#d9694a'],[1,'#f6b562']],'#e88a5a']};
function malam(kind,W,H,part){
 const nt=NT[part];
 const [s,sd]=lin(nt?nt[0]:[[0,'#0a0f1a'],[.6,'#1a2334'],[1,'#3a3a45']]);let o='',d=sd;
 const stars=n=>{const R=rng(5);let t='';for(let i=0;i<n;i++)t+=`<circle cx="${f(R()*W)}" cy="${f(R()*H*.4)}" r="${f(.4+R()*.7)}" fill="#ffe9c0" opacity="${f(.3+R()*.6)}"/>`;return t};
 const sky=h=>`<rect width="${W}" height="${H}" fill="#0a101a"/><rect width="${W}" height="${h}" fill="url(#${s})"/>`;
 const B=H;
 if(kind=='hp'){
  o=sky(330)+stars(60)+cloudN(230,34,.6,.45)
  +hill(W,H,172,[[180,20,50],[270,32,60],[60,14,60]],N.far,{calm:1,n:5,edge:.6})
  +hill(W,H,200,[[70,46,70],[330,20,60]],N.mid,{calm:1})+hill(W,H,250,[[210,40,80],[380,50,60]],N.near,{calm:1})
  +hill(W,H,420,[[40,70,90],[340,40,90]],N.mid,{calm:1,n:14})+hill(W,H,600,[[320,80,100],[80,30,80]],N.near,{calm:1,n:14})
  +hill(W,H,B-150,[[60,50,90],[300,20,90]],N.water,{calm:1,n:16,gap:.7})
  +haze(W,H,'#0c1320',.4,96,H-112)+koi(24,B-92,.95,-6,3)+koi(362,B-26,.7,6,9,-1)+pad(344,B-96,.9)+lotus(348,B-102,.75)+petal(190,B-110,6,20)+petal(120,B-28,5,-30)
  +bird(176,42,.7)+bird(196,30,.5)+sakura(396,-30,.58,-1);
 }else if(kind=='lebar'){
  o=sky(420)+stars(120)+cloudN(1010,60,1,.7)+cloudN(560,150,1.1,.4)+cloudN(420,60,.8,.4)
  +hill(W,H,240,[[640,50,90],[830,70,90],[380,40,90]],N.far,{calm:1,n:6,edge:.6})
  +hill(W,H,290,[[480,60,110],[1010,50,90]],N.mid,{calm:1})+hill(W,H,350,[[260,60,120],[760,40,130],[1220,80,90]],N.near,{calm:1})
  +hill(W,H,560,[[60,120,120],[900,60,200]],N.mid,{calm:1,n:18})+hill(W,H,700,[[1240,120,150],[500,40,200]],N.near,{calm:1,n:16})
  +hill(W,H,B-130,[[120,60,140],[820,30,200]],N.water,{calm:1,n:16,gap:.7})
  +haze(W,H,'#0c1320',.52,96,H-80)+koi(300,B-60,1.3,-6,3)+koi(1010,B-46,1.2,8,9,-1)+pad(1200,B-70,1.6)+lotus(1200,B-76,1.3)+pad(60,B-40,1.5)+lotus(56,B-46,1.25)+petal(620,B-60,8,20)+petal(760,B-30,7,-30)
  +bird(700,80,1.1)+bird(735,58,.8)+bird(670,104,.7)+sakura(985,-34,.95,-1);
 }else{ // sampul: gambar di kanan, kiri tenang
  o=sky(nt?H*.8:H)+stars(nt?16:40)+moon(W*.83,H*(nt?.52:.38),H*(nt?.2:.25))+cloudN(W*.62,H*.27,.7,.45)
  +hill(W,H,H*.74,[[W*.6,50,60],[W*.8,40,60]],N.far,{n:5,edge:.6})+(nt?mist(W,nt[1],part=='pagi'?.4:.16,H*.42,H*.95):'')+pagoda(W*.925,H*.82,.8)
  +hill(W,H,H*.86,[[W*.45,40,90],[W*.99,30,60]],N.mid)+hill(W,H,H*1.0,[[W*.7,30,100],[W*.2,40,140]],N.near)
  +bird(W*.77,H*.36,.8)+bird(W*.8,H*.28,.55)+`<g transform="translate(${W},0)">${sakura(8,-34,.62,-1)}</g>`+koi(W*.795,H*.92,.45,-6,3);
 }
 return svg(W,H,d+defsN,o)}
const svg=(W,H,d,o)=>`<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}"><defs>${d}</defs>${o}</svg>`;

// ---------- KERTAS ----------
const defsK=`<filter id="ps" x="-5%" y="-20%" width="110%" height="140%"><feDropShadow dx="0" dy="-3" stdDeviation="4" flood-color="#5a4a58" flood-opacity=".24"/></filter><filter id="cs" x="-20%" y="-30%" width="140%" height="180%"><feDropShadow dx="0" dy="5" stdDeviation="4" flood-color="#6b3b3b" flood-opacity=".28"/></filter><filter id="grain" x="0" y="0" width="1" height="1"><feTurbulence type="fractalNoise" baseFrequency=".8" numOctaves="2" seed="8"/><feColorMatrix values="0 0 0 0 .3  0 0 0 0 .2  0 0 0 0 .15  0 0 0 .55 -.2"/></filter>`;
function ridge(W,H,pts,cols){const [g,gd]=lin([[0,cols[0]],[1,cols[1]]]);const d=smooth(pts)+`L${W+30},${H+30}L-30,${H+30}Z`;return `<defs>${gd}</defs><path d="${d}" fill="url(#${g})" filter="url(#ps)"/><path d="${smooth(pts)}" fill="none" stroke="#fff" stroke-opacity=".6" stroke-width="1.6"/>`}
function wave(W,H,y,amp,seed,cols){const R=rng(seed),p=[];const n=5;for(let i=-1;i<=n+1;i++)p.push([i*W/n+(R()-.5)*W/n*.4,y+(i%2?1:-1)*amp*(.5+R())]);p[0][0]=-40;p[p.length-1][0]=W+40;return ridge(W,H,p,cols)}
function mount(x,y,w,h,cols,seed){const R=rng(seed);const [g,gd]=lin([[0,cols[0]],[.75,cols[1]],[1,'#fff3e4']]);
 const pk=[[0,1],[-.2-R()*.06,.7],[.2+R()*.07,.76],[-.36,.4],[.38,.42]];const top=t=>Math.max(0,...pk.map(([c,k])=>k-Math.abs(t-c)*(2.3+(k<1?.5:0))));
 const p=[];for(let i=0;i<=44;i++){const t=i/44-.5;p.push([x+t*w*1.1,y-h*top(t)+(R()-.5)*h*.035])}
 const d='M'+p.map(q=>q.map(f).join()).join('L'),id='c'+uid++;
 let o=`<defs>${gd}<clipPath id="${id}"><path d="${d}Z"/></clipPath></defs><path d="${d}Z" fill="url(#${g})" filter="url(#ps)" stroke-linejoin="round"/><g clip-path="url(#${id})">`;
 pk.slice(0,3).forEach(([c,k],j)=>{for(let q=0;q<3;q++){const pts=[[x+c*w*1.1,y-h*k]];let cx=pts[0][0];for(let i=1;i<=7;i++){cx+=(q-.9)*w*.035+(R()-.5)*w*.05;pts.push([cx,y-h*k+h*k*i/7])}
  o+=`<path d="${smooth(pts)}L${f(pts[0][0]+w*.32)},${y}Z" fill="${cols[2]}" opacity=".22"/><path d="${smooth(pts)}" fill="none" stroke="#fff" stroke-opacity=".6" stroke-width="1.1"/>`}});
 return o+`</g><path d="${d}" fill="none" stroke="#fff" stroke-opacity=".75" stroke-width="1.4" stroke-linejoin="round"/>`}
function pine(x,y,h,c='#1f5a5c'){let o=`<g transform="translate(${x},${y}) scale(${h/100})" filter="url(#cs)"><rect x="-2.5" y="-12" width="5" height="14" fill="#5a4038"/>`;
 [[-10,30],[-28,26],[-45,22],[-61,17],[-76,12]].forEach(([t,w],i)=>o+=`<path d="M0,${t-30}L${w},${t}L${w*.45},${t-4}L0,${t+3}L${-w*.45},${t-4}L${-w},${t}Z" fill="${c}" stroke="#fff" stroke-opacity=".16"/><path d="M0,${t-30}L${w},${t}L${w*.45},${t-4}L0,${t+3}Z" fill="#000" opacity=".12"/>`);return o+'</g>'}
function cloudP(x,y,s){return `<g transform="translate(${x},${y}) scale(${s})" filter="url(#cs)"><path d="M-62,20C-84,20 -80,-4 -58,-3C-56,-26 -22,-30 -14,-14C-4,-36 34,-30 34,-6C58,-14 78,6 60,20Z" fill="#fff4ea"/><path d="M-40,20C-50,4 -26,-8 -16,6C-6,-10 22,-6 22,12C34,4 48,10 46,20Z" fill="#fbdccb"/></g>`}
function leaf(x,y,s,rot,c){let o=`<g transform="translate(${x},${y}) rotate(${rot}) scale(${s})" filter="url(#cs)">`;for(const [a,l] of [[-64,34],[64,34],[-36,44],[36,44],[0,52]])o+=`<g transform="rotate(${a})"><path d="M0,0C${-l*.34},${-l*.4} ${-l*.2},${-l*.85} 0,${-l}C${l*.2},${-l*.85} ${l*.34},${-l*.4} 0,0Z" fill="${c[0]}" stroke="#fff" stroke-opacity=".4"/><path d="M0,0C${l*.34},${-l*.4} ${l*.2},${-l*.85} 0,${-l}Z" fill="${c[1]}"/></g>`;return o+'</g>'}
// Langit sampul kertas selain sore: langit, tinggi dan warna matahari, tiga
// warna gunung, dan pinus.
const KT={
 pagi:{sky:[[0,'#b9c4e6'],[.4,'#ecd3df'],[1,'#fdf0df']],y:.5,r:.16,sun:['#fffdf0','#fff0c4','#ffe6b0'],lil:['#b9b5dc','#e2dcee','#8f88bd'],pin:['#e9b3b8','#f7dfd6','#c98a9d'],cor:['#efc4b8','#fbeadc','#d79a9b']},
 siang:{sky:[[0,'#6dbad8'],[.45,'#aedde6'],[1,'#f1f4e2']],y:.27,r:.17,sun:['#fffbe0','#ffeb9a','#ffdf73'],lil:['#8fa9d6','#d3e0f0','#5c7ab0'],pin:['#7fc0b0','#d6ecdc','#3f8f86'],cor:['#a5cf9f','#e6f2d8','#5f9f74']},
 malam:{sky:[[0,'#171d45'],[.5,'#3d3b75'],[1,'#a3789c']],y:.32,r:.17,sun:['#fffdf2','#f6ecd0','#e6d6b0'],lil:['#4a4a86','#7d76ac','#2c2d5c'],pin:['#6a4f8a','#a98bb5','#432f66'],cor:['#8a628f','#c79ab0','#5b3c6c'],pine:'#123c44',stars:1}};
function kertas(kind,W,H,part){
 const kt=KT[part];
 const [s,sd]=lin(kt?kt.sky:kind=='sampul'?[[0,'#f3a07e'],[.35,'#f8c39c'],[1,'#fbe9d4']]:[[0,'#f5ab8b'],[.16,'#fad0b4'],[.34,'#fce0ca'],[1,'#fcecdb']]);const sun=(x,y,r)=>{const q=kt?kt.sun:['#fff0b0','#ffdf8a','#ffd377'];const [g,gd]=rad([[0,q[0]],[.8,q[1]],[1,q[2]]]);return `<defs>${gd}</defs><circle cx="${x}" cy="${y}" r="${r*1.5}" fill="#ffe6a8" opacity=".25"/><circle cx="${x}" cy="${y}" r="${r}" fill="url(#${g})" filter="url(#cs)"/>`};
 const {lil,pin,cor}=kt??{lil:['#a79bcf','#d9cbe6','#6f64a6'],pin:['#ee9a93','#f8d2bd','#c45f77'],cor:['#f3b09a','#fbe3cd','#d9777a']};
 const R=rng(9);const stars=()=>[...Array(26)].map(()=>`<circle cx="${f(W*(.7+R()*.3))}" cy="${f(R()*H*.45)}" r="${f(.5+R()*.8)}" fill="#fff6dc" opacity="${f(.4+R()*.6)}"/>`).join('');
 const sky=h=>`<rect width="${W}" height="${H}" fill="#fbf1e3"/><rect width="${W}" height="${h}" fill="url(#${s})"/>`;let o='';
 if(kind=='hp'){
  o=sky(330)+cloudP(70,34,.5)+cloudP(300,30,.55)
  +mount(60,220,230,92,lil,3)+mount(340,226,230,98,pin,5)+mount(205,232,210,72,cor,8)
  +wave(W,H,192,12,2,['#d3e3d3','#e8f0e0'])+pine(2,214,52)+pine(388,212,54)
  +wave(W,H,232,14,4,['#deeadc','#fbf3e7'])
  +wave(W,H,450,18,6,['#fae3d3','#fcf2e6'])+wave(W,H,600,18,9,['#e6ddf0','#f5edf3'])
  +wave(W,H,H-190,14,11,['#d6e8dd','#e4eee0'])+wave(W,H,H-118,12,12,['#bfdcd1','#cfe5db'])+pine(6,H-84,50)+pine(384,H-86,50)
  +haze(W,H,'#fef6ea',.5,84,H-66)+wave(W,H,H-62,8,14,['#2b7479','#1f5a63'])+wave(W,H,H-34,7,17,['#f2b48c','#f7d3ae'])+leaf(20,H+6,1.1,14,['#ef8a5b','#d9683f'])+leaf(62,H+12,.8,-12,['#c9677f','#a94c69'])+leaf(372,H+4,1.1,-16,['#f0b04a','#da8f2c']);
 }else if(kind=='lebar'){
  o=sky(420)+cloudP(620,60,.9)+cloudP(1010,54,1)
  +mount(420,350,460,215,lil,3)+mount(1100,350,560,250,pin,5)+mount(780,360,460,200,cor,8)
  +wave(W,H,300,18,2,['#d3e3d3','#e8f0e0'])+pine(300,330,110)+pine(345,334,74,'#2f7270')+pine(1230,322,120)+pine(1190,330,82,'#2f7270')+pine(1140,334,56)
  +wave(W,H,360,20,4,['#deeadc','#fbf3e7'])+wave(W,H,540,24,6,['#fae3d3','#fcf2e6'])+wave(W,H,660,22,9,['#e6ddf0','#f5edf3'])
  +wave(W,H,H-170,20,11,['#cbe3d9','#dcebe2'])+wave(W,H,H-110,14,12,['#b3d6cb','#c6e0d6'])+pine(290,H-70,100)+pine(1240,H-76,110)+pine(1200,H-66,70,'#2f7270')
  +haze(W,H,'#fef6ea',.52,96,H-50)+wave(W,H,H-44,8,14,['#2b7479','#1f5a63'])+wave(W,H,H-20,6,17,['#f2b48c','#f7d3ae'])+leaf(286,H+4,1.5,12,['#ef8a5b','#d9683f'])+leaf(340,H+10,1.1,-10,['#c9677f','#a94c69'])+leaf(1240,H+4,1.6,-14,['#f0b04a','#da8f2c'])+leaf(1180,H+12,1.1,10,['#c9677f','#a94c69']);
 }else{
  o=`<rect width="${W}" height="${H}" fill="url(#${s})"/>`+(kt?.stars?stars():'')+sun(W*.84,H*(kt?.y??.34),H*(kt?.r??.2))+(kt?.stars?'':cloudP(W*.76,H*.42,.35))+(part=='siang'?cloudP(W*.95,H*.16,.4):'')
  +mount(W*.72,H*.85,W*.36,H*.42,lil,3)+mount(W*.96,H*.85,W*.4,H*.5,pin,5)+mount(W*.84,H*.88,W*.3,H*.36,cor,8)
  +(part=='pagi'?mist(W,'#fff6f0',.66,H*.36,H*.8):'')
  +wave(W,H,H*.78,12,2,kt?.stars?['#3a6a78','#6f9aa0']:['#8fc0b4','#cfe3d6'])+pine(W*.95,H*.76,64,kt?.pine)+pine(W*.9,H*.76,42,kt?.pine??'#2f7270')+wave(W,H,H*.88,10,14,['#2b7479','#1f5a63'])
  +[[.775,'#8fc0b4'],[.742,'#4f9a96'],[.705,'#1d5560']].map(([k,c])=>`<path d="M-20,-20H${W*(k-.03)}C${W*(k+.05)},${H*.2} ${W*(k-.08)},${H*.36} ${W*(k-.02)},${H*.56}C${W*(k+.03)},${H*.74} ${W*(k+.12)},${H*.7} ${W*1.05},${H*(.69+(.775-k)*1.1)}V${H+30}H-20Z" fill="${c}" filter="url(#ps)" stroke="#fff" stroke-opacity=".45"/>`).join('');
 }
 return svg(W,H,sd+defsK,o+`<rect width="${W}" height="${H}" filter="url(#grain)" opacity=".16"/>`)}

const jepang = require('./seni_jepang.js')({ rng, f, smooth, lin, svg });
const jawa = require('./seni_jawa.js')({ rng, f, lin, rad, svg });
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
(async () => {
  const out = path.join(__dirname, '..', 'assets', 'seni');
  fs.mkdirSync(out, { recursive: true });
  const b = await chromium.launch();
  const enc = await b.newPage();
  for (const [name, draw] of Object.entries({ malam, kertas, ukiyo: jepang.ukiyo, sumi: jepang.sumi, sogan: jawa.sogan, kelir: jawa.kelir })) {
    const covers = (jepang.parts[name] ?? jawa.parts[name] ?? Object.keys(name === 'kertas' ? KT : NT)).map((p) => ['sampul', 560, 300, 2, p]);
    for (const [kind, w, h, scale, part] of [['hp', 390, 844, 2], ['lebar', 1280, 900, 1.5], ['sampul', 560, 300, 2], ...covers]) {
      const file = `${name}-${kind}${part ? '-' + part : ''}`;
      if (process.argv[2] && !file.startsWith(process.argv[2])) continue;
      const p = await b.newPage({ viewport: { width: w, height: h }, deviceScaleFactor: scale });
      await p.setContent(`<body style="margin:0">${draw(kind, w, h, part)}`);
      const png = (await p.screenshot()).toString('base64');
      await p.close();
      const webp = await enc.evaluate(async (src) => {
        const i = new Image();
        i.src = 'data:image/png;base64,' + src;
        await i.decode();
        const c = document.createElement('canvas');
        c.width = i.width; c.height = i.height;
        c.getContext('2d').drawImage(i, 0, 0);
        return c.toDataURL('image/webp', 0.86).split(',')[1];
      }, png);
      const f = path.join(out, `${file}.webp`);
      fs.writeFileSync(f, Buffer.from(webp, 'base64'));
      console.log(path.basename(f), fs.statSync(f).size);
    }
  }
  await b.close();
})();

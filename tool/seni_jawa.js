// Lukisan tema "Batik Jawa", dipakai oleh gen_seni.js. Semua digambar sendiri
// dari kode ini: motif kawung, parang, dan tumpal, gunungan (kayon), wayang
// kulit, Gunung Merapi, dan candi.
//   sogan: mode terang, batik tulis di atas kain mori.
//   kelir: mode gelap, bayangan wayang di layar yang diterangi blencong.
module.exports = ({ rng, f, lin, rad, svg }) => {
const INK='#2b130a',GOLD='#e2ad4c',PRADA='#f6d98f';
let uid=0;const id=()=>'w'+uid++;

// ---------- motif batik ----------
// Bidang motif: [tile] diulang, memudar di tepi atas dan bawah bila [fade].
function cloth(x,y,w,h,tw,th,body,o={}){const p=id(),g=id();
 return `<defs><pattern id="${p}" width="${tw}" height="${th}" patternUnits="userSpaceOnUse" patternTransform="${o.t??''}">${body}</pattern><linearGradient id="${g}" x2="${o.side?1:0}" y2="${o.side?0:1}">${(o.fade??[[0,1],[1,1]]).map(([a,b])=>`<stop offset="${a}" stop-color="#fff" stop-opacity="${b}"/>`).join('')}</linearGradient><mask id="${g}m" maskUnits="userSpaceOnUse" x="${x}" y="${y}" width="${w}" height="${h}"><rect x="${x}" y="${y}" width="${w}" height="${h}" fill="url(#${g})"/></mask></defs><g mask="url(#${g}m)"><rect x="${x}" y="${y}" width="${w}" height="${h}" fill="url(#${p})" opacity="${o.op??1}"/></g>`}
// Kawung: empat kelopak buah aren mengelilingi satu titik.
const kawung=(s,c,w=1.1)=>{const e=(x,y,r)=>`<g transform="translate(${x*s},${y*s}) rotate(${r})"><ellipse rx="${f(s*.29)}" ry="${f(s*.165)}"/><path d="M${f(-s*.15)},0H${f(-s*.03)}M${f(s*.03)},0H${f(s*.15)}"/></g>`;const k=(x,y)=>`<path d="M${x*s-s*.05},${y*s}h${s*.1}M${x*s},${y*s-s*.05}v${s*.1}"/>`;
 return `<g fill="none" stroke="${c}" stroke-width="${w}" stroke-linecap="round">${e(.25,.25,45)}${e(.75,.25,-45)}${e(.25,.75,-45)}${e(.75,.75,45)}${k(.5,.5)}${k(0,.5)}${k(1,.5)}${k(.5,0)}${k(.5,1)}</g>`};
// Parang: deretan lengkung berbentuk S di antara garis mlinjon.
const PW=.56,PH=1.3;
const parang=(a,c,c2)=>{const q=n=>f(n*a);let o='';for(const t of [-2,-1,0,1])o+=`<g transform="translate(${q(t*PW)},0)"><path d="M0,${q(1)}C${q(.3)},${q(.94)} ${q(.12)},${q(.6)} ${q(.38)},${q(.5)}S${q(.5)},${q(.06)} ${q(.8)},0H${q(1.16)}C${q(.86)},${q(.08)} ${q(1)},${q(.42)} ${q(.74)},${q(.53)}S${q(.62)},${q(.95)} ${q(.34)},${q(1)}Z" fill="${c}"/><circle cx="${q(.3)}" cy="${q(.2)}" r="${q(.055)}" fill="${c}"/></g>`;
 return o+`<path d="M0,${q(1.06)}H${q(PW)}M0,${q(1.25)}H${q(PW)}" stroke="${c2}" stroke-width="${q(.045)}"/><path d="M${q(PW/2)},${q(1.1)}l${q(.11)},${q(.055)}l${q(-.11)},${q(.055)}l${q(-.11)},${q(-.055)}Z" fill="${c2}"/>`};
const parangCloth=(x,y,w,h,a,c,c2,o={})=>cloth(x,y,w,h,a*PW,a*PH,parang(a,c,c2),{t:'rotate(-45)',...o});
// Pinggiran kain: tumpal (pucuk rebung) di atas pita parang.
function hem(W,H,y,s,p){const n=Math.ceil(W/s),w=W/n,h=s*1.3;let t='';
 for(let i=0;i<n;i++){const x=(i+.5)*w;t+=`<path d="M${f(x-w/2)},${y+h}L${f(x)},${y}L${f(x+w/2)},${y+h}Z" fill="${p.a}" stroke="${p.line}" stroke-width="1.4" stroke-linejoin="round"/><path d="M${f(x-w*.3)},${y+h}L${f(x)},${f(y+h*.34)}L${f(x+w*.3)},${y+h}Z" fill="${p.b}" stroke="${p.gold}" stroke-width="1"/><path d="M${f(x)},${y+h}V${f(y+h*.58)}M${f(x)},${f(y+h*.86)}q${f(-w*.12)},${f(-h*.02)} ${f(-w*.13)},${f(-h*.14)}M${f(x)},${f(y+h*.86)}q${f(w*.12)},${f(-h*.02)} ${f(w*.13)},${f(-h*.14)}" fill="none" stroke="${p.gold}" stroke-width="1.2" stroke-linecap="round"/>`
  +[.16,.3,.44].map(k=>`<circle cx="${f(x-w*k)}" cy="${f(y+h*(2*k)-s*.13)}" r="1.1" fill="${p.gold}"/><circle cx="${f(x+w*k)}" cy="${f(y+h*(2*k)-s*.13)}" r="1.1" fill="${p.gold}"/>`).join('')}
 const b=y+h;return t+`<rect x="-2" y="${b}" width="${W+4}" height="${H-b+4}" fill="${p.a}"/><rect x="-2" y="${b}" width="${W+4}" height="${s*.24}" fill="${p.c}"/><path d="M0,${b}H${W}M0,${b+s*.24}H${W}" stroke="${p.gold}" stroke-width="1.4"/><path d="M${s*.2},${b+s*.12}H${W}" stroke="${p.gold}" stroke-width="${s*.09}" stroke-linecap="round" stroke-dasharray="0 ${f(s*.3)}"/>`+parangCloth(-2,b+s*.24,W+4,H-b,s*.62,p.gold2,p.gold2)}

// ---------- alam ----------
const sun=(x,y,r,a,b,gl=.18)=>{const [g,d]=lin([[0,a],[1,b]]);return `<defs>${d}</defs><circle cx="${x}" cy="${y}" r="${r*1.5}" fill="${b}" opacity="${gl}"/><circle cx="${x}" cy="${y}" r="${r*1.24}" fill="${b}" opacity="${gl*1.4}"/><circle cx="${x}" cy="${y}" r="${r}" fill="url(#${g})"/>`};
// Awan mega: tepinya berlapis, tiap lapis satu warna.
function mega(x,y,s,cols,op=1,flip=1){const d='M-58,16C-74,16 -76,0 -62,-2C-62,-16 -42,-18 -38,-8C-34,-28 -6,-30 -2,-12C6,-24 28,-20 28,-6C42,-14 58,-2 50,8C62,10 60,18 50,18Z';const n=cols.length;
 return `<g transform="translate(${x},${y}) scale(${s*flip},${s})" opacity="${op}" stroke-linejoin="round">${cols.slice(0,-1).map((c,i)=>`<path d="${d}" fill="${c}" stroke="${c}" stroke-width="${(n-1-i)*8}"/>`).join('')}<path d="${d}" fill="${cols[n-1]}"/></g>`}
// Merapi: kerucut cekung dengan kepundan dan kepul asap.
function merapi(x,y,w,h,o){const [g,gd]=lin([[0,o.top],[.6,o.mid],[1,o.foot,o.footA??1]]),c=id();const t=w*.045;
 const d=`M${f(x-w/2)},${y}C${f(x-w*.26)},${f(y-h*.16)} ${f(x-w*.13)},${f(y-h*.62)} ${f(x-t)},${f(y-h)}l${f(t*.6)},${f(h*.05)}l${f(t*.5)},${f(-h*.02)}l${f(t*.9)},${f(h*.05)}C${f(x+w*.12)},${f(y-h*.6)} ${f(x+w*.27)},${f(y-h*.16)} ${f(x+w/2)},${y}Z`;
 let r='';for(const k of [-.34,-.22,-.1,.03,.15,.27])r+=`M${f(x+k*w*.12)},${f(y-h*.93)}C${f(x+k*w*.3)},${f(y-h*.6)} ${f(x+k*w*.7)},${f(y-h*.3)} ${f(x+k*w*1.35)},${y}`;
 const s=w/300;const smoke=o.smoke?`<path transform="translate(${f(x)},${f(y-h)}) scale(${f(s*(o.puff??1))})" d="M-3,4C-10,-8 4,-14 -2,-26C-6,-36 6,-46 18,-42C26,-54 48,-50 48,-38C62,-40 68,-24 56,-20C44,-14 30,-22 22,-18C10,-14 14,0 6,6Z" fill="${o.smoke}" stroke="${o.line}" stroke-opacity="${o.lineA??1}" stroke-width="1.2"/><path transform="translate(${f(x)},${f(y-h)}) scale(${f(s*(o.puff??1))})" d="M20,-34a6,6 0 1 1 6,7M44,-32a5,5 0 1 1 3,7M6,-26c-2,-6 3,-9 7,-7" fill="none" stroke="${o.line}" stroke-opacity="${o.lineA??1}" stroke-width="1.1" stroke-linecap="round"/>`:'';
 return `<defs>${gd}<clipPath id="${c}"><path d="${d}"/></clipPath></defs>${smoke}<path d="${d}" fill="url(#${g})" stroke="${o.line}" stroke-opacity="${o.lineA??1}" stroke-width="${o.lw??1.2}" stroke-linejoin="round"/><path clip-path="url(#${c})" d="${r}" fill="none" stroke="${o.line}" stroke-opacity="${(o.lineA??1)*.35}" stroke-width="${o.lw??1.2}"/>`}
// Candi: badan bertingkat yang mengecil, tiap tingkat berjajar ratna.
function candi(x,y,w,h,c,line,a=1){let d='',l='';const n=6;let yy=y,ww=w;
 const box=(b,t,wd)=>{d+=`M${f(x-wd/2)},${f(b)}V${f(t)}H${f(x+wd/2)}V${f(b)}Z`};
 const ratna=(cx,b,s)=>{d+=`M${f(cx-s*.5)},${f(b)}C${f(cx-s*.6)},${f(b-s*.7)} ${f(cx-s*.12)},${f(b-s*.8)} ${f(cx)},${f(b-s*1.7)}C${f(cx+s*.12)},${f(b-s*.8)} ${f(cx+s*.6)},${f(b-s*.7)} ${f(cx+s*.5)},${f(b)}Z`};
 box(y,y-h*.07,w);box(y-h*.07,y-h*.12,w*.88);box(y-h*.12,y-h*.34,w*.68);box(y-h*.33,y-h*.38,w*.82);yy=y-h*.38;ww=w*.72;
 for(let i=0;i<n;i++){const hh=h*.1*(1-i*.07);const m=Math.max(2,5-i);for(let j=0;j<m;j++)ratna(x-ww/2+ww*(j+.5)/m,yy+1,w*.075*(1-i*.08));box(yy,yy-hh*.72,ww*.78);box(yy-hh*.66,yy-hh,ww*.88);yy-=hh;ww*=.8;l+=`M${f(x-ww*.5)},${f(yy+hh*.5)}H${f(x+ww*.5)}`}
 ratna(x,yy+1,w*.13);
 return `<g opacity="${a}"><path d="${d}" fill="${c}"/><path d="${l}M${f(x-w*.09)},${f(y-h*.12)}V${f(y-h*.26)}Q${f(x)},${f(y-h*.33)} ${f(x+w*.09)},${f(y-h*.26)}V${f(y-h*.12)}" fill="none" stroke="${line}" stroke-width="${f(Math.max(.7,w*.018))}"/></g>`}
// Tanah di kanan sampul: tempat tanaman pengguna tumbuh (GardenPainter berdiri
// di y = 206 + (x - 466) * .1).
function ground(W,H,c,line,dots){const [g,gd]=lin([[0,c[0]],[1,c[1]]]);let s='';const R=rng(9);for(let i=0;i<46;i++){const x=430+R()*130,y=222+(x-466)*.1+R()*70;s+=`<circle cx="${f(x)}" cy="${f(y)}" r="${f(.8+R()*.8)}"/>`}
 return `<defs>${gd}</defs><path d="M366,${H+10}C392,262 420,214 466,206C500,205 530,213 ${W+10},216V${H+10}Z" fill="url(#${g})" stroke="${line}" stroke-width="1.6"/><g fill="${dots}" opacity=".5">${s}</g><path d="M414,240C446,222 480,222 ${W},232M398,262C440,240 490,242 ${W},254M384,284C430,262 490,264 ${W},276" fill="none" stroke="${dots}" stroke-opacity=".4" stroke-width="1.4" stroke-dasharray="7 5" stroke-linecap="round"/>`}

// ---------- gunungan (kayon) ----------
// Tinggi 172, berdiri di (x, y). [o.flat]: bayangan dengan tatahan tembus cahaya.
function kayon(x,y,s,o={}){
 const half='M0,0H30C52,-3 61,-26 57,-50C52,-82 25,-98 13,-128C7,-144 3,-157 0,-172';
 const full='M0,0H30C52,-3 61,-26 57,-50C52,-82 25,-98 13,-128C7,-144 3,-157 0,-172C-3,-157 -7,-144 -13,-128C-25,-98 -52,-82 -57,-50C-61,-26 -52,-3 -30,0Z';
 const inner='M0,-6H27C45,-9 52,-28 49,-49C45,-76 20,-93 8,-122C4,-134 2,-142 0,-152';
 const m=x=>`${x}<g transform="scale(-1,1)">${x}</g>`;
 const F=o.flat,line=F?o.hole:INK,k=(c)=>F?'none':c;
 // Cabang pohon hayat: ikal yang makin pendek ke atas.
 const twig=[[-62,40,7],[-76,33,6.4],[-90,25,5.6],[-103,17,4.8],[-115,11,4],[-126,7,3.2]].map(([b,w,r])=>`<path d="M1,${b+9}C${w*.3},${b+7} ${w*.62},${b+6} ${w*.72},${b-1}" fill="none" stroke="${F?line:'#5f3416'}" stroke-width="${F?1.3:2.6}" stroke-linecap="round"/><path d="M${f(w*.72)},${b-1}m${-r},0a${r},${r} 0 1 1 ${r},${r}a${f(r*.6)},${f(r*.6)} 0 1 1 ${f(-r*.6)},${f(-r*.6)}" fill="${k('#3f7a52')}" stroke="${line}" stroke-width="1.1"/><circle cx="${f(w*.36)}" cy="${f(b+2)}" r="${f(r*.5)}" fill="${F?line:'#d8492c'}" ${F?'':`stroke="${INK}" stroke-width=".7"`}/><circle cx="${f(w*.95)}" cy="${f(b+6)}" r="${f(r*.32)}" fill="${F?line:PRADA}"/>`).join('');
 // Penjaga: harimau di kanan, banteng di kiri (cermin yang sama agar tenang).
 const beast=`<path d="M22,-34C26,-42 36,-42 41,-36L45,-44L47,-35C50,-30 47,-24 42,-25L43,-9H38L37,-19L29,-18L28,-9H23L24,-22C20,-26 19,-30 22,-34Z" fill="${k('#f0dcae')}" stroke="${line}" stroke-width="1.1" stroke-linejoin="round"/><path d="M28,-36v8M33,-37v9M38,-35v7" stroke="${line}" stroke-width="1"/><circle cx="44" cy="-33" r="1" fill="${line}"/>`;
 const gate=`<path d="M0,-8H15V-26H0" fill="${k('#8c3a22')}" stroke="${line}" stroke-width="1.1"/><path d="M0,-8H6V-22H0" fill="${k(GOLD)}" stroke="${line}" stroke-width="1"/><path d="M0,-47L4,-47L9,-37L22,-30L19,-26H0" fill="${k('#5f2b18')}" stroke="${line}" stroke-width="1.1" stroke-linejoin="round"/><path d="M0,-6H19V-3H0" fill="${k(PRADA)}" stroke="${line}" stroke-width=".8"/><path d="M4,-43v6M9,-35v7M14,-33v6" stroke="${F?line:GOLD}" stroke-width=".9"/>`;
 // Kepala kala di tengah batang.
 const kala=`<path d="M0,-68C4,-72 9,-71 14,-74C15,-69 14,-66 13,-63C15,-58 13,-50 7,-47C4,-45 2,-46 0,-46" fill="${k('#b8371f')}" stroke="${line}" stroke-width="1.1" stroke-linejoin="round"/><path d="M2.5,-60C5,-64 9,-63 10.5,-60C8,-57 5,-57 2.5,-60Z" fill="${F?line:GOLD}" stroke="${line}" stroke-width=".8"/><circle cx="6.5" cy="-60" r="1.2" fill="${F?o.fill:INK}"/><path d="M0,-52.5H8M3,-52.5l1.5,4 1.5,-4M0,-66v4" fill="none" stroke="${F?line:PRADA}" stroke-width="1.1"/>`;
 const beads=[...Array(17)].map((_,i)=>{const t=i/16;return t});
 const bz=(p,t)=>{const u=1-t;return [0,1].map(k=>u**3*p[0][k]+3*u*u*t*p[1][k]+3*u*t*t*p[2][k]+t**3*p[3][k])};
 const rim=beads.flatMap(t=>[bz([[30,-3],[49,-6],[57,-26],[53,-50]],t),bz([[53,-50],[48,-79],[22,-96],[10.5,-126]],t)]).concat([[7,-137],[4.5,-147]]).map(([a,b])=>`<circle cx="${f(a)}" cy="${f(b)}" r="1.25" fill="${F?line:PRADA}"/>`).join('');
 const [g,gd]=lin([[0,'#f3c868'],[.55,'#d99a3a'],[1,'#b8702a']]);
 return `<g transform="translate(${x},${y}) rotate(${o.r??0}) scale(${s})"><defs>${gd}</defs><path d="M0,0V26" stroke="${F?o.fill:'#7a4a20'}" stroke-width="3" stroke-linecap="round"/><path d="${full}" fill="${F?o.fill:'#7b2616'}" stroke="${F?o.fill:INK}" stroke-width="2.2" stroke-linejoin="round"/>
 ${m(`<path d="${inner}" fill="${k(`url(#${g})`)}" stroke="${line}" stroke-width="1.1"/>`)}${F?'':`<path d="M-1,-6h2V-150h-2z" fill="url(#${g})"/>`}${m(rim)}
 <path d="M-3,-46C-3,-80 -2,-110 0,-138C2,-110 3,-80 3,-46Z" fill="${F?line:'#5f3416'}" ${F?'opacity=".55"':''}/>${m(twig)}${m(beast)}${m(gate)}${m(kala)}</g>`}

// ---------- wayang kulit ----------
// Kesatria berambut supit urang, menghadap kiri, tinggi sekitar 200.
function wayang(x,y,s,o={}){const F=o.flat,body=F?o.fill:'#e0a83f',ink=F?o.fill:INK,hole=F?o.hole:PRADA,fl=o.flip?-1:1;
 const st=(d,w,c)=>`<path d="${d}" fill="none" stroke="${c}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round"/>`;
 const limb=(d,w)=>st(d,w+2.4,ink)+st(d,w,body);
 const arm=(sx,sy,ex,ey,hx,hy,fing)=>limb(`M${sx},${sy}Q${(sx+ex)/2-1},${(sy+ey)/2} ${ex},${ey}`,6.6)+limb(`M${ex},${ey}Q${(ex+hx)/2},${(ey+hy)/2+1} ${hx},${hy}`,4.6)
  +`<path transform="translate(${hx},${hy})" d="${fing}" fill="${body}" stroke="${ink}" stroke-width="1.2" stroke-linejoin="round"/>`
  +st(`M${sx+(ex-sx)*.42-4},${sy+(ey-sy)*.42-2}l8,4`,2.6,hole)+st(`M${ex+(hx-ex)*.82-2},${ey+(hy-ey)*.82-3}l3,6`,2.2,hole);
 const hand='M-1,-3C-6,-5 -11,-4 -16,-7C-14,-3 -11,-2 -9,-1L-17,0C-13,2 -9,2 -7,2L-12,6C-7,6 -1,5 2,2Z';
 const hang='M-3,0C-5,5 -9,7 -9,12L-5,9L-6,17L-1,10L1,16L3,8C5,5 4,1 3,-1Z';
 const skirt='M-9,-92C-2,-95 8,-95 13,-91C25,-86 37,-70 41,-50C44,-34 38,-20 27,-14C31,-26 28,-36 20,-41C22,-32 20,-26 15,-22L5,-40C2,-32 -4,-26 -13,-23C-18,-30 -19,-38 -16,-48C-22,-52 -22,-62 -17,-70C-14,-78 -11,-86 -9,-92Z';
 const c=id();
 const head='M-8,-172C-13,-166 -21,-155 -32,-143C-29,-143.5 -26,-143 -25,-141.5C-27,-140 -26.5,-138 -24.5,-137.5C-25.5,-135.5 -24,-134 -22,-134C-20,-130.5 -14,-131 -11,-135.5C-9,-138 -7,-140 -5,-141L-7,-129H4L3,-141C9,-146 12,-154 10,-162C7,-170 0,-175 -8,-172Z';
 const hair='M-13,-168C-8,-176 4,-177 10,-170C13,-166 14,-160 13,-155C19,-158 22,-166 20,-174C17,-186 4,-189 -4,-184C-9,-181 -9,-175 -5,-173C-13,-172 -17,-181 -11,-189C-3,-200 18,-199 27,-184C36,-168 29,-148 12,-141C8,-139 5,-140 5,-143C9,-149 9,-156 4,-162C-1,-167 -7,-168 -13,-168Z';
 return `<g transform="translate(${x},${y}) scale(${s*fl},${s})"><defs><clipPath id="${c}"><path d="${skirt}"/></clipPath></defs>
 ${F?'':''}${st('M2,-60V22',2.4,F?o.fill:'#7a4a20')}
 ${arm(23,-126,41,-96,36,-62,hang)}
 ${limb('M8,-58C13,-42 16,-24 15,-6',7)}<path d="M19,-7C18,0 8,1 -6,1C-9,1 -8,-2 -4,-3L10,-8Z" fill="${body}" stroke="${ink}" stroke-width="1.2"/>
 ${limb('M-6,-58C-12,-44 -19,-26 -22,-6',7)}<path d="M-18,-7C-19,0 -29,1 -43,1C-46,1 -45,-2 -41,-3L-27,-8Z" fill="${body}" stroke="${ink}" stroke-width="1.2"/>
 ${st('M10,-14l9,1M-26,-15l9,3',2.4,hole)}
 <path d="M-28,-129C-22,-134 -14,-133 -8,-134H4C12,-134 22,-135 27,-130C27,-124 20,-119 17,-113C13,-105 13,-98 13,-90H-9C-9,-98 -10,-105 -15,-112C-19,-118 -28,-123 -28,-129Z" fill="${body}" stroke="${ink}" stroke-width="1.3" stroke-linejoin="round"/>
 <path d="${skirt}" fill="${F?o.fill:'#4a2412'}" stroke="${ink}" stroke-width="1.3" stroke-linejoin="round"/><g clip-path="url(#${c})">${cloth(-30,-98,80,90,11,11,kawung(11,F?o.hole:GOLD,F?.8:.9),{op:F?.75:1})}</g>
 <path d="M-12,-93C-4,-97 8,-97 16,-92L15,-87C8,-91 -4,-91 -12,-88Z" fill="${F?hole:'#c8412a'}" stroke="${ink}" stroke-width="1"/>
 ${st('M13,-90C22,-94 33,-98 39,-106',3.4,F?o.fill:'#7a4a20')}<circle cx="40" cy="-108" r="3.2" fill="${hole}" stroke="${ink}" stroke-width="1"/>
 ${arm(-25,-126,-46,-103,-68,-89,hand)}
 <path d="${head}" fill="${F?o.fill:'#fbf0d8'}" stroke="${ink}" stroke-width="1.2" stroke-linejoin="round"/>
 <path d="${hair}" fill="${F?o.fill:'#1d0d07'}" stroke="${ink}" stroke-width="1"/>
 ${st('M-14,-166C-7,-171 3,-170 8,-163C10,-158 10,-152 7,-146',2.3,hole)}${st('M15,-190C24,-183 26,-168 20,-156',1.1,hole)}
 ${st('M-20,-148C-17.5,-151 -13,-152 -9,-151C-12,-148.5 -16,-147.5 -20,-148',1.1,F?hole:INK)}${st('M-19,-155C-15,-157 -11,-157 -7,-155',1,F?hole:INK)}${st('M-24.5,-137.5C-21.5,-138 -19,-138.5 -17,-140.5',1,F?hole:'#a3341f')}
 <path d="M-17,-131C-10,-122 6,-122 16,-131C12,-115 -11,-115 -17,-131Z" fill="${hole}" stroke="${ink}" stroke-width=".9"/>${st('M-7,-112v18M5,-112v18',.9,F?hole:'#9a6420')}<circle cx="9" cy="-150" r="2" fill="${F?hole:'#c8412a'}"/></g>`}
// Blencong: lampu minyak di atas kelir.

// ---------- SOGAN (terang) ----------
const PART={
 sore:{sky:[[0,'#d9623a'],[.4,'#f0a45c'],[.8,'#f8dda2'],[1,'#f9e7bd']],sun:['#fbe08e','#f6b347'],sy:104,mt:['#6d3a3a','#a5614a','#e0a56c'],cd:'#54262a',mist:['#c9502f','#e0733f','#ef9c59','#f7c583'],land:['#6f7a35','#41491f']},
 pagi:{sky:[[0,'#8fb4bd'],[.4,'#ead0b4'],[.8,'#fae0b0'],[1,'#fbedcb']],sun:['#fff0b8','#f6c25e'],sy:128,mt:['#49616e','#8b9793','#e6d2ae'],cd:'#5d5550',mist:['#a9c0bd','#cad2c4','#e6e0c9','#f7ecd2'],land:['#8a9a4a','#566a30']},
 siang:{sky:[[0,'#2f7f8f'],[.4,'#86b9ae'],[.8,'#e8e2b8'],[1,'#f7edc9']],sun:['#fff3bd','#f7cf63'],sy:74,mt:['#2f5560','#658c80','#d2d6a8'],cd:'#4c4a3c',mist:['#3f8f9b','#6fadb0','#acd0c4','#e4ecd6'],land:['#7f9440','#4d6229']},
 malam:{sky:[[0,'#101d33'],[.45,'#23405a'],[.85,'#6b7a78'],[1,'#a89a78']],sun:['#fff3cc','#f1d692'],sy:78,mt:['#15273c','#2f4a5c','#6f7f7c'],cd:'#101a28',mist:['#1a2f49','#2a4760','#42637a','#6c8893'],land:['#3c4a2c','#1f2a1c'],night:1},
};
function sogan(kind,W,H,part){
 if(kind!='sampul'){const w=kind=='lebar',k=w?1.35:1;const [g,gd]=lin([[0,'#edbf82'],[.1,'#f3d8a8'],[.24,'#f6e8ca'],[1,'#f5e8cd']]);
  const [hz,hzd]=lin([[0,'#f8ecd2',0],[.7,'#f8ecd2',.9],[1,'#f8ecd2',0]]),pal={top:'#c6aa92',mid:'#dcc6a6',foot:'#f5e6ca',line:'#8a5f45',lineA:.45,smoke:'#fbf2de',lw:w?1.3:1};
  const mc=['#e9c491','#f0d3a6','#f6e2c0','#fbf0da'];
  return svg(W,H,gd+hzd,`<rect width="${W}" height="${H}" fill="url(#${g})"/>`
  +sun(w?1040:300,w?128:92,w?66:42,'#f7c67c','#f3b566',.14)
  +(w?merapi(760,352,860,230,pal)+merapi(330,356,560,130,{...pal,smoke:null}):merapi(214,214,360,112,pal)+merapi(40,218,260,64,{...pal,smoke:null}))
  +(w?candi(1010,352,74,142,'#ceb196','#f5e6ca',.8)+candi(946,352,46,92,'#cdaf92','#f5e6ca',.8)+candi(1074,352,46,92,'#cdaf92','#f5e6ca',.8):candi(318,214,42,84,'#ceb196','#f5e6ca',.8)+candi(284,214,26,52,'#cdaf92','#f5e6ca',.8)+candi(352,214,26,52,'#cdaf92','#f5e6ca',.8))
  +(w?mega(470,96,1,mc,.9)+mega(1190,232,1.1,mc,.9,-1)+mega(196,250,1.2,mc,.9):mega(246,24,.42,mc,.95)+mega(24,150,.62,mc,.9)+mega(384,176,.6,mc,.9,-1))
  +`<rect y="${w?300:190}" width="${W}" height="${w?90:52}" fill="url(#${hz})"/>`
  +cloth(0,w?380:236,W,H-(w?460:320),w?54:42,w?54:42,kawung(w?54:42,'#b98a50',1.2),{op:.3,fade:[[0,0],[.3,1],[1,1]]})
  +hem(W,H,H-(w?104:98),w?46:34,{a:'#5e2d14',b:'#8a2f1c',c:'#24324a',gold:'#e8bd6a',gold2:'#a8692f',line:'#3a1a0c'}))}
 const p=PART[part??'sore'];const [s,sd]=lin(p.sky),[b,bd]=lin([[0,'#5e2f16'],[1,'#46200f']]);const c=id();const line=p.night?'#0c1220':INK;
 // Kain di kiri tempat angka; tepinya berombak seperti mega.
 const edge='M-20,-20H392C404,-2 388,14 372,16C396,22 404,44 386,56C366,66 350,54 354,40C334,62 352,92 380,86C406,82 420,106 404,122C388,138 362,128 364,110C342,128 350,166 386,166C420,166 426,196 408,210C426,222 424,254 404,262C400,280 410,300 420,320H-20Z';
 const rings=p.mist.map((q,i)=>`<path d="${edge}" fill="${q}" stroke="${q}" stroke-width="${(p.mist.length-i)*13}" stroke-linejoin="round"/>`).reverse();
 let stars='';if(p.night){const R=rng(5);for(let i=0;i<20;i++)stars+=`<circle cx="${f(420+R()*140)}" cy="${f(20+R()*90)}" r="${f(.6+R()*.8)}" fill="#fff0c8" opacity="${f(.5+R()*.5)}"/>`}
 return svg(W,H,sd+bd,`<defs><clipPath id="${c}"><path d="${edge}"/></clipPath></defs><rect width="${W}" height="${H}" fill="url(#${s})"/>${stars}`
 +sun(508,p.sy,40,p.sun[0],p.sun[1],p.night?.12:.25)+merapi(456,216,280,118,{top:p.mt[0],mid:p.mt[1],foot:p.mt[2],line,lineA:.7,smoke:p.night?'#51677a':'#fbe6bd',puff:.62})
 +candi(548,212,30,64,p.cd,p.mt[2],.9)+candi(434,214,22,46,p.cd,p.mt[2],.75)
 +kayon(506,216,.92,{})
 +ground(W,H,p.land,line,p.night?'#8f9a58':'#e3cf76')
 +rings.reverse().join('')+`<path d="${edge}" fill="url(#${b})" stroke="${GOLD}" stroke-width="1.8"/><g clip-path="url(#${c})">`+parangCloth(-20,-20,460,340,30,'#a8662c','#a8662c',{side:1,op:.26,fade:[[0,.35],[.55,.45],[.85,1],[1,1]]})+'</g>')}

// ---------- KELIR (gelap) ----------
const KP={
 malam:{glow:[[0,'#ffd98a'],[.3,'#eb9a3c'],[.62,'#8a3c16'],[1,'#1a0d07']],fill:'#1c0d06',hole:'#f2b45a'},
 pagi:{glow:[[0,'#fff0c0'],[.32,'#f0b978'],[.66,'#8f5a48'],[1,'#1c1212']],fill:'#241312',hole:'#f3c78c'},
 sore:{glow:[[0,'#ffc878'],[.3,'#e2662c'],[.64,'#7a2214'],[1,'#1a0a07']],fill:'#1e0a06',hole:'#f29a4c'},
};
function kelir(kind,W,H,part){
 if(kind!='sampul'){const w=kind=='lebar';const [g,gd]=rad([[0,'#5a2c12',.95],[.45,'#33190c',.7],[1,'#160e09',0]]);const gx=w?1040:296,gy=w?120:96,gr=w?520:250;
  const sh={flat:1,fill:'#0e0704',hole:'#8a4d1e'},dim=x=>`<g opacity=".8">${x}</g>`;
  const [v,vd]=lin([[0,'#160e09',0],[1,'#160e09',1]]);
  return svg(W,H,gd+vd,`<rect width="${W}" height="${H}" fill="#160e09"/><circle cx="${gx}" cy="${gy}" r="${gr}" fill="url(#${g})"/>`
  +dim(kayon(w?1040:300,w?352:214,w?1.7:1.04,sh)+(w?wayang(850,352,1.35,sh)+wayang(1230,352,1.35,{...sh,flip:1}):wayang(196,214,.8,{...sh,flip:1})))
  +`<rect y="${w?270:160}" width="${W}" height="${w?92:62}" fill="url(#${v})"/><rect y="${w?361:221}" width="${W}" height="${H}" fill="#160e09"/>`
  +cloth(0,w?330:200,W,H-(w?410:290),w?54:42,w?54:42,kawung(w?54:42,'#e2ad4c',1.1),{op:.085,fade:[[0,0],[.25,1],[1,1]]})
  +hem(W,H,H-(w?104:98),w?46:34,{a:'#2a150b',b:'#43180f',c:'#141c2a',gold:'#a8742f',gold2:'#4a2a14',line:'#0d0704'}))}
 const p=KP[part??'malam'];const [g,gd]=rad(p.glow);const sh={flat:1,fill:p.fill,hole:p.hole};const [k,kd]=lin([[0,'#5a3518'],[1,'#22120a']]);
 let weave='';for(let y=0;y<H;y+=4)weave+=`M0,${y}H${W}`;
 return svg(W,H,gd+kd,`<rect width="${W}" height="${H}" fill="#160e09"/><ellipse cx="488" cy="104" rx="270" ry="230" fill="url(#${g})"/><path d="${weave}" stroke="#2a1408" stroke-opacity=".12" stroke-width="1"/>`
 +kayon(520,214,.98,sh)+wayang(410,213,.86,{...sh,flip:1})
 +`<path d="M340,${H+10}C372,262 412,214 466,206C500,205 530,213 ${W+10},216V${H+10}Z" fill="url(#${k})" stroke="#c98a3c" stroke-opacity=".7" stroke-width="1.3"/><path d="M414,240C446,222 480,222 ${W},232M398,262C440,240 490,242 ${W},254M384,284C430,262 490,264 ${W},276" fill="none" stroke="#c98a3c" stroke-opacity=".3" stroke-width="1.3"/>`)}
return { sogan, kelir, parts: { sogan: ['pagi', 'siang', 'malam'], kelir: ['pagi', 'sore'] } };
};

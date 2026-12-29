// Lukisan tema "Lukisan Jepang", dipakai oleh gen_seni.js. Semua digambar
// sendiri dari kode ini, dengan gaya cetak kayu (ukiyo-e): bidang warna rata,
// garis tinta, dan gradasi bokashi.
//   ukiyo: mode terang, cetakan di atas kertas washi.
//   sumi:  mode gelap, sapuan tinta dengan bulan merah.
module.exports = ({ rng, f, smooth, lin, svg }) => {
const INK='#1b2740',FOAM='#fbf4e3';
let uid=0;const id=()=>'j'+uid++;

// ---------- bahan ----------
// Serat kertas washi.
function washi(W,H,c,op,n){const R=rng(31);let s='';for(let i=0;i<n;i++){const x=R()*W,y=R()*H,a=R()*6.28,l=8+R()*26,b=(R()-.5)*14;
 s+=`M${f(x)},${f(y)}q${f(Math.cos(a)*l/2+b)},${f(Math.sin(a)*l/2-b)} ${f(Math.cos(a)*l)},${f(Math.sin(a)*l)}`}
 return `<path d="${s}" fill="none" stroke="${c}" stroke-width=".7" stroke-opacity="${op}"/>`}
// Sisik ombak seigaiha.
function seigaiha(x,y,w,h,r,c,op,fade=true){const p=id(),m=id(),g=id();
 const arcs=(cx,cy)=>[1,.72,.44].map(k=>`<circle cx="${cx}" cy="${cy}" r="${f(r*k)}"/>`).join('');
 const one=(cx,cy)=>`<g><circle cx="${cx}" cy="${cy}" r="${r}" fill="#fff" stroke="none"/>${arcs(cx,cy)}</g>`;
 return `<defs><pattern id="${p}" width="${2*r}" height="${r}" patternUnits="userSpaceOnUse"><g fill="none" stroke="#000" stroke-width="1.3">${one(0,r*.5)}${one(2*r,r*.5)}${one(r,r)}${one(0,r*1.5)}${one(2*r,r*1.5)}</g></pattern>
 <linearGradient id="${g}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#000"/><stop offset=".5" stop-color="#fff"/><stop offset="1" stop-color="${fade?'#000':'#fff'}"/></linearGradient>
 <filter id="${p}i"><feColorMatrix values="0 0 0 0 1 0 0 0 0 1 0 0 0 0 1 -1 0 0 1 0"/></filter>
 <mask id="${m}"><g filter="url(#${p}i)"><rect x="${x}" y="${y}" width="${w}" height="${h}" fill="url(#${p})"/></g></mask><mask id="${m}b"><rect x="${x}" y="${y}" width="${w}" height="${h}" fill="url(#${g})"/></mask></defs>
 <g mask="url(#${m}b)"><rect x="${x}" y="${y}" width="${w}" height="${h}" fill="${c}" opacity="${op}" mask="url(#${m})"/></g>`}
// Matahari atau bulan dengan bokashi.
function disc(x,y,r,a,b,o={}){const [g,gd]=lin([[0,a],[1,b]]);return `<defs>${gd}</defs>${o.glow?`<circle cx="${x}" cy="${y}" r="${r*1.45}" fill="${a}" opacity="${o.glow}"/>`:''}<circle cx="${x}" cy="${y}" r="${r}" fill="url(#${g})"/>`}
// Kabut berlapis suyari-gasumi: pita datar berujung bulat.
function kasumi(x,y,s,c,op,line){const b=[[0,0,150,13],[34,11,170,13],[-22,22,120,13],[66,-11,70,11]];
 return `<g transform="translate(${x},${y}) scale(${s})" opacity="${op}">${b.map(([a,t,w,h])=>`<rect x="${a}" y="${t}" width="${w}" height="${h}" rx="${h/2}" fill="${c}"/>`).join('')}${line?`<g stroke="${line}" stroke-width="1" stroke-linecap="round" opacity=".5"><path d="M44,6H138M58,17H190M-8,28H84M78,-5H122"/></g>`:''}</g>`}
// Gunung Fuji: lereng cekung, salju yang menetes, warnanya memudar ke kaki.
function fuji(x,y,w,h,o){const [g,gd]=lin([[0,o.top],[.55,o.mid],[1,o.foot,o.footA??1]]);const c=id();
 const t=w*.055;const d=`M${f(x-w/2)},${y}C${f(x-w*.27)},${f(y-h*.2)} ${f(x-w*.12)},${f(y-h*.72)} ${f(x-t)},${f(y-h)}l${f(t*.5)},${f(h*.025)}l${f(t*.4)},${f(-h*.03)}l${f(t*.6)},${f(h*.035)}l${f(t*.5)},${f(-h*.03)}C${f(x+w*.12)},${f(y-h*.72)} ${f(x+w*.27)},${f(y-h*.2)} ${f(x+w/2)},${y}Z`;
 const R=rng(o.seed??4);let snow=`M${f(x-w*.3)},${f(y-h*1.1)}H${f(x+w*.3)}V${f(y-h*.62)}`;const n=9;
 for(let i=0;i<=n;i++){const k=1-i/n,cx=x-w*.17+w*.34*k;const low=.5+R()*.13+Math.abs(k-.5)*.28;snow+=`L${f(cx+w*.012)},${f(y-h*(low+.2))}L${f(cx-w*.008)},${f(y-h*(low+(i%2?.0:.1)))}`}
 return `<defs>${gd}<clipPath id="${c}"><path d="${d}"/></clipPath></defs><path d="${d}" fill="url(#${g})"/><g clip-path="url(#${c})"><path d="${snow}Z" fill="${o.snow}" ${o.line?`stroke="${o.line}" stroke-width=".8" stroke-opacity=".6"`:''}/></g>${o.line?`<path d="${d.replace(/Z$/,'')}" fill="none" stroke="${o.line}" stroke-width="${o.lw??1.4}" stroke-opacity="${o.lineA??1}" stroke-linejoin="round"/>`:''}`}
// Cakar buih di bibir ombak.
const claw=(x,y,s,a,fill=FOAM,line=INK)=>`<path transform="translate(${f(x)},${f(y)}) rotate(${f(a)}) scale(${f(s)})" d="M-5,2C-6,-5 -2,-10 4,-10C10,-10 14,-6 14,-1C14,2 12,5 9,6C11,2 10,-2 7,-3C5,-4 3,-3 3,-1C3,1 5,2 5,4C5,7 1,9 -2,7C-4,6 -5,4 -5,2Z" fill="${fill}" stroke="${line}" stroke-width="${f(1.1/s)}" stroke-linejoin="round"/>`;
const cubic=(p,n)=>[...Array(n+1)].map((_,i)=>{const t=i/n,u=1-t;const q=k=>u*u*u*p[0][k]+3*u*u*t*p[1][k]+3*u*t*t*p[2][k]+t*t*t*p[3][k],d=k=>3*u*u*(p[1][k]-p[0][k])+6*u*t*(p[2][k]-p[1][k])+3*t*t*(p[3][k]-p[2][k]);return [q(0),q(1),Math.atan2(d(1),d(0))*57.3]});
// Ombak laut berjajar dengan punggung berbuih, untuk kaki halaman.
function swell(W,H,y,len,amp,shift,cols,o={}){const g=lin([[0,cols[0]],[1,cols[1]]]),c=id();let d=`M-40,${H+20}V${f(y)}`,foam='',lines='';
 for(let x=-len+shift;x<W+len;x+=len){
  d+=`C${f(x+len*.22)},${f(y+amp*.5)} ${f(x+len*.42)},${f(y-amp*.1)} ${f(x+len*.6)},${f(y-amp)}C${f(x+len*.72)},${f(y-amp*1.3)} ${f(x+len*.86)},${f(y-amp*.9)} ${f(x+len*.84)},${f(y-amp*.45)}C${f(x+len*.76)},${f(y-amp*.75)} ${f(x+len*.74)},${f(y-amp*.1)} ${f(x+len)},${f(y+amp*.2)}`;
  for(let k=1;k<4;k++)lines+=`M${f(x+len*(.1-k*.02))},${f(y+amp*(.3+k*.3))}C${f(x+len*.34)},${f(y+amp*(.35+k*.3))} ${f(x+len*.5)},${f(y+amp*(-.3+k*.34))} ${f(x+len*(.64+k*.012))},${f(y-amp*(.85-k*.3))}`;
  if(o.foam)[...cubic([[x+len*.5,y-amp*.75],[x+len*.62,y-amp*1.25],[x+len*.8,y-amp*1.25],[x+len*.86,y-amp*.55]],6)].forEach(([a,b,r],i)=>foam+=claw(a,b,amp*(.021+(i%3)*.006)*(o.foamS??1),r*.6+(i-3)*8,o.fc??FOAM,o.line??INK))}
 d+=`V${H+20}Z`;
 return `<defs>${g[1]}<clipPath id="${c}"><path d="${d}"/></clipPath></defs><path d="${d}" fill="url(#${g[0]})" stroke="${o.line??INK}" stroke-width="${o.lw??1.3}" stroke-linejoin="round"/><path clip-path="url(#${c})" d="${lines}" fill="none" stroke="${o.ray??'#a9c6d6'}" stroke-width="${o.rw??2}" stroke-opacity="${o.ra??.8}" stroke-linecap="round"/>${foam}`}
// Hanya di sisi kanan sampul: di kiri ada tulisan sampai tepi bawah.
function side(W,H,x){const m=id();return `<defs><linearGradient id="${m}g"><stop offset=".62" stop-color="#fff" stop-opacity="0"/><stop offset=".76" stop-color="#fff"/></linearGradient><mask id="${m}"><rect width="${W}" height="${H}" fill="url(#${m}g)"/></mask></defs><g mask="url(#${m})">${x}</g>`}
// Bangau terbang.
function crane(x,y,s,a=0,o={}){const w=o.white??'#fdf8ea',k=o.ink??INK;return `<g transform="translate(${x},${y}) rotate(${a}) scale(${s})" stroke="${k}" stroke-width=".9" stroke-linejoin="round" stroke-linecap="round">
 <path d="M14,4L38,12M15,3L39,9" fill="none"/>
 <path d="M-2,-2C-8,-14 -4,-30 10,-40C9,-34 12,-32 16,-33C13,-29 15,-26 19,-27C15,-22 16,-19 20,-19C14,-14 12,-8 10,0Z" fill="${w}"/><path d="M10,-40C9,-34 12,-32 16,-33C13,-29 15,-26 19,-27C15,-22 16,-19 20,-19C15,-15 13,-11 12,-7C9,-18 6,-26 10,-40Z" fill="${k}"/>
 <path d="M-30,-1C-22,-6 -12,-6 -4,-3C6,-5 14,-1 20,5C10,8 0,7 -8,3C-16,0 -24,-1 -30,-1Z" fill="${w}"/>
 <path d="M12,0C18,0 23,3 25,8C20,8 14,7 10,5Z" fill="${k}"/>
 <path d="M-30,-1L-39,1L-30,1.6Z" fill="${k}"/><circle cx="-28" cy="-1.8" r="1.7" fill="#d2402b" stroke="none"/>
 <path d="M-2,1C-10,10 -8,24 2,33C2,28 5,27 8,29C7,25 9,23 13,24C10,19 11,16 15,16C11,11 9,7 8,3Z" fill="${w}"/><path d="M2,33C2,28 5,27 8,29C7,25 9,23 13,24C10,19 11,16 15,16C12,13 10,10 9,8C6,15 0,22 2,33Z" fill="${k}"/></g>`}
// Pinus matsu: batang meliuk dan gumpalan daun bergerigi.
function matsu(x,y,s,o={}){const g=o.leaf??['#2f6b4f','#1f4b41'],k=o.line??INK;const [l,ld]=lin([[0,g[0]],[1,g[1]]]);
 const tuft=(cx,cy,w,h)=>{const n=9;let d=`M${f(cx-w)},${f(cy)}`;for(let i=0;i<n;i++){const a=Math.PI*(1-(i+.5)/n),b=Math.PI*(1-(i+1)/n);d+=`Q${f(cx+Math.cos(a)*w*1.18)},${f(cy-Math.sin(a)*h*1.25)} ${f(cx+Math.cos(b)*w)},${f(cy-Math.sin(b)*h)}`}d+=`Q${f(cx)},${f(cy+h*.45)} ${f(cx-w)},${f(cy)}Z`;let r='';for(let i=1;i<6;i++)r+=`M${f(cx-w*.8+i*w*.27)},${f(cy)}l${f((i-3)*w*.05)},${f(-h*.5)}`;return `<path d="${d}" fill="url(#${l})" stroke="${k}" stroke-width="1.1" stroke-linejoin="round"/><path d="${r}" stroke="${o.vein??'#8db98f'}" stroke-width=".8" stroke-opacity=".7" fill="none"/>`};
 return `<g transform="translate(${x},${y}) scale(${s})"><defs>${ld}</defs><path d="M-5,2C-3,-16 -14,-24 -8,-42C-4,-54 10,-56 8,-74L12,-74C16,-56 2,-50 0,-38C-3,-24 6,-16 5,2ZM-8,-36C-18,-42 -26,-42 -34,-46L-33,-49C-24,-46 -16,-46 -7,-41ZM4,-52C14,-54 22,-52 32,-56L33,-53C24,-49 14,-49 4,-47Z" fill="${o.bark??'#6b4634'}" stroke="${k}" stroke-width="1.1" stroke-linejoin="round"/>${tuft(-34,-47,19,10)}${tuft(33,-54,20,11)}${tuft(9,-74,23,14)}${tuft(-13,-62,15,9)}</g>`}
// Ranting sakura.
function sakura(x,y,s,flip,o={}){const R=rng(17),k=o.line??INK;const br=[[[-14,20],[40,30],[80,8],[170,34]],[[52,22],[84,34],[96,56],[128,66]],[[84,17],[110,2],[132,-2],[152,-14]]];
 let b='';br.forEach((c,j)=>{b+=`<path d="M${c[0]}C${c[1]} ${c[2]} ${c[3]}" fill="none" stroke="${k}" stroke-width="${j?3:6}" stroke-linecap="round"/><path d="M${c[0]}C${c[1]} ${c[2]} ${c[3]}" fill="none" stroke="${o.bark??'#7a5240'}" stroke-width="${j?1.4:3.6}" stroke-linecap="round"/>`});
 const fl=(cx,cy,r,a)=>{let p='';for(let i=0;i<5;i++)p+=`<path transform="rotate(${a+i*72})" d="M0,0C${-r*.66},${-r*.3} ${-r*.56},${-r*.95} ${-r*.16},${-r}L0,${-r*.8}L${r*.16},${-r}C${r*.56},${-r*.95} ${r*.66},${-r*.3} 0,0Z"/>`;return `<g transform="translate(${f(cx)},${f(cy)})" fill="${o.petal??'#f3b7b4'}" stroke="${k}" stroke-width=".8" stroke-linejoin="round">${p}<circle r="${r*.17}" fill="#c4402f" stroke="none"/></g>`};
 const at=[[14,24,12],[38,20,10],[64,24,13],[92,20,11],[118,24,12],[146,28,10],[168,36,9],[86,44,10],[112,60,11],[130,68,8],[118,0,10],[140,-6,9],[26,38,8]];
 return `<g transform="translate(${x},${y}) scale(${s*flip},${s})">${b}${at.map(([a,c,r])=>fl(a,c,r,R()*72)).join('')}</g>`}
// Tanah pantai di kanan sampul: tempat tanaman pengguna tumbuh (GardenPainter
// berdiri di y = 206 + (x - 466) * .1).
function shore(W,H,c,line){const [g,gd]=lin([[0,c[0]],[1,c[1]]]);return `<defs>${gd}</defs><path d="M404,${H+10}C424,268 432,214 466,206C500,205 530,213 ${W+10},216V${H+10}Z" fill="url(#${g})" stroke="${line}" stroke-width="1.4"/><path d="M470,224C492,218 522,228 548,224M452,246C478,238 500,248 520,244M536,248C546,246 552,248 ${W},247M440,270C470,260 500,272 530,264" fill="none" stroke="${line}" stroke-opacity=".28" stroke-width="1.2"/>`}

// ---------- UKIYO (terang) ----------
const PART={
 sore:{sky:[[0,'#e9785a'],[.32,'#f3b48a'],[.75,'#f8e3c0'],[1,'#f6ead0']],sun:['#c9321f','#e0573c'],sy:92,fuji:{top:'#7a3f3a',mid:'#b8705a',foot:'#efd2ae'},mist:'#fbeed2',land:['#6f9166','#4c7358']},
 pagi:{sky:[[0,'#9fb9d6'],[.4,'#e9cfcf'],[.8,'#fae6cc'],[1,'#fbf0dc']],sun:['#e8674d','#f3a083'],sy:132,fuji:{top:'#4d5f8c',mid:'#8c97b6',foot:'#ecdcd2'},mist:'#fff6ea',land:['#8bab84','#5f8a70']},
 siang:{sky:[[0,'#2f6d9e'],[.3,'#7fb0c8'],[.75,'#d8e6da'],[1,'#f3edd4']],sun:['#d2402b','#e2654a'],sy:78,fuji:{top:'#2b4f82',mid:'#5b86a8',foot:'#d5e2d4'},mist:'#fbf4e0',land:['#7fa468','#517f58']},
 malam:{sky:[[0,'#0f1c3c'],[.4,'#24407a'],[.8,'#6d83a8'],[1,'#b9bdc4']],sun:['#fbf0cd','#f0dba4'],sy:84,fuji:{top:'#1a2a52',mid:'#3f5788',foot:'#8f9fba'},mist:'#c3c9d6',land:['#36595c','#203e4a'],night:1},
};
function ukiyo(kind,W,H,part){
 let o='',sd='';const [pg,pd]=lin([[0,'#eec4a0'],[.1,'#f4dcbc'],[.24,'#f6ead4'],[1,'#f5ecd8']]);
 const sea=(y,k)=>swell(W,H,y,150*k,20*k,-20,['#b9cdd0','#cfdcd6'],{line:'#6d8ba0',lw:1,ray:'#f5ecd8',ra:.8,rw:1.5*k})
  +swell(W,H,y+34*k,176*k,27*k,-70,['#4f83a6','#6d9db5'],{foam:1,ray:'#d9e7e4',rw:1.8*k})+swell(W,H,y+74*k,210*k,30*k,10,['#1d4272','#2c5f90'],{foam:1,ray:'#7fa9c4',rw:2.4*k});
 if(kind=='hp'){
  o=`<rect width="${W}" height="${H}" fill="url(#${pg})"/>`+disc(300,96,46,'#dd5a41','#eb9477')
  +fuji(150,214,430,118,{top:'#8fa3bb',mid:'#c3cbd0',foot:'#f3e8d4',snow:'#fbf5e6',line:'#6f819c',lineA:.55,lw:1})
  +kasumi(250,120,.9,'#faf1de',.95)+kasumi(-30,168,1.15,'#faf1de',.95)+kasumi(20,36,.75,'#faf1de',.7)+kasumi(262,190,1,'#faf1de',.9)
  +seigaiha(0,250,W,H-400,22,'#b7a47c',.2)
  +crane(276,30,.42,-8)+crane(248,15,.28,-4)+sea(H-92,1);
 }else if(kind=='lebar'){
  o=`<rect width="${W}" height="${H}" fill="url(#${pg})"/>`+disc(1060,130,74,'#e58670','#f0b497')
  +fuji(700,352,1040,232,{top:'#8fa3bb',mid:'#c3cbd0',foot:'#f3e8d4',snow:'#fbf5e6',line:'#6f819c',lineA:.55,lw:1.3})
  +kasumi(930,166,1.7,'#faf1de',.95)+kasumi(330,250,2,'#faf1de',.95)+kasumi(300,60,1.4,'#faf1de',.7)+kasumi(980,300,1.9,'#faf1de',.9)
  +seigaiha(0,370,W,H-530,30,'#b7a47c',.2)
  +crane(470,110,1,-8)+crane(400,150,.7,-4)+crane(540,72,.6,-10)+sea(H-86,1.25);
 }else{
  const p=PART[part??'sore'];const [s,sk]=lin(p.sky);sd=sk;const line=p.night?'#0f1a33':INK,fc=p.night?'#dfe3ea':FOAM;
  const stars=()=>{const R=rng(12);let t='';for(let i=0;i<22;i++)t+=`<circle cx="${f(380+R()*180)}" cy="${f(R()*110)}" r="${f(.5+R()*.8)}" fill="#fbf0cd" opacity="${f(.4+R()*.6)}"/>`;return t};
  const [w1,wd1]=lin([[0,'#17345f'],[.6,'#1f4272'],[1,'#1c3b68']]),[w2,wd2]=lin([[0,'#4f86aa'],[1,'#2a5b8b']]);const cw=id();
  // Badan ombak: bidang tenang di kiri tempat angka, bibirnya melengkung ke kanan.
  const body=`M-20,-20H372C404,-18 452,14 470,66C474,80 474,92 468,100C456,72 430,62 414,82C392,112 404,168 446,204C470,224 520,236 ${W+20},240V${H+20}H-20Z`;
  const lip=cubic([[372,-20],[404,-18],[452,14],[470,66]],11).concat(cubic([[468,100],[456,72],[430,62],[414,82]],7));
  let rays='';for(let k=0;k<7;k++)rays+=`M${352-k*13},-20C${380-k*13},${20+k*3} ${372-k*12},${70+k*4} ${372-k*10},${100+k*6}C${372-k*9},${160+k*8} ${410-k*8},${212+k*9} ${470-k*4},${232+k*10}`;
  o=`<defs>${wd1}${wd2}<clipPath id="${cw}"><path d="${body}"/></clipPath></defs><rect width="${W}" height="${H}" fill="url(#${s})"/>`+(p.night?stars():'')
  +disc(514,p.sy,33,p.sun[0],p.sun[1],{glow:p.night?.14:0})+fuji(500,214,250,104,{...p.fuji,snow:p.night?'#dfe4ee':'#fdf7e8',line,lw:1.2})
  +kasumi(478,158,.55,p.mist,.92)+kasumi(400,176,.6,p.mist,.85)+(p.night?'':crane(540,44,.36,-10))
  +shore(W,H,p.land,line)
  +`<path d="${body}" fill="url(#${w1})" stroke="${line}" stroke-width="1.6"/><g clip-path="url(#${cw})"><path d="${rays}" fill="none" stroke="#5d93b5" stroke-width="3.4" stroke-opacity=".62"/><path d="M366,-20C420,0 440,40 414,84C392,114 404,168 446,204C420,196 380,150 384,96C388,60 400,30 366,-20Z" fill="url(#${w2})" opacity=".9"/></g>`
  +shore(W,H,p.land,line)
  +lip.map(([a,b,r],i)=>{const n=[-Math.sin(r/57.3),Math.cos(r/57.3)];return claw(a+n[0]*7,b+n[1]*7,.62+(i%3)*.12,r+30,fc,line)}).join('')
  +lip.map(([a,b,r],i)=>claw(a,b,(i<12?.86:.6)+[.0,.42,.16,.3][i%4],r-34+[0,26,-12,14][i%4],fc,line)).join('')
  +[[482,84],[476,116],[492,104],[462,120],[486,62]].map(([a,b],i)=>`<circle cx="${a}" cy="${b}" r="${1.4+i%3*.7}" fill="${fc}" stroke="${line}" stroke-width=".6"/>`).join('')
  +side(W,H,swell(W,H+12,H-14,86,13,26,['#2a5b8b','#17345f'],{foam:1,foamS:1.1,line,fc,ray:'#6fa0bf',rw:1.5}));
 }
 return svg(W,H,pd+sd+filters,o+washi(W,H,'#8a6f45',.16,Math.round(W*H/2600))+`<rect width="${W}" height="${H}" filter="url(#kayu)" opacity=".5"/>`)}

// ---------- SUMI (gelap) ----------
// Gunung dari sapuan tinta: tepi atas pekat, larut ke bawah.
function wash(W,y,h,seed,c,a){const R=rng(seed),p=[];const n=Math.max(7,Math.round(W/70));for(let i=-1;i<=n+1;i++)p.push([i*W/n+(R()-.5)*W/n*.7,y-(i%2?1:.3)*h*(.25+R()*.95)]);p[0][0]=-40;p[p.length-1][0]=W+40;const [g,gd]=lin([[0,c,a],[.5,c,a*.35],[1,c,0]]);
 return `<defs>${gd}</defs><path d="${smooth(p)}L${W+40},${y+h*1.1}H-40Z" fill="url(#${g})" filter="url(#kuas)"/>`}
function bamboo(x,y,h,s,c,a,lean=0){let o=`<g transform="translate(${x},${y}) rotate(${lean})" opacity="${a}" filter="url(#kuas)">`;const n=6;const m=id();for(let i=0;i<n;i++){const t=-h*i/n;o+=`<path d="M0,${f(t-2)}V${f(t-h/n+3)}" stroke="${c}" stroke-width="${s*(1-i*.08)}" stroke-linecap="round"/>`}
 const lf=(a1,b1,r,l)=>`<path transform="translate(${a1},${f(b1)}) rotate(${r})" d="M0,0C${l*.3},${-l*.14} ${l*.7},${-l*.1} ${l},0C${l*.6},${l*.07} ${l*.25},${l*.08} 0,0Z" fill="${c}"/>`;
 [[0,-h*.98,[20,60,110,160]],[0,-h*.82,[10,40,150,175]],[0,-h*.62,[25,55,140]],[0,-h*.45,[30,160]]].forEach(([q,b,rs])=>rs.forEach((r,i)=>o+=lf(q,b,r,s*(4.6+i%2*1.6))));return `<defs><linearGradient id="${m}g" x1="0" y1="0" x2="0" y2="1"><stop offset=".45" stop-color="#fff"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient><mask id="${m}" maskUnits="userSpaceOnUse" x="${x-160}" y="${y-h-60}" width="320" height="${h+64}"><rect x="${x-160}" y="${y-h-60}" width="320" height="${h+64}" fill="url(#${m}g)"/></mask></defs><g mask="url(#${m})">${o}</g></g>`}
const SPART={
 malam:{sky:[[0,'#151210'],[.6,'#231d19'],[1,'#3a2d26']],moon:['#c93a26','#e0664a'],my:96},
 pagi:{sky:[[0,'#1c1a20'],[.55,'#4c3f44'],[1,'#b98a78']],moon:['#e98a6b','#f3b796'],my:138},
 sore:{sky:[[0,'#1d1210'],[.5,'#5a251a'],[1,'#c4583a']],moon:['#e8512f','#f39a5c'],my:120},
};
function sumi(kind,W,H,part){
 const cream='#e9dcc6';let o='',d='';
 const foot=(y,k)=>swell(W,H,y,150*k,20*k,-20,['#2b2622','#1f1b18'],{line:'#6f6355',lw:1,ray:'#8d7f6e',ra:.35,rw:1.4*k})+swell(W,H,y+36*k,176*k,27*k,-70,['#2f2925','#1c1815'],{foam:1,line:'#15110e',fc:'#cdbfa8',ray:'#a39480',ra:.4,rw:1.7*k})+swell(W,H,y+76*k,210*k,30*k,10,['#3a211a','#1c1411'],{foam:1,line:'#15110e',fc:'#e2d5bf',ray:'#c1523a',ra:.5,rw:2*k});
 if(kind!='sampul'){const wide=kind=='lebar',k=wide?1.3:1;const [g,gd]=lin([[0,'#221c18'],[.3,'#191512'],[1,'#15110e']]);d=gd;
  o=`<rect width="${W}" height="${H}" fill="url(#${g})"/>`+(wide?disc(1060,120,70,'#8f2b1d','#5e2218',{glow:.1}):disc(304,88,44,'#8f2b1d','#5e2218',{glow:.1}))
  +wash(W,wide?290:200,wide?170:96,8,'#8c8073',.34)+wash(W,wide?380:262,wide?150:90,21,'#6e6358',.34)
  +kasumi(wide?900:236,wide?160:112,wide?1.6:.9,'#2c2520',.9)+kasumi(wide?320:-20,wide?250:176,wide?1.9:1.1,'#241e1a',.9)
  +seigaiha(0,wide?380:270,W,H-(wide?530:420),wide?30:22,'#d8c6a6',.045)
  +bamboo(wide?1262:384,wide?470:330,wide?420:270,wide?10:7,'#53493f',.4,-5)+bamboo(wide?1226:366,wide?470:330,wide?330:200,wide?7:5,'#453c34',.4,-9)
  +(wide?crane(470,110,1,-8,{white:cream,ink:'#0f0c0a'})+crane(400,150,.7,-4,{white:cream,ink:'#0f0c0a'}):crane(276,30,.42,-8,{white:cream,ink:'#0f0c0a'})+crane(248,15,.28,-4,{white:cream,ink:'#0f0c0a'}))+foot(H-(wide?130:128),k);
 }else{const p=SPART[part??'malam'];const [s,sd]=lin(p.sky);d=sd;
  o=`<rect width="${W}" height="${H}" fill="url(#${s})"/>`+disc(500,p.my,52,p.moon[0],p.moon[1],{glow:.13})
  +wash(W,190,120,5,'#8c8073',.5)+fuji(470,222,300,112,{top:'#14100e',mid:'#3b322c',foot:'#6b5d50',footA:.2,snow:'#e6d9c3',line:'#0f0c0a',lw:1})
  +kasumi(420,150,.7,'#2a231f',.85)+kasumi(300,184,.9,'#2a231f',.8)+wash(W,236,60,14,'#4a4038',.9)
  +shore(W,H,['#3a342c','#1d1916'],'#0f0c0a')
  +crane(424,70,.55,-8,{white:cream,ink:'#0f0c0a'})+crane(392,96,.36,-4,{white:cream,ink:'#0f0c0a'})
  +sakura(W+4,-2,.62,-1,{line:'#0f0c0a',bark:'#5b4638',petal:'#e8a79c'})
  +side(W,H,swell(W,H+12,H-14,86,13,26,['#3a211a','#1c1411'],{foam:1,foamS:1.1,line:'#0f0c0a',fc:'#e2d5bf',ray:'#c1523a',ra:.6,rw:1.5}));
 }
 return svg(W,H,d+filters,o+washi(W,H,'#e9dcc6',.05,Math.round(W*H/2600)))}
// kuas: tepi kasar bekas bulu kuas. kayu: urat papan cetak.
const filters=`<filter id="kuas" x="-5%" y="-10%" width="110%" height="120%"><feTurbulence type="fractalNoise" baseFrequency=".035" numOctaves="3" seed="6"/><feDisplacementMap in="SourceGraphic" scale="7"/></filter><filter id="kayu" x="0" y="0" width="1" height="1"><feTurbulence type="fractalNoise" baseFrequency=".006 .5" numOctaves="2" seed="3"/><feColorMatrix values="0 0 0 0 .45  0 0 0 0 .33  0 0 0 0 .18  0 0 0 .5 -.17"/></filter>`;
return { ukiyo, sumi, parts: { ukiyo: ['pagi', 'siang', 'malam'], sumi: ['pagi', 'sore'] } };
};

// Crate prints for the Platanera export office. One plate and spot inks per department.
const repeat=(n,draw)=>Array.from({length:n},(_,i)=>draw(i)).join('')
function seal(){
return `<svg class="mark" viewBox="0 0 100 100" aria-hidden="true">
<circle cx="50" cy="50" r="46" fill="#b33522" stroke="#672416" stroke-width="2"/>
<circle cx="50" cy="50" r="42" fill="#164f3d" stroke="#ffd360" stroke-width="3"/>
<circle cx="50" cy="50" r="33" fill="#f9c844" stroke="#fcf2b7" stroke-width="1.4"/>
${repeat(36,i=>'<circle cx="50" cy="12" r="1.25" fill="#fad76b" transform="rotate('+i*10+' 50 50)"/>')}
<path d="M22 61Q15 37 44 25L33 37L48 31L25 60M42 64Q49 25 81 32L70 36L79 37L72 40L75 43L66 44L71 48L57 51Z" fill="#118454"/>
<path d="M51 55L73 35M26 52L39 33" stroke="#e7cc64" stroke-width="2"/>
${repeat(3,i=>`<g transform="translate(${6*i} ${5*i})rotate(${i*-11} 42 50)"><path d="M22 38Q33 58 56 37L61 25L66 27L65 35C67 58 34 80 20 42Z" fill="#dc8420" stroke="#633619" stroke-width="1.6"/><path d="M22 40Q39 59 59 36L63 34Q48 72 22 40" fill="#ffe64a"/><path d="M30 49Q43 57 55 44" fill="none" stroke="#fff7aa" stroke-width="2"/></g>`)}
<path d="M5 63Q48 78 95 63L91 80Q48 94 9 80Z" fill="#b22c1c" stroke="#ffe999" stroke-width="2"/>
<path id="brandcurve" d="M5 74Q48 90 95 74" fill="none"/><text font-family="Rockwell,Georgia" font-weight="bold" font-size="12" fill="#fff2b9"><textPath href="#brandcurve" text-anchor="middle" startOffset="50%">B &amp; C</textPath></text></svg>`}
function scenic(id){
const sea=[0,6,9].includes(id),rail=[3,7].includes(id),night=id==4
const palm=(x,y,k,dir=1)=>`<g transform="translate(${x} ${y}) scale(${dir*k} ${k})">
<path d="M-17 95Q-22 41 1 0Q-14 39 -8 96Z" fill="#53301e"/>
<path d="M-15 91Q-20 44 0 0" stroke="#b57032" stroke-width="2" fill="none"/>
${[-173,-141,-107,-65,-24,16,54,108].map((r,i)=>`<g transform="rotate(${r})scale(${i%2?.72:1} .9)"><path d="M0 0Q28 -22 60 3L44 1L47 4L29 1L34 4L21 2L24 5Q12 1 0 0" fill="${i%2?'#215e36':'#103f34'}"/><path d="M0 0Q25 -14 53 0Q25 -9 0 0" fill="#7e9d37"/></g>`).join('')}</g>`
const home=(x,y,k)=>`<g transform="translate(${x} ${y})scale(${k})"><path d="M0 0H60V27H0Z" fill="#ffd577"/><path d="M0 0L13 -15L26 0V27H0" fill="#ffe8a6"/><path d="M-4 1L12 -17H49L66 1H27L12 -13L0 2" fill="#a53123"/><path d="M15 -15H48L60 -3H26" fill="#e05325"/><path d="M7 27V8H18V27M29 6H37V22H29M40 6H48V22H40M51 6H59V22H51" fill="#16504a"/></g>`
const ship=`<g transform="translate(243 27)"><path d="M-16 50L111 49L97 61H-4Z" fill="#ae341f"/><path d="M-22 42L115 39L109 52H-11" fill="#173c38"/><path d="M0 40V34H27V29H40V20H79V27H89V40Z" fill="#fff2c3"/><path d="M44 21V7H54V21" fill="#cb3621"/><path d="M44 8V4H54V8M38 27H81M21 34H95M12 41V0M97 40V-5" fill="none" stroke="#2c3227" stroke-width="2.4"/>
<path d="M-16 42L12 2L52 40L97 -3L112 40M12 2L97 -3" stroke="#493822" fill="none" stroke-width=".9"/>
<path d="M96 -5L76 -5L89 -2L76 1L96 2" fill="#c03924"/>
${repeat(7,i=>'<rect x="'+(41+i*6)+'" y="29" width="4" height="3" fill="#14413b"/>')}
${repeat(3,i=>'<path d="M'+(180+i*15)+' '+(22-i%2*7)+'q5 -3 9 2q1 -5 9 -5" fill="none" stroke="#123e39" stroke-width="1.6" transform="translate(-230 -12)"/>')}</g>`
const train=`<g transform="translate(195 32)"><path d="M-30 52H226" stroke="#4e351c" stroke-width="4"/>
${repeat(2,i=>`<g transform="translate(${i*48} 0)"><path d="M0 20H46V45H0Z" fill="#ae4620"/><path d="M3 24H43L3 41H43L3 24M23 23V42" fill="none" stroke="#efb653" stroke-width="2"/><circle cx="8" cy="45" r="6"/><circle cx="39" cy="45" r="6"/></g>`)}
<path fill="#183b30" d="M98 44V8H92V4H132V9H127V22H141V14H152V22H167L161 3H185L178 21H187V39L201 49H174L165 42Z"/><path fill="#eac44d" d="M104 12H119V25H104ZM132 25H184V28H132Z"/>
${repeat(4,i=>`<circle cx="${111+i*21}" cy="42" r="10" stroke="#cb4320" stroke-width="3" fill="#2d3528"/>`)}
<path d="M110 43H170" stroke="#ffd982" stroke-width="2"/>
${repeat(8,i=>`<ellipse cx="${170-i*13}" cy="${-3-i*2}" rx="${8+i*2}" ry="${4+i}" fill="#fff0c9"/>`)}</g>`
const crate=(x,y,k)=>`<g transform="translate(${x} ${y}) scale(${k})"><path fill="#b65821" stroke="#502f21" stroke-width="2" d="M0 0H42V31H0Z"/><path d="M2 3H40M2 27H40M2 6L40 25M2 25L40 6" stroke="#f7b949" stroke-width="3"/><ellipse cx="21" cy="15" rx="10" ry="7" fill="#1f5345" stroke="#fada72"/><path d="M14 13Q21 19 28 11Q23 25 14 13" fill="#ffdf52"/></g>`
const warehouse=`<path fill="#722b1e" d="M315 54V13H327V54M337 54V4H349V54"/><path fill="#f7cd78" d="M315 17H327V23H315M337 9H349V14H337"/>
${home(219,48,1.65)}${crate(282,48,.74)}${crate(266,68,.8)}${crate(303,68,.8)}`
const sail=`<path d="M216 75L364 71L348 89H230Z" fill="#693321"/><path d="M220 78L359 74" stroke="#eba134" stroke-width="4"/>
${repeat(3,j=>`<g transform="translate(${255+j*37} ${j*4})"><path d="M0 8V75" stroke="#3b2a15" stroke-width="2"/><path d="M2 16L33 29V65L2 61Z" fill="#fff6ca" stroke="#bc8c4c"/><path d="M0 9H-24L0 16" fill="#be3420"/></g>`)}<path d="M252 22L218 71L252 63Z" fill="#fff4d8"/>`
const treasury=`<path fill="#fff5c4" d="M230 34L282 9L338 34V78H230Z"/><path fill="#a93320" d="M219 38L282 5L350 38ZM224 76H343V82H224Z"/><path fill="#ecad4b" d="M241 32L282 11L325 32Z"/><path fill="#1a5547" d="M232 41H335V74H232Z"/>
${repeat(7,j=>`<path fill="#ffecbb" d="M${235+j*15} 39h7v37h-7Z"/>`)}
<circle cx="282" cy="24" r="7" fill="#a93320"/>`
const plantation=home(209,58,.84)+repeat(5,j=>palm(264+24*j,38+j%2*9,.52,j%2?1:-1))
const motif=[ship,plantation,warehouse,train,home(195,56,1.1),home(190,56,1)+home(238,48,1.5)+home(328,56,1),sail,train,treasury,ship+crate(183,54,1)+crate(218,65,.92)][id]
return `<svg viewBox="0 0 500 100" aria-hidden="true">
<defs><linearGradient id="sky" x2="0" y2="1"><stop stop-color="${night?'#323e68':id==3?'#638da2':rail?'#dd7442':'#65b8ac'}"/><stop offset=".66" stop-color="#f8d673"/></linearGradient></defs>
<path fill="url(#sky)" d="M0 0H500V100H0Z"/>
${repeat(18,i=>`<path fill="#ffeb9b" opacity=".32" transform="rotate(${i*10-90} 265 62)" d="M265 62L253 -90H266Z"/>`)}
<circle cx="265" cy="57" r="43" fill="#fff0aa"/><circle cx="265" cy="57" r="38" fill="#ffc438"/>
<path d="M0 77L96 37L167 58L213 29L241 52L270 61L344 44L387 57L447 22L500 65V100H0" fill="#528a68"/>
<path d="M0 70L164 66L212 33L193 57L233 60L265 74L335 58L350 65L390 48L438 60L500 54V100H0" fill="#226256"/>
<path d="M0 65Q257 56 498 70V100H0" fill="${sea?'#2b9287':'#a7b339'}"/>
${repeat(24,i=>`<path d="M${i*37%410} ${65+i*7%35}h${12+i*13%50}" stroke="#ffe885" stroke-width="1.5"/>`)}
${motif}
${!sea&&!rail?'<path d="M115 100L230 75H355L462 100" fill="#47834a"/>'+repeat(15,i=>`<path d="M${i*9+227} 77L${i*19+110} 100" stroke="#ced04c" stroke-width="4"/>`):''}
${night?'<path d="M285 96L295 26M330 96L320 26M289 57L329 90M326 57L287 90M286 55H332M294 26V49H322V26M283 27L307 14L334 27Z" fill="#17332e" stroke="#17332e" stroke-width="5"/><path d="M298 31H318V41H298" fill="#ffdc6a"/>':''}
${palm(172,34,.65,-1)}${palm(395,32,.92,-1)}${palm(450,10,1.25)}${palm(476,43,.9)}
<path d="M0 80Q145 69 211 89L255 101H0M338 100Q398 65 500 65V100" fill="#173f2f"/>
${repeat(14,i=>`<path transform="translate(${i<7?130+i*10:330+i*12} 102) rotate(${i*49%90-45})" d="M0 0Q-16 -23 0 -${20+i%4*6}Q14 -12 0 0" fill="${['#479141','#225837','#89ac37'][i%3]}"/>`)}</svg>`}
function plate(name,links){
 const i=pages.indexOf(tab)
 return '<div class="label">'+scenic(i)+seal()+'<div class="type"><small>Puerto Platanera &nbsp; ★ &nbsp; Form '+(i+1)+'–B</small><h1>'+name+'</h1><span>'+['Daily crop & export returns','District land register','Equipment & power','Dispatch office','Garrison report','Council proceedings','Order book','Gulf railway concessions','Treasurer’s statement','Pier office'][i]+'</span></div><div class="links">'+links+'</div></div>'
}

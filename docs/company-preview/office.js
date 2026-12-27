let folded=false
function manifest(d){
 return title('Manifest',goBtn('Sign orders →','Shipping'))+
 stats(['To load',d.sold,'Crates booked'],['Fleet space',d.steps[4],'Crates per sailing'],['Cold slots',d.on?12*count('Fridge'):0,'Refrigerated'],['Total storage',d.store,'Including cold slots'] )+
 panel('Pier tally  •  Day 15',table(['Destination','Crates','Gross sale','Toll','After toll'],d.book.map(([n,q,v])=>[n,q,money(q*v),money(n=='Memphis'?d.toll:0),money(q*v-(n=='Memphis'?d.toll:0))])),'<small>Depart 10 am</small>')+
 panel('Warehouse forecast',table(['Crates','Day 15','Day 16','Day 17','Day 18'],forecast(d).map((r,i)=>i==5?total(r):r)),goBtn('Add racks →','Warehouse'))+
 '<p>Earliest expiry loads first. Day 15 orders only. The forecast assumes two days of dry storage or four days chilled. Overflow stays outside.</p>'
}
function port(d){
 const dispatch=[
 ['Pier office',d.out-d.sold+' more crates can sail on the next tide. Check the order book before we cast off.','Shipping','Order book'],
 ['Field report',names[site]+' sends '+d.haul[site]+' of '+d.harvest[site]+' crates to port daily. Check cart schedules before planting more.','Transport','Cart routes'],
 ['Engineer',d.on?'Power in reserve, '+(d.power-d.load)+' units. A new belt draws two. Mind the cold room.':'Overload at the power house. Fridges and belts are offline. Install another generator.','Production','Check output'],
 ['Cart station','San Marcos patrol reports trouble along the pass. Check the garrison roster.','Defense','Garrison'],
 ['Watchtower','Patrols east of San Marcos. Reinforcements expected tomorrow at four.','Plantations','Hire guards'],
 ['Council','Imperial Fruit has offered eight percent. Three days left before the vote.','Ledger','Check cash'],
 ['Purser',d.sold+' crates on the books. Check the pier count before departure.','Manifest','Load sheet'],
 ['Gulf office','Memphis buyers request fruit by rail. Check terms via New Orleans.','Shipping','View orders'],
 ['Treasurer',money(d.share)+' due to partner villages when these orders pay.','Partners','View terms'],
 ['Warehouse',forecast(d)[4][1]+' crates over storage on Day 15. Check dry and cold capacity before the next harvest.','Warehouse','Storage']
 ][pages.indexOf(tab)]
 return '<div class="ticket"><div class="row wire">Platanera Telegraph<span class="seal">'+dispatch[0]+'</span></div><p>'+dispatch[1]+'</p>'+row('<span class="hand">D. 14 &nbsp; · &nbsp; 8.00 am</span>',goBtn(dispatch[3]+' →',dispatch[2]))+'</div>'
}
function changeView(mode){view=mode;render();if(innerWidth<=1050)$('aside').scrollIntoView()}
function fold(){folded=!folded;render()}
function render(){
 const d=model();window.d=d
 const modes=['Port','Island','America']
 const views=modes.map((key,i)=>b(['Port','Island','US rail'][i],"changeView('"+key+"')",view==key?'active':'')).join('')
 $('#top').innerHTML='<div><div class="company">Banana Company</div><div class="line">DAY 14 &nbsp; • &nbsp; 8:00 am &nbsp; • &nbsp; '+money(s.cash)+'</div></div>'+
 '<div><div class="line"><span>Farmers '+sum(s.farm)+'</span><span>Guards '+sum(s.guard)+'</span><span>Wood '+s.wood+'</span><span>Metal '+s.metal+'</span>'+tag('Power '+d.load+'/'+d.power,d.on)+'</div><div class="line ink"><span>Booked '+money(d.gross)+'</span><span>Expenses '+money(d.gross-d.profit)+'</span><span>Net '+money(d.profit)+'</span></div></div>'+
 '<div class=row>'+views+'</div>'+b('Reset demo','reset()')
 $('.mast').innerHTML='BUSINESS JOURNAL <small>PREVIEW &nbsp; / &nbsp; Nº 014</small>'+b('Hide &nbsp; L','fold()')
 $('#sheet').hidden=folded
 $('main').className=folded?'wide':''
 $('nav').innerHTML=pages.map((p,i)=>goBtn('<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2"><path d="'+icons[i]+'"/></svg>'+p+((i==5&&s.loyal+5*s.rate<75||i==4&&d.def[2]<14||i==3&&s.raid=='Threat')?'<i></i>':''),p,p==tab?'sel':'')).join('')
 $('article').innerHTML=[production,plantation,warehouse,transport,defense,partners,shipping,markets,ledger,manifest][pages.indexOf(tab)](d)
 $('aside').className=view=='Port'?'harbor':''
 $('aside').innerHTML=view=='Port'?port(d):map(d)
 $('footer').innerHTML=b(folded?'Show journal &nbsp; L':'Hide journal &nbsp; L','fold()')+goBtn('Field','Plantations')+goBtn('Build','Warehouse')+goBtn('Carts','Transport')+goBtn('Books','Ledger')+'<span class="hand">Puerto Platanera &nbsp; · &nbsp; Compañía Bananera</span>'+b('Map &nbsp; M',"changeView(view=='Port'?'Island':'Port')")+goBtn('Next sailing →','Manifest')
}
window.onkeydown=e=>{
 if(e.repeat||e.metaKey||e.altKey||e.ctrlKey||$('dialog').open||e.target.tagName=='SELECT')return
 if(e.key.toLowerCase()=='l')fold()
 if(e.key.toLowerCase()=='m')changeView(view=='Port'?'Island':'Port')
}
reset()

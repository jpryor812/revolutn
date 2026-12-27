// Smoke test the offline journal without a browser or any dependencies.
const vm = require('node:vm'), fs=require('node:fs')
const load=name=>fs.readFileSync(__dirname+'/'+name+'.js','utf8')+'\n'
const code='const window=globalThis;'+load('labels')+fs.readFileSync(__dirname+'/index.html','utf8').split('<script>')[1].split('</script>')[0]+load('office')
const elements={}, document={querySelector(k){return elements[k]??={style:{},innerHTML:''}}}
vm.runInNewContext(code+`
for (let p of pages) {
 go(p)
 if(!$('article').innerHTML.includes('<h1>'))throw Error(p)
 for(let el of Object.values(elements)){
 for(let [,src] of el.innerHTML.matchAll(/onclick="([^"]+)"/g)) new Function(src)
 }
}
reset()
assert.equal(d.out,120)
assert.equal(d.haul[2],24)
assert.equal(d.sold,114)
assert.equal(reason(d,2),'Rail required')
assert.equal(other[0]+taken(d,0),limits[0])
s.cart[2]++
render()
assert.equal(d.out,120)
build(2)
assert.equal(d.out,135)
assert.equal(s.cash,1155)
assert.equal(reason(d,1),'Fits')
s.rail='Lease'
s.extra.push(2)
render()
assert.equal(d.toll,24)
assert.equal(reason(d,1),'Short 9')
s.rate=8
render()
assert.equal(d.share,d.gross*.11)
assert.equal(d.sold,126)
assert.equal(d.steps[1],156)
assert.equal(forecast(d)[5][1],30)
reset()
assert.equal(d.out,120)
console.log('PASS journal screens, actions, daily flow, rail access, reservations, royalties, inventory, reset')
`,{elements,document,location:{hash:''},scrollTo(){},setTimeout(){},clearTimeout(){},assert:require('node:assert/strict'),console})

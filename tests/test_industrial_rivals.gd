extends SceneTree
const Town=preload("res://scripts/town/town.gd")
const Rivals=preload("res://scripts/town/rivals.gd")
var t=Town.new()
var g=self
var s={"villages":[],"firms":[{}]}
func upkeep(_i): return 0
func rival_botany(i): return 2 if i==2 else 0
func benefits(_i): return []
func discovered(_fruit,_i,_d): pass
func _initialize():
	for i in range(1,4):
		s.firms.append({"cash":100,"orders":0,"kos":0,"happy":60,"guard_kos":0,"best":0,"people":7,"boats":1,"grown":0,"profit":0,"wins":0,"nights":0,"bandits":0,"army":0,"jobs":0,"grove":6,"tasks":0,"sales":0,"income":0,"cargo":[], "defense":8})
	for day in range(1,61):
		t.day=day
		for k in 3:
			var i=1+posmod(k+day,3)
			Rivals.morning(self,day,i)
			var f=s.firms[i]
			var cash=f.cash
			Rivals.morning(self,day,i)
			assert(f.cash==cash and f.history.size()==day)
			if day%10==0: print(day," ",i," $",f.cash," gross ",f.income," daily ",f.daily_supply," fleet ",f.fleet," trees ",f.grove," status ",f.people," ",f.tree.known.size()," links ",f.links)
			if day==30: s=JSON.parse_string(JSON.stringify(s))
	for i in range(1,4):
		var f=s.firms[i]
		assert(f.assets>=100000 and "liner" in f.fleet and f.fleet.size()<=6 and f.orders>30 and f.profit>0 and f.history.has("60"))
	print("PASS 60-day shared market and rival investments")
	quit()

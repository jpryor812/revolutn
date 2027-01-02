extends SceneTree
const Grid=preload("res://scripts/island/land.gd")
var land=Grid.new()
var firms=[]
var now=360.
var errors=0

func credit(f,n,_why): f.cash+=n
func pay(f,n,_why):
	if f.cash<n: return false
	f.cash-=n
	return true
func award(_firm,_n): pass
func changed(): pass

func check(ok,message):
	if not ok:
		errors+=1
		print("FAIL ",message)

func check_repairs(f):
	var well=land.build(f,"well",Vector2i(3,11))
	well.hp=0.
	var before=f.cash
	check(land.repair_cost(f,well)==35 and land.repair(f,well) and f.cash==before-35,"Cash alone covers repairs")
	well.hp=0.
	f.wood=4
	f.stone=5
	f.metal=20
	var quote=land.repair_cost(f,well)
	check(quote==18 and f.wood==4 and f.stone==5 and f.metal==20,"Preview reserves nothing and keeps labor payable")
	f.cash=quote-1
	check(not land.repair(f,well) and f.cash==quote-1 and well.hp==0. and f.wood==4 and f.stone==5 and f.metal==20,"Unaffordable repair consumes nothing")
	f.cash=quote
	check(land.repair(f,well) and f.cash==0 and well.hp==well.max_hp,"Pay the quoted price")
	check(f.wood==0 and f.stone==0 and f.metal==12,"Only materials used for the discount are consumed")
	check(not land.repair(f,well) and f.metal==12,"Undamaged buildings use no materials")
	well.hp=0.
	f.cash=23
	check(land.repair_cost(f,well)==23 and land.repair(f,well) and f.metal==0 and f.cash==0,"Partial supplies reduce the bill")

func _initialize():
	land.setup(self)
	for i in 5:
		var f=land.create(i)
		f.merge({"id":i,"name":"Firm %d"%i,"cash":2500,"level":1})
		firms.append(f)
		check(f.plots.size()==16 and f.buildings.is_empty(),"Empty 16 by 16 plot")
		for x in range(-12,28):
			for z in range(-4,16):
				var c=Vector2i(x,z)
				check(land.cell(i,land.at(i,c))==c,"Cell round trip")
				check(land.owned(f,c)==Rect2i(0,0,16,16).has_point(c),"Starting dimensions")
		check(not land.parcel_problem(f,Vector2i(1,-5)).is_empty(),"Jungle blocked")
		check(not land.parcel_problem(f,Vector2i(20,0)).is_empty(),"Must buy adjacent parcels")
	var company=firms.front()
	var w=land.build(company,"warehouse",Vector2i(6,7))
	check(w and land.get_at(company,Vector2i(8,9))==w,"Full warehouse footprint")
	check(not land.build(company,"well",Vector2i(8,9)),"Overlap")
	for y in range(10,16): check(land.build(company,"road",Vector2i(7,y)),"Road")
	check(land.path(company,w).size()==6 and land.path(company,w).front()==Vector2i(7,10),"Road from warehouse to dock")
	var cut=land.get_at(company,Vector2i(7,12))
	cut.hp=0.
	check(not land.connected(company,w),"Road break")
	check(land.repair(company,cut) and land.connected(company,w),"Repair opens road")
	for x in 12:
		var b=land.build(company,"dirt",Vector2i(x,1))
		check(land.plant(company,b) and not land.plant(company,b),"Plant once per plot")
	var start=company.cash
	var house=land.build(company,"cottage",Vector2i(0,5))
	check(house.parts==0 and house.hp==75 and land.invested(house)==30,"A foundation alone is an empty deck")
	check(not land.add_piece(company,house,4) and not land.add_piece(firms[1],house,1),"Require a doorway first and refuse foreign construction")
	check(land.add_piece(company,house,1) and not land.add_piece(company,house,1) and not land.add_piece(company,house,16),"No double charge or unsupported roof")
	house.hp=0
	check(not land.add_piece(company,house,2),"Damage blocks further construction")
	house.hp=house.max_hp
	for bit in [8,2,4]: check(land.add_piece(company,house,bit),"Build each wall in any order")
	check(company.cash==start-90 and land.next_piece(house)==16,"All four sides support the roof")
	check(land.add_piece(company,house,16) and house.hp==300 and house.parts==31 and land.invested(house)==120 and company.cash==start-120,"Only assembled houses have full value and durability")
	check(land.build(company,"well",Vector2i(4,5)) and land.build(company,"coop",Vector2i(2,5)),"Basic services")
	check(company.cash>=800,"Affordable opening, including $100 cart")
	var other=firms[1]
	var damaged=land.build(other,"cottage",Vector2i(4,2))
	var ruined=land.build(other,"well",Vector2i(2,9))
	damaged.hp=25.
	ruined.hp=0.
	other.wood=6
	var report=land.damage_report(other)
	var cash_before_repairs=other.cash
	check(report.damaged==2 and report.disabled==1 and other.wood==6,"Estimate repairs without committing supplies")
	land.repair(other,damaged)
	land.repair(other,ruined)
	check(cash_before_repairs-other.cash==report.cash and not other.wood,"Estimate spends each unit of wood at most once")
	check(land.remove(company,cut) and not land.connected(company,w),"Demolition removes road link")
	check(not land.remove(company,cut) and not land.repair(company,cut),"Removed building cannot be reused")
	check(land.parcel(Vector2i(-1,-1))==Vector2i(-4,-4),"Negative grid coordinates")
	for f in firms:
		check_repairs(f)
		f.cash=5000
		for x in [16,20,24]:
			check(land.buy_land(f,Vector2i(x,4)),"Expand into disputed zone")
		check(not land.buy_land(f,Vector2i(24,3)),"No claims beyond the terrace")
	company.name="" # A blank display name must not bypass ownership.
	for f in firms:
		for x in [-4,-8]:
			check(land.buy_land(f,Vector2i(x,4)),"Adjacent company's land")
		var before=f.cash
		check(not land.buy_land(f,Vector2i(-9,7)) and f.cash==before and not land.owned(f,Vector2i(-12,4)),"No overlap or charge at a rotated border")
	print("LAND FAILURES ",errors)
	quit(errors)

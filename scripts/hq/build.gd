extends Node3D
const Founder=preload("res://scripts/town/founder.gd")
const C=preload("res://scripts/hq/catalog.gd")
var g
var selected=""
var category="Village"
var turn=0
var variety="Gros Michel"
var dragging=false
var origin=Vector2.ZERO
var ghosts=[]
var preview
var preview_code=[]
var outline=Control.new()
var corners=[]
var allowed=false
var message=""
var last=""
var pin=0

func setup(game):
	g=game
	add_child(outline)
	outline.mouse_filter=Control.MOUSE_FILTER_IGNORE
	outline.draw.connect(draw_footprint)
	outline.hide()

# A screen-space rim stays legible even when a wall is only one pixel wide.
func draw_footprint():
	if not corners:return
	var line=PackedVector2Array()
	for p in corners:
		line.append(g.camera.unproject_position(p))
	line.append(line[0])
	outline.draw_polyline(line,Color("1a302c"),4.,true)
	outline.draw_polyline(line,Color("77ffb2") if allowed else Color("ff6b4e"),2.,true)

func plan_model(points,size,valid):
	corners.clear()
	if preview:preview.hide()
	if g.third or not points:return
	for d in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		var p=points[0].lerp(points[-1],.5)+d*(size+(points[0]-points[-1]).abs())*.5
		corners.append(g.land.ground(p)+Vector3.UP*.2)
	allowed=valid
	if not valid or selected=="clear" or (selected in C.LINES and not guided()):return
	if guided() and points.size()>1:
		var middle=(points[0]+points[-1])*.5
		var key=[selected,turn,g.s.next_id]
		if key!=preview_code:
			if preview:preview.free()
			preview_code=key
			preview=Node3D.new()
			add_child(preview)
			for i in points.size():
				var p=points[i]
				var model=g.land.materials.make({"id":g.s.next_id+i,"kind":selected,"x":p.x,"z":p.y,"progress":1.,"hp":100,"turn":turn},g.land)
				preview.add_child(model)
				model.position=Vector3(p.x-middle.x,0,p.y-middle.y)
		for i in points.size():preview.get_child(i).position.y=g.land.height_at(points[i])
		preview.position=Vector3(middle.x,0,middle.y)
		preview.show()
		return
	var location=g.land.ground(points[0])
	var code=[selected,g.s.next_id,variety]
	if selected in ["dock","shipyard"]:code.append(location.y)
	if code!=preview_code:
		if preview:preview.free()
		preview_code=code
		var b={"id":g.s.next_id,"kind":selected,"x":location.x,"z":location.z,"progress":1.,"hp":100,"turn":turn,"strain":variety}
		preview=g.land.materials.make(b,g.land)
		add_child(preview)
	preview.position.x=location.x
	preview.position.z=location.z
	if selected not in ["dock","shipyard"]:preview.position.y=location.y
	preview.rotation.y=turn*PI*.5
	preview.show()

func restore():
	cancel()
	pin=0
	last=""
	variety=g.s.varieties[0]

func cancel():
	dragging=false
	selected=""
	message=""
	for n in ghosts:n.hide()
	if preview:preview.free()
	preview=null
	preview_code=[]
	outline.hide()
	corners.clear()
	Input.mouse_mode=Input.MOUSE_MODE_CAPTURED if g.third and g.page=="" and not g.frozen() else Input.MOUSE_MODE_VISIBLE

func choose(key):
	cancel()
	selected=key
	if g.third:g.pitch=minf(g.pitch,-.32)
	turn=0
	g.close_page()
	last=""

func cycle():
	var list=g.s.varieties
	variety=list[(list.find(variety)+1)%list.size()]

func focus(b):
	g.focus(g.pos(b))
	pin=b.id

func select_category(key):
	category=key

func panel(ui,key):
	if key=="Build":
		ui.heading("Construction    •    Level %d"%g.s.level)
		var options=[]
		for group in C.GROUPS:options.append([group,select_category.bind(group),category==group])
		ui.buttons(options)
		ui.text("Click to place. Drag roads or walls. R rotates. Right click finishes. Builders work through the queue.")
		ui.buttons([["Clear land",choose.bind("clear")],["Work queue",g.show_page.bind("Works")],["Hire builders",g.show_page.bind("Hiring")]])
		if category=="Production":
			ui.action("Fruit to plant    •    "+variety+"    ›",cycle,g.s.varieties.size()==1)
		for k in C.GROUPS[category]:
			var d=C.ITEMS[k]
			var enough=can_afford(d,1)
			ui.row("%s   •   %s"%[d.title,d.benefit],price(d,1))
			if d.level>g.s.level:ui.action("Unlocks at level %d"%d.level,Callable(),true)
			else:ui.action(("Place "+d.title if enough else "Need materials or cash")+"    •    "+duration(work_hours(k)),choose.bind(k),not enough)
		return
	ui.heading("Works   •   %d builders"%g.workers("builder").size())
	ui.buttons([["Build",g.show_page.bind("Build")],["Assign crew",g.show_page.bind("Hiring")],["Clear land",choose.bind("clear")]])
	ui.text("Lumberjacks clear forest. Miners clear rock. Each crew works in order. Select a building on the map to manage it here.")
	var queue={"lumberjack":0.,"miner":0.}
	for task in g.s.clearing:
		queue[task.job]+=task.left
		ui.row("Clearing %s   •   %s"%[task.zone,task.job],"%.1f h left"%(queue[task.job]/rate(task.job)) if rate(task.job)>0 else "No worker")
		ui.buttons([["Locate",g.focus.bind(Vector2(task.x,task.z))],["Cancel clearing",cancel_clearing.bind(task)]])
	var total=0.
	for b in g.s.buildings:
		if b.progress>=1 or b.hp<=0:continue
		total+=b.get("hours",work_hours(b.kind))*(1.-b.progress)
		ui.row("%s%s    %d%%"%["Repair • " if b.has("repair") else "",C.ITEMS[b.kind].title,floori(b.progress*100)],duration(total))
		ui.buttons([["Locate",focus.bind(b)],["Move first",prioritize.bind(b)],["Cancel & refund",scrap.bind(b)]])
	if total==0:ui.text("No construction pending.")
	ui.heading("Repairs and property")
	var found=false
	for b in g.s.buildings:
		if b.hp>=100 and b.id!=pin:continue
		var d=C.ITEMS[b.kind]
		found=true
		ui.row("%s   •   #%d"%[d.title,b.id],"Condition %d%%"%b.hp)
		if b.id==pin:ui.text(d.benefit+("   •   "+b.strain if b.kind=="farm" else ""))
		var opts=[["Locate",focus.bind(b)]]
		if b.hp<100:
			var bill=repair_bill(b)
			opts.append(["Repair   "+price(bill,1),repair.bind(b),not can_afford(bill,1)])
		if b.kind!="office" and b.progress>=1:opts.append(["Dismantle",ask_scrap.bind(b)])
		ui.buttons(opts)
	if not found:ui.text("All structures in good condition.")

func cancel_clearing(task):
	g.s.clearing.erase(task)

func ask_scrap(b):
	g.pause_event("Dismantle "+C.ITEMS[b.kind].title+"?","Recover the original building materials and cash. Damaged structures return only their remaining value.",[["Dismantle",scrap.bind(b)],["Keep it",Callable()]])

func repair_bill(b):
	var bill={}
	for k in ["cash","wood","metal","stone"]:
		bill[k]=ceili(C.ITEMS[b.kind][k]*.4*(1.-b.hp/100.))
	return bill

func repair(b):
	var bill=repair_bill(b)
	if not g.s.buildings.has(b) or b.hp>=100 or b.progress<1. or not can_afford(bill,1):return
	charge(bill,1)
	b.repair={"bill":bill,"hp":b.hp}
	b.hours=maxf(1.,C.ITEMS[b.kind].hours*.4*(1.-b.hp/100.))
	b.progress=0.
	b.hp=100.
	g.land.refresh()
	g.note("Repair queued • "+C.ITEMS[b.kind].title)

func scrap(b):
	if not g.s.buildings.has(b):return
	if b.has("repair"):
		# Undo the repair order, never create a pristine building on cancel.
		refund(b.repair.bill,1.)
		b.hp=b.repair.hp
		b.progress=1.
		b.erase("hours")
		b.erase("repair")
		g.note("Repair cancelled")
	else:
		if b.kind=="office":return
		refund(C.ITEMS[b.kind],clampf(b.hp/100.,0.,1.))
		if b.has("replaces"):g.s.buildings.append(b.replaces)
		g.s.buildings.erase(b)
		g.note(C.ITEMS[b.kind].title+" removed")
	g.land.refresh()
	move_out_of_worksite()

func refund(bill,ratio):
	for k in ["cash","wood","metal","stone"]:
		var amount=floori(bill[k]*ratio)
		g.s[k]+=amount
		# Refunds reduce spending and are never counted as contract sales.
		if k=="cash":
			var offset=mini(amount,g.s.expenses)
			g.s.expenses-=offset
			g.s.revenue+=amount-offset

func move_out_of_worksite():
	# A queued structure may finish after someone walked onto its footprint.
	var combat=g.get("combat")
	if not combat or combat.site or not combat.player:return
	combat.rebuild()
	var p=combat.planar(combat.player.position)
	if not combat.can_walk(p):combat.player.position=combat.free_spot(p)


func prioritize(b):
	if not g.s.buildings.has(b) or b.progress>=1.:return
	g.s.buildings.erase(b)
	g.s.buildings.push_front(b)

func rate(role):
	var speed=g.workers(role).size()*.65+g.power(role)*.35
	if role=="builder":
		if Founder.owned(g.s,10):speed*=1.15
		if Founder.owned(g.s,12):speed*=1.25
	return speed

func work_hours(kind):
	var base=C.ITEMS[kind].hours
	if kind=="farm" and Founder.owned(g.s,25):base*=.75
	return base*.75 if kind=="farm" and not g.sites("nursery").is_empty() else base

func duration(h):
	var speed=rate("builder")
	return "%.1f h"%(h/speed) if speed>0 else "Needs builder"

func price(d,n):
	return "$%d   %d wood   %d stone   %d metal"%[d.cash*n,d.wood*n,d.stone*n,d.metal*n]

func can_afford(d,n):
	for k in ["cash","wood","metal","stone"]:
		if g.s[k]<d[k]*n:return false
	return true

func charge(d,n):
	g.pay(d.cash*n)
	for k in ["wood","stone","metal"]:g.s[k]-=d[k]*n

func tick(h):
	for job in ["lumberjack","miner"]:
		var budget=h*rate(job)
		for task in g.s.clearing.duplicate():
			if task.job!=job or budget<=0:continue
			var spent=minf(task.left,budget)
			task.left-=spent
			budget-=spent
			if task.left>.0001:break
			g.land.set_cleared(Vector2(task.x,task.z))
			if job=="miner":
				g.reward("stone",16)
				g.reward("metal",10 if Founder.owned(g.s,16) else 5)
			else:g.reward("wood",24)
			g.s.clearing.erase(task)
			g.earn(2)
			g.note("Cleared %s   •   %s"%[task.zone,("16 stone, 10 metal" if Founder.owned(g.s,16) else "16 stone, 5 metal") if job=="miner" else "24 wood"])
	var budget=h*rate("builder")
	var changed=false
	for b in g.s.buildings:
		if budget<=0:break
		if b.progress>=1 or b.hp<=0:continue
		var hours=b.get("hours",work_hours(b.kind))
		var spend=minf(budget,hours*(1.-b.progress))
		b.progress+=spend/hours
		budget-=spend
		if b.progress>.99999:
			b.progress=1.
			changed=true
			if not b.has("repair"):
				# Repeatedly dismantling and replacing one piece must not farm XP.
				var key="%s:%d,%d"%[b.kind,roundi(2*b.x),roundi(2*b.z)]
				if not g.s.has("build_credit"):g.s.build_credit={}
				if not g.s.build_credit.has(key):
					g.s.build_credit[key]=true
					g.earn(1 if b.kind in C.LINES else 8)
					g.s.built+=1
			b.erase("hours")
			b.erase("repair")
			b.erase("replaces")
			if not b.kind in C.LINES:g.note("Completed   •   "+C.ITEMS[b.kind].title)
	if changed:
		g.land.refresh()
		move_out_of_worksite()

func snap(p):
	var unit=10. if selected=="clear" else (4. if selected in C.ROADS else (.5 if selected in C.LINES else 1.))
	return p.snapped(Vector2.ONE*unit)

func rect(b):
	var size=C.size_of(b)
	return Rect2(g.pos(b)-size*.5,size)

func guided():
	return g.get("landing") and g.landing.opening

func path(target):
	var end=snap(target)
	if guided():return g.landing.plots(end)
	var start=origin if dragging else end
	if not selected in C.LINES and selected!="clear":return [end]
	var delta=end-start
	var vertical=absf(delta.y)>absf(delta.x)
	if delta.length()>=1.:
		if selected in ["rail","bridge"]:turn=int(not vertical)
		elif not selected in C.ROADS:turn=int(vertical)
	var unit=10. if selected=="clear" else C.ITEMS[selected].size.x
	var axis=Vector2.DOWN if vertical else Vector2.RIGHT
	var steps=roundi(delta.dot(axis)/unit)
	var list=[]
	for i in mini(101,absi(steps)+1):
		var point=start+axis*i*signi(steps)*unit
		if selected=="clear" and steps!=0:
			# A clearing stroke can cross open ground and earlier work orders.
			if g.land.zone(point) not in ["forest","rock"]:continue
			if g.s.clearing.any(func(job):return job.x==point.x and job.z==point.y):continue
		if selected in C.ROADS and steps!=0:
			if g.s.buildings.any(func(b):return b.kind==selected and g.pos(b)==point):continue
		list.append(point)
	return list

func problem(points):
	if points.is_empty():return "No new tiles in this line"
	if not selected:return "Choose a structure"
	if guided():
		var msg=g.landing.site_error(points)
		if msg:return msg
	if selected=="farm" and variety not in g.s.varieties:return "Research the variety first"
	if selected!="clear":
		var d=C.ITEMS[selected]
		if g.s.level<d.level:return "Locked"
		if not can_afford(d,points.size()):return "Need "+price(d,points.size())
	for p in points:
		var z=g.land.zone(p)
		if selected=="clear":
			if not z in ["forest","rock"]:return "Select a forest or rock patch"
			if g.s.clearing.any(func(job):return job.x==p.x and job.z==p.y):return "Already queued"
			continue
		var r=rect({"kind":selected,"x":p.x,"z":p.y,"turn":turn}).grow(-.04)
		if not Rect2(-400,-680,800,800).encloses(r):return "Outside the estate"
		var waterfront=selected in ["dock","shipyard"]
		if waterfront:
			if turn!=0:return "Rotate the pier toward the southern sea"
			if p.y<60 or z=="water" or g.land.zone(p+Vector2(0,23))!="water":return "Place the pier on the southern shore"
		var check=[p,r.position,r.end,Vector2(r.end.x,r.position.y),Vector2(r.position.x,r.end.y)]
		# Check every intersected 10 m resource patch, including midpoints
		# along the long edges of plantations and warehouses.
		if r.size.x>10 or r.size.y>10:
			for x in range(roundi(r.position.x/10.),roundi(r.end.x/10.)+1):
				for y in range(roundi(r.position.y/10.),roundi(r.end.y/10.)+1):
					check.append(Vector2(x*10,y*10).clamp(r.position,r.end))
		var high=g.land.height_at(p)
		for q in check:
			var at=g.land.zone(q)
			if at=="water" and not waterfront and selected!="bridge":return "Requires land"
			if at in ["forest","rock"]:return "Clear "+at+" first"
			if not waterfront and selected not in C.ROADS and absf(g.land.height_at(q)-high)>.48:return "Too steep   •   Find flatter ground"
		for b in g.s.buildings:
			if b.kind=="gate" and selected in C.ROADS or selected=="gate" and b.kind in C.ROADS:continue
			if selected in C.ROADS and b.kind in C.ROADS and g.pos(b)==p and selected!=b.kind and b.progress==1:continue
			if rect(b).intersects(r):return "Occupied by "+C.ITEMS[b.kind].title
	return ""

func commit(points):
	# Validate the entire stroke before charging a single piece.
	var seen={}
	for point in points:
		if seen.has(point) or point!=snap(point):return false
		seen[point]=true
	var reason=problem(points)
	if reason!="":
		g.note(reason)
		return false
	if selected!="clear":charge(C.ITEMS[selected],points.size())
	for p in points:
		if selected=="clear":
			var z=g.land.zone(p)
			g.s.clearing.append({"x":p.x,"z":p.y,"zone":z,"left":8. if z=="forest" else 12.,"job":"miner" if z=="rock" else "lumberjack"})
			continue
		var previous=null
		if selected in C.ROADS:
			for old in g.s.buildings:
				if old.kind in C.ROADS and g.pos(old)==p:
					previous=old
					g.s.buildings.erase(old)
					break
		var b=g.place(selected,p,1. if guided() else 0.)
		b.turn=turn
		if previous:b.replaces=previous
		if selected=="farm":b.strain=variety
	g.land.refresh()
	if guided():
		g.landing.built()
		return true
	g.note("%d queued   •   %s"%[points.size(),"Works shows clearing times" if selected=="clear" else duration(work_hours(selected)*points.size())])
	last=""
	return true

func input(event):
	if not selected:return false
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_R:
			if selected not in ["dock","shipyard"]:turn=(turn+1)%4
			else:g.note("Piers face the southern sea.")
			return true
		if event.keycode==KEY_ESCAPE:cancel();return true
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_RIGHT:
			cancel()
			return true
		if event.button_index==MOUSE_BUTTON_LEFT:
			var at=g.aim_point(event.position) if guided() else g.aim_point()
			var p=Vector2(at.x,at.z)
			if event.pressed:
				dragging=true
				origin=snap(p)
			elif dragging:
				commit(path(p))
				dragging=false
			return true
	return false

func frame(_dt):
	if not selected:return
	if dragging and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):dragging=false
	var at=g.aim_point()
	var points=path(Vector2(at.x,at.z))
	outline.visible=not g.third
	if outline.visible:outline.queue_redraw()
	var signature=str([points,turn,selected,g.third,g.s.next_id,g.s.buildings.size(),g.s.cleared.size(),g.s.cash,g.s.wood,g.s.metal,g.s.stone,g.s.clearing.size(),g.land.revision])
	if last==signature:return
	last=signature
	var why=problem(points)
	var size=Vector2(10,10) if selected=="clear" else C.size_of({"kind":selected,"turn":turn})
	message=why
	plan_model(points,size,not why)
	if not why:
		if selected=="clear":
			var wood=0
			var ore=0
			for pt in points:
				if g.land.zone(pt)=="forest":wood+=1
				else:ore+=1
			message="Clear %d tiles   •   +%d wood, +%d stone, +%d metal"%[points.size(),wood*24,ore*16,ore*5]
			if wood and not rate("lumberjack"):message+="   •   Hire lumberjacks"
			if ore and not rate("miner"):message+="   •   Hire miners"
		else:
			message=C.ITEMS[selected].title+" ×%d    "%points.size()+price(C.ITEMS[selected],points.size())
	for n in ghosts:n.hide()
	if preview and preview.visible:return
	for i in points.size():
		if ghosts.size()<=i:
			var node=MeshInstance3D.new()
			node.mesh=BoxMesh.new()
			var mat=StandardMaterial3D.new()
			mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			node.material_override=mat
			add_child(node)
			ghosts.append(node)
		var ghost=ghosts[i]
		ghost.visible=true
		ghost.mesh.size=Vector3(size.x,.36,size.y)
		ghost.position=g.land.ground(points[i])+Vector3.UP*.21
		if selected=="bridge":ghost.position.y=maxf(ghost.position.y,1.1)
		ghost.material_override.albedo_color=Color(.96,.16,.1,.68) if why else Color(.1,1.,.42,.67)

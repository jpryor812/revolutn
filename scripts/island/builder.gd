extends Node3D
## One live placement mode for all five firms. Only the home plot is editable.
const P=preload("res://scripts/ui/palette.gd")
const Art=preload("res://scripts/island/site_art.gd")
const Construction=preload("res://scripts/island/construction.gd")
const GROUPS={
	"Settlement":{
		"Shelter":["cottage","doorway","house_wall","roof","upper"],
		"Food":["coop","dairy","butcher","peeler"],"Water":["well","water_pump","purifier"],
		"Defense":["wall","tower","hand_peel","auto_peel","mortar","stone_wall","scrap_wall"],
		"Happiness":["park","pitch","church","fountain"],
		"Utilities":["generator","radio_post","research_bench","stand","rum","bakery","chips","canoe","arms","workbench"],
		"Land":["expand","repair","remove"]},
	"Shipping":{"Production":["dirt","tree","expand","compost"],"Storage":["warehouse","extension","depot","rack","vents","icehouse","industrial","ice_hold"],"Vehicles":["road","cart"],"Fleet":[]}}
const EXTRA={"upper":["Upper floor",30,"Stack on finished walls or a roof. Use E inside to climb."],"tree":["Plant tree",5,"Plant on an empty dirt plot"],"expand":["Buy land",0,"Aim outside the boundary to buy an adjoining 4 × 4 parcel"],"cart":["Donkey cart",100,"Farmers automatically haul from the warehouse along a connected road"],"repair":["Repair",0,"Restore a damaged building"],"remove":["Demolish",0,"Click twice to remove a building for partial credit"]}
const PARTS={"doorway":1,"house_wall":2,"roof":16}
var g
var active=false
var enabled:bool:
	get:return active
var f:
	get:return g.firms[0]
var branch=0
var group=0
var item=0
var row=0
var turn=0
var sites={}
var works=[]
var chosen=""
var stamp=-1
var next_scan=0
var target=Vector2i.ZERO
var aim_old=Vector2i.ZERO
var drag=false
var confirm=-1
var cursor=false
var hurt_until=0
var layer=CanvasLayer.new()
var pane=VBoxContainer.new()
var grid=MeshInstance3D.new()
var grid_key=[]
var ghost=Node3D.new()
var marker=MeshInstance3D.new()
var coverage=MeshInstance3D.new()
var rings={}
var tint=StandardMaterial3D.new()
var aim_hint=Label.new()
var last_refresh=[]
var price_labels={}

func setup(game):
	g=game
	g.survivor.health.damaged.connect(_interrupted)
	add_child(grid)
	add_child(ghost)
	add_child(marker)
	add_child(coverage)
	coverage.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.mesh=BoxMesh.new()
	tint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	tint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	marker.material_override=tint
	marker.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grid.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layer.layer=5
	add_child(layer)
	layer.add_child(pane)
	pane.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	pane.offset_left=20
	pane.offset_right=-20
	pane.offset_bottom=-15
	pane.offset_top=-222
	pane.add_theme_constant_override("separation",5)
	layer.add_child(aim_hint)
	aim_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	aim_hint.offset_left=-238
	aim_hint.offset_right=238
	aim_hint.offset_top=56
	aim_hint.offset_bottom=112
	aim_hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	aim_hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	aim_hint.add_theme_font_size_override("font_size",17)
	aim_hint.add_theme_color_override("font_outline_color",Color("001908"))
	aim_hint.add_theme_constant_override("outline_size",6)
	close()
	sync()

func _interrupted(_amount,_info):
	if not active:return
	drag=false
	confirm=-1
	hurt_until=Time.get_ticks_msec()+2000

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and active:
		drag=false
		confirm=-1
		cursor=false
	elif what==NOTIFICATION_APPLICATION_FOCUS_IN and active:
		Input.mouse_mode=Input.MOUSE_MODE_CAPTURED

func sync():
	var kept={}
	stamp=g.land.revision
	for firm in g.firms:
		var inside=maxi(0,firm.get("crates",0)-firm.get("cart_load",0))
		var dirt={}
		for plot in firm.buildings:
			if plot.key=="dirt": dirt[Vector2i(plot.x,plot.z)]=true
		for b in firm.buildings:
			var index="%d/%d"%[firm.id,b.id]
			kept[index]=true
			var signature=[b.key,b.hp<=0,b.x,b.z,b.rot,b.get("parts",31)]
			if b.key=="cottage":
				signature.append(b.get("stories",0))
				for level in range(b.get("stories",0)+1): signature.append(g.land.links(firm,b,level))
			if b.key=="dirt":
				signature.append(Art.connections(dirt,b))
			if sites.has(index) and signature!=sites[index].get_meta("signature"):
				sites[index].free()
				sites.erase(index)
			if not sites.has(index):
				sites[index]=Art.create(self,firm,b)
				sites[index].set_meta("signature",signature)
				if b.key=="dirt": Art.soil(sites[index].get_child(0),signature.back(),b.rot)
				if firm.id and b.key not in ["dirt","road"] and Construction.active(b,g.now):
					works.append(Construction.start(sites[index]))
			if b.key=="dirt" and b.planted:
				# Growth restarts for the next bunch. The tree keeps its canopy.
				var mature=g.now-b.born>180. or b.grow>180. or sites[index].stage>=2
				Art.update_tree(sites[index],3 if b.ripe else 2 if mature else 0)
			if b.key in g.land.STORE_TYPES:
				var capacity=floori(preload("res://scripts/island/economy.gd").CAPACITY[b.key]*b.hp/b.max_hp)
				Art.stock(sites[index],mini(inside,capacity),capacity)
				inside=maxi(0,inside-capacity)
			Art.health(sites[index],b)
	for id in sites.keys():
		if not kept.has(id):
			sites[id].free()
			sites.erase(id)
	if active: draw_grid()

func tick(_minutes):
	if stamp!=g.land.revision or Time.get_ticks_msec()>next_scan:
		next_scan=Time.get_ticks_msec()+400
		sync()
	for i in range(works.size()-1,-1,-1):
		if not Construction.progress(works[i],g): works.remove_at(i)
	if not active:return
	if [f.level,f.cash,f.plots.size()]!=last_refresh: refresh_prices()
	aim()
	if drag and target!=aim_old:
		# Interpolate a four-connected path when the aim moves faster than a tile.
		var delta=target-aim_old
		if absi(delta.x)+absi(delta.y)>8: drag=false
		while drag and aim_old!=target:
			if aim_old.x!=target.x: aim_old.x+=signi(target.x-aim_old.x)
			else: aim_old.y+=signi(target.y-aim_old.y)
			var obstacle=problem(aim_old)
			if obstacle=="":
				purchase(aim_old)
			elif chosen=="road" and not on_road(aim_old):
				drag=false
				g.notify("Road stopped   ·   "+obstacle)

func on_road(c):
	var b=g.land.get_at(f,c)
	return b and b.key=="road" and b.hp>0

func toggle():
	if active: close()
	else: open()

func close():
	if active: Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
	active=false
	cursor=false
	layer.hide()
	ghost.hide()
	grid.hide()
	marker.hide()
	coverage.hide()
	drag=false
	confirm=-1

func open(section="",key=""):
	drag=false
	confirm=-1
	active=true
	if not cursor:Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
	layer.show()
	grid.show()
	if section or key:
		for i in GROUPS.size():
			var tabs=GROUPS.values()[i]
			for j in tabs.size():
				if section and tabs.keys()[j]!=section:continue
				var list=entries(i,j)
				if key and not key in list:continue
				branch=i
				group=j
				item=maxi(0,list.find(key))
				row=2
				break
			if tabs.keys().has(section): break
	draw_panel()
	draw_grid()

func entries(i,j):
	var tabs=GROUPS.values()[i]
	return g.market.ships.keys() if tabs.keys()[j]=="Fleet" else tabs.values()[j]

func values(n):
	if n==0:return GROUPS.keys()
	if n==1:return GROUPS.values()[branch].keys()
	return entries(branch,group)

func choose(n,index,advance):
	drag=false
	confirm=-1
	if n==0:
		branch=index
		group=0
		item=0
	elif n==1:
		group=index
		item=0
	else:item=index
	row=mini(2,n+int(advance))
	draw_panel()

func handle(event):
	if event is InputEventKey and not event.echo and event.physical_keycode==KEY_B and event.pressed:
		toggle()
		return true
	if not active: return false
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_LEFT and not event.pressed: drag=false
		if cursor:
			# Keep an off-toolbar click from recapturing the camera while Alt is held.
			return event.pressed and not pane.get_global_rect().has_point(event.position)
		if not event.pressed:return false
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				aim()
				var extend=chosen=="road" and on_road(target)
				if (extend or purchase(target)) and chosen in ["wall","scrap_wall","stone_wall","road","dirt","tree"]:
					drag=true
					aim_old=target
			MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP:
				choose(2,posmod(item+(1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1),values(2).size()),false)
			MOUSE_BUTTON_RIGHT:close()
			_:return false
		return true
	if not event is InputEventKey or event.echo:return false
	var code=event.physical_keycode
	if code==KEY_ALT:
		drag=false
		confirm=-1
		cursor=event.pressed
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if event.pressed else Input.MOUSE_MODE_CAPTURED
		return true
	if not event.pressed:return false
	match code:
		KEY_ESCAPE:close()
		KEY_LEFT,KEY_RIGHT:choose(row,posmod([branch,group,item][row]+(1 if code==KEY_RIGHT else -1),values(row).size()),false)
		KEY_UP,KEY_DOWN:
			drag=false
			confirm=-1
			row=clampi(row+(1 if code==KEY_DOWN else -1),0,2)
			draw_panel()
		KEY_ENTER,KEY_KP_ENTER:
			if row<2:
				row+=1
				draw_panel()
			else:
				aim()
				purchase(target)
		KEY_Q,KEY_E:
			drag=false
			turn=posmod(turn+(1 if code==KEY_E else -1),4)
			aim()
		KEY_R:open("Land","repair")
		_:
			if code>=KEY_0 and code<=KEY_9:
				var n=9 if code==KEY_0 else code-KEY_1
				if n<values(2).size():choose(2,n,false)
			else:return false
	return true

func definition(key):
	if key in PARTS:
		var bit=PARTS[key]
		return [g.land.piece_name(bit),g.land.piece_cost(bit),"Aim at the floor. Add walls, then a roof or another story for 4 beds."]
	if EXTRA.has(key):return EXTRA[key]
	if g.market.ships.has(key):
		var s=g.market.ships[key]
		return [s.title,s.price,"%d crates   ·   Delivered to the port"%s.capacity]
	var spec=g.land.specs[key]
	return [spec.title,spec.price,"%d × %d    ·    %d HP    ·    %s"%[spec.w,spec.h,spec.hp,spec.info]]

func footprint(spec):
	return Vector2i(spec.h,spec.w) if turn%2 else Vector2i(spec.w,spec.h)

func overlaps_player(c,dims):
	var edge=g.land.at(0,c)-Vector3(1.5,0,1.5)
	var p=g.survivor.global_position-edge
	var offset=Vector2(p.x,p.z)
	var nearest=offset.clamp(Vector2.ZERO,Vector2(dims)*g.land.CELL)
	return nearest.distance_to(offset)<g.survivor.CAPSULE_RADIUS

func wall_bit(b):
	if chosen!="house_wall": return PARTS[chosen]
	for i in 4:
		var bit=1<<posmod(turn+i-b.rot,4)
		if (bit!=1 or b.get("stories",0)) and not (b.get("parts",31)&bit): return bit
	return 2

func problem(c):
	if chosen=="upper": return g.land.upper_problem(f,g.land.get_at(f,c))
	if chosen in PARTS:
		var b=g.land.get_at(f,c)
		if not b or b.key!="cottage": return "Aim at your floor"
		if chosen=="doorway" and b.get("stories",0): return "Use a house wall upstairs. E climbs the ladder."
		if chosen=="doorway" and g.land.links(f,b,b.get("stories",0))&(1<<turn): return "Turn the door away from the adjoining floor"
		var why=g.land.piece_problem(f,b,wall_bit(b))
		if why: return why
		if overlaps_player(Vector2i(b.x,b.z),Vector2i(b.w,b.h)): return "Step outside the footprint"
		return ""
	if chosen=="expand":return g.land.parcel_problem(f,c)
	if chosen in EXTRA or chosen in g.market.ships:
		if chosen=="cart" or chosen in g.market.ships:
			return "Insufficient cash" if definition(chosen)[1]>f.cash else ""
		var b=g.land.get_at(f,c)
		if chosen=="tree":
			if not b or b.key!="dirt":return "Lay a dirt plot first"
			if b.hp<=0:return "Repair this plot first"
			if b.planted:return "Already planted"
			return "Insufficient cash" if EXTRA.tree[1]>f.cash else ""
		if not b:return "Aim at one of your buildings"
		if chosen=="repair":
			if b.hp>=b.max_hp:return "Undamaged"
			if b.hp<=0 and b.key not in ["dirt","road","park"] and overlaps_player(Vector2i(b.x,b.z),Vector2i(b.w,b.h)):
				return "Step outside the footprint"
			var price=g.land.repair_cost(f,b)
			if price>f.cash:return "Repair costs $%d   ·   Need $%d more"%[price,price-f.cash]
		return ""
	var why=g.land.problem(f,chosen,c,turn)
	if why=="Occupied" and chosen=="road":
		var b=g.land.get_at(f,c)
		if b.key=="road" and b.hp<=0:return "Repair this road first"
	if why:return why
	if chosen not in ["dirt","road","park"] and overlaps_player(c,footprint(g.land.specs[chosen])):
		return "Step outside the footprint"
	return ""

func purchase(c):
	var why=problem(c)
	if why:
		confirm=-1
		g.notify(why)
		return false
	var ok=false
	var house={}
	match chosen:
		"upper":
			house=g.land.get_at(f,c)
			ok=g.land.upper(f,house)
		"cottage":
			house=g.land.build(f,chosen,c,turn)
			ok=not house.is_empty()
		"doorway","house_wall","roof":
			house=g.land.get_at(f,c)
			if chosen=="doorway": house.rot=turn
			ok=g.land.add_piece(f,house,wall_bit(house))
			if ok and chosen=="doorway":
				house.rot=turn
				turn=posmod(turn+1,4)
		"tree":ok=g.land.plant(f,g.land.get_at(f,c))
		"expand":ok=g.land.buy_land(f,c)
		"cart":ok=g.economy.buy_cart(f)
		"repair":ok=g.land.repair(f,g.land.get_at(f,c))
		"remove":
			var b=g.land.get_at(f,c)
			if confirm!=b.id:
				confirm=b.id
				return false
			confirm=-1
			ok=g.land.remove(f,b)
		_:
			if chosen in g.market.ships:ok=g.market.buy_ship(f,chosen)
			else:ok=not g.land.build(f,chosen,c,turn).is_empty()
	if ok:
		sync()
		if house and not (chosen=="cottage" and Input.is_key_pressed(KEY_SHIFT)):
			var next=g.land.next_piece(house)
			if next:
				var tool="house_wall" if next==1 and house.get("stories",0) else g.land.piece_tool(next)
				choose(2,values(2).find(tool),false)
			else:
				g.notify("House complete   •   4 new beds")
				choose(2,0,false)
		g.changed()
	else:g.notify("Unavailable   ·   Check your funds and requirements")
	return ok

func draw_grid():
	# Harvest, damage and rival construction do not change our boundaries.
	var key=[f.plots.keys(),chosen=="expand"]
	if key==grid_key:return
	grid_key=key
	# One mesh, two highlights for the dock entrances. The exterior amber
	# rectangles are unpurchased parcels, independently of the tile grid.
	var lines=SurfaceTool.new()
	lines.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in range(-12,28):
		for z in range(-4,16):
			var c=Vector2i(x,z)
			var here=g.land.at(0,c)+Vector3.UP*.08
			if g.land.owned(f,c):
				var edge=here-Vector3(1.5,0,1.5)
				for dir in [Vector2i.UP,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.DOWN]:
					var boundary=not g.land.owned(f,c+dir)
					if not boundary and (dir.x>0 or dir.y>0):continue
					var base=edge+Vector3(maxi(0,dir.x)*3,0,maxi(0,dir.y)*3)
					var end=base+(Vector3.RIGHT if dir.y else Vector3.BACK)*3.
					stripe(lines,base,end,.076 if boundary else .025,Color("ffdc70") if boundary else Color("c1ffd992"))
				if c in g.land.DOCK_ROADS:
					# Keep the reserved square and arrow visible over laid paving.
					var mid=here+Vector3.UP*.07
					var gold=Color("ffcf36")
					var corner=mid-Vector3(1.31,0,1.31)
					for dir in [Vector3.RIGHT,Vector3.BACK,Vector3.LEFT,Vector3.FORWARD]:
						stripe(lines,corner,corner+dir*2.62,.13,gold)
						corner+=dir*2.62
					stripe(lines,mid-Vector3.BACK*.83,mid+Vector3.BACK*.81,.25,gold)
					for side in [-1,1]:
						stripe(lines,mid+Vector3(side*.67,0,.1),mid+Vector3.BACK*.86,.25,gold)
			elif chosen=="expand" and g.land.available(0,c) and g.land.parcel(c)==c:
				var p=here-Vector3(1.5,0,1.5)
				for d in [Vector3.RIGHT,Vector3.BACK,Vector3.LEFT,Vector3.FORWARD]:
					stripe(lines,p,p+d*12.,.09,Color("ffc152be"))
					p+=d*12.
	var mat=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo=true
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	lines.set_material(mat)
	grid.mesh=lines.commit()

func stripe(lines,a,b,width,shade):
	var normal=(b-a).normalized().cross(Vector3.UP)*width*.5
	lines.set_color(shade)
	for vertex in [a-normal,b-normal,b+normal,b+normal,a+normal,a-normal]:lines.add_vertex(vertex)

# Nominal range on the ground. Direct fire still checks walls and terrain.
func show_range(key,at):
	coverage.visible=marker.visible and key in g.land.DEFENSE_RANGE
	if not coverage.visible: return
	coverage.global_position=at+Vector3.UP*.14
	var radius=g.land.DEFENSE_RANGE[key]
	if not rings.has(radius):
		var surface=SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for r in ([radius,g.land.MORTAR_MIN] if key=="mortar" else [radius]):
			var color=Color("b9ff99") if r==radius else Color("ffad68")
			var steps=ceili(r*4.)
			for i in steps:
				var a=Vector3.RIGHT.rotated(Vector3.UP,TAU*i/steps)*r
				var b=Vector3.RIGHT.rotated(Vector3.UP,TAU*(i+.82)/steps)*r
				stripe(surface,a,b,.18,color)
		var mat=StandardMaterial3D.new()
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode=BaseMaterial3D.CULL_DISABLED
		mat.vertex_color_use_as_albedo=true
		surface.set_material(mat)
		rings[radius]=surface.commit()
	if coverage.mesh!=rings[radius]: coverage.mesh=rings[radius]

func fits_terrace(c,dims):
	for x in [0,dims.x-1]:
		for z in [0,dims.y-1]:
			if not g.land.available(0,c+Vector2i(x,z)):return false
	return true

func aim():
	if chosen=="":return
	var cam=g.survivor.player_camera
	var view=-cam.global_basis.z
	var origin=cam.global_position
	var travel=clampf((origin.y-g.land.center(0).y)/maxf(.01,-view.y),3.,18.)
	target=g.land.cell(0,origin+view*travel)
	var spec=g.land.specs.get(chosen,{})
	var dims=footprint(spec) if spec else Vector2i.ONE
	var mobile=chosen=="cart" or chosen in g.market.ships
	if chosen=="expand":
		target=g.land.parcel(target)
		dims=Vector2i(4,4)
	elif spec:
		target-=Vector2i((dims.x-1)/2,(dims.y-1)/2)
	var why=problem(target)
	var extend=chosen=="road" and why=="Occupied" and on_road(target)
	if extend:why=""
	var caption=definition(chosen)[0]
	var facing=turn
	var lift=0.
	if chosen in PARTS or chosen=="upper":
		var house=g.land.get_at(f,target)
		if house and house.key=="cottage":
			target=Vector2i(house.x,house.z)
			dims=Vector2i(house.w,house.h)
			lift=3.04*(house.get("stories",0)+int(chosen=="upper"))
			if chosen=="roof": facing=house.rot
			if chosen=="house_wall": facing=house.rot+{1:-1,2:0,4:1,8:2}[wall_bit(house)]
		caption+="   $%d"%definition(chosen)[1]
		if chosen=="doorway": caption+="    ·    Q / E face the entrance"
		if chosen=="roof": caption+="    ·    Finish 4 beds"
	if chosen=="cottage": caption+="   $30    ·    Hold Shift to lay adjoining floors"
	if chosen in ["repair","remove"]:
		var b=g.land.get_at(f,target)
		if not b or b.id!=confirm:confirm=-1
		if b:
			target=Vector2i(b.x,b.z)
			dims=Vector2i(b.w,b.h)
			caption=("Repair  $%d"%g.land.repair_cost(f,b) if chosen=="repair" else "Confirm demolition" if confirm==b.id else "Demolish")+"  ·  "+g.land.title(b)
	if chosen=="expand":
		caption+="   $%d"%g.land.parcel_price(f,target)
		if not why and g.get("island"):
			var wood=g.island.wood_yield(f,target)
			if wood: caption+="   •   %d wood to chop with E"%wood
	if chosen=="tower" and g.has_method("worker"):
		caption+="   •   Staffed" if g.worker(f,"guard") else "   •   Idle until you assign a guard"
	if chosen=="auto_peel" and g.has_method("count"):
		caption+="   •   Powered" if g.count(f,"generator") else "   •   Needs a generator"
	if chosen=="road":caption+="  ·  Drag to either gold pier arrow"
	if chosen in ["dirt","tree","wall"]:caption+="  ·  Hold and drag for a row"
	if chosen=="cart":caption+="  ·  Parks by storage"
	if chosen in g.market.ships:caption+="  ·  Port"
	tint.albedo_color=Color(1.,.18,.12,.52) if why else Color(.25,1.,.42,.51)
	marker.visible=not mobile and fits_terrace(target,dims)
	var occupied=why in ["Occupied","Already planted","Repair this road first"]
	ghost.visible=mobile or (marker.visible and chosen not in ["repair","remove","expand"] and not extend and not occupied)
	if (chosen in PARTS or chosen=="upper") and dims==Vector2i.ONE: ghost.hide()
	if mobile:
		ghost.global_position=origin+view*5.-Vector3.UP*.37
		ghost.rotation.y=cam.global_rotation.y-.95+turn*PI*.5
	else:
		ghost.global_position=g.land.at(0,target)+Vector3(dims.x-1,0,dims.y-1)*1.5+Vector3.UP*lift
		ghost.rotation.y=facing*PI*.5
		marker.global_position=ghost.global_position+Vector3.UP*.086
		marker.scale=Vector3(dims.x*3.-.08,.05,dims.y*3.-.08)
	show_range(chosen,ghost.global_position)
	aim_hint.text=why if why else "Click   ·   "+caption
	if extend:aim_hint.text="Drag to extend this road"
	var hurt=Time.get_ticks_msec()<hurt_until
	if hurt:aim_hint.text="Hit   ·   %d HP   ·   B to fight\n"%ceili(g.survivor.health.health)+aim_hint.text
	aim_hint.add_theme_color_override("font_color",P.WARN if why or hurt else P.BRIGHT)

func button(parent,title,callback,chosen_tab=false,highlight=false):
	var b=Button.new()
	b.text=title
	b.focus_mode=Control.FOCUS_NONE
	b.custom_minimum_size.y=32
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size",16)
	var ink=Color("ffdb63") if highlight else P.GREEN if chosen_tab else P.BRIGHT
	b.add_theme_color_override("font_color",ink)
	b.add_theme_stylebox_override("normal",P.box(Color("164b32eb") if chosen_tab else P.PANEL,ink if chosen_tab else Color("426b53"),2 if highlight else 1,4))
	b.add_theme_stylebox_override("hover",P.box(Color("236643"),P.BRIGHT,2,4))
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func draw_panel():
	price_labels.clear()
	for child in pane.get_children():
		pane.remove_child(child)
		child.queue_free()
	var key=values(2)[item]
	if chosen!=key:
		var redo=key=="expand" or chosen=="expand"
		chosen=key
		if redo:draw_grid()
		for node in ghost.get_children():
			ghost.remove_child(node)
			node.queue_free()
		Art.model(chosen,g.land.specs.get(chosen,{}),ghost,tint,Art.DEFAULT_PAINT,0)
	for n in 3:
		var band=HBoxContainer.new()
		band.add_theme_constant_override("separation",5)
		pane.add_child(band)
		band.alignment=BoxContainer.ALIGNMENT_CENTER
		var options=values(n)
		for i in options.size():
			var picked=i==[branch,group,item][n]
			var b=button(band,options[i] if n<2 else "",choose.bind(n,i,true),picked,picked and row==n)
			if n!=2:continue
			var id=options[i]
			var desc=definition(id)
			b.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
			b.custom_minimum_size=Vector2(mini(220,int((get_viewport().get_visible_rect().size.x-94.)/options.size())-6),103)
			b.tooltip_text=desc[2]
			var col=VBoxContainer.new()
			col.mouse_filter=Control.MOUSE_FILTER_IGNORE
			b.add_child(col)
			col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			col.offset_top=4
			col.add_theme_constant_override("separation",1)
			Art.icon(id,col)
			var short_name={"radio_post":"Beacon","rum":"Rum stand","arms":"Repeaters","chips":"Chips","bakery":"Bakery","canoe":"Canoes","research_bench":"Lab","stand":"Banana stand"}.get(id,desc[0])
			var title=P.label("%d   %s"%[(i+1)%10,short_name],14 if options.size()>8 else 15,P.BRIGHT)
			title.clip_text=true
			title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			col.add_child(title)
			var sub=P.label("",14)
			price_labels[id]=sub
			sub.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			col.add_child(sub)
		if n==0:
			for action in ["Staff","Contracts","Research"]:
				button(band,action,menu.bind(action))
			button(band,"Close   B",close)
	var foot=PanelContainer.new()
	pane.add_child(foot)
	foot.add_theme_stylebox_override("panel",P.box(P.PANEL_SOLID,Color.TRANSPARENT,0,8))
	var bar=HBoxContainer.new()
	foot.add_child(bar)
	var info=P.label(definition(key)[2],15,P.BRIGHT)
	info.clip_text=true
	info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	bar.add_child(info)
	bar.add_child(P.label("↑↓ Row   ←→ Choose   Q/E Rotate   R Repair   Hold Alt / Option for cursor",15,Color("f8e4ae")))
	refresh_prices()
	aim()

func refresh_prices():
	last_refresh=[f.level,f.cash,f.plots.size()]
	for id in price_labels:
		var price=g.land.parcel_price(f,target) if id=="expand" else definition(id)[1]
		var level=g.land.specs.get(id,{}).get("level",0)
		var cost="$%d"%price if price else "Aim at a building"
		if level>f.level:cost+="   ·   Level %d"%level
		price_labels[id].text=cost
		price_labels[id].add_theme_color_override("font_color",P.WARN if level>f.level or price>f.cash else P.GREEN)

func menu(page):
	close()
	g.open_page(page)

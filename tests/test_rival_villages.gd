extends SceneTree
const Sites=preload("res://scripts/world/rival_sites.gd")
const VL=Sites.VL
var errors=0
var m
func check(ok,title):
	print("PASS " if ok else "FAIL ",title)
	if not ok:errors+=1
func _initialize():run.call_deferred()

func surface(i,xy,level):
	var p=Sites.world(i,xy)
	var start=Vector3(p.x,level+1.4,p.y)
	var ray=PhysicsRayQueryParameters3D.create(start,start-Vector3.UP*3.,1)
	var hit=m.survivor.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position.y if hit else -100.

func run():
	seed(715)
	m=load("res://scenes/main.tscn").instantiate()
	m.save_path="user://rival_ports.json"
	root.add_child(m)
	current_scene=m
	for j in 10:await physics_frame
	m._enter_settlement()
	m.story._accept()
	m.story.card.close()
	m.day.first_due=-2
	var co=m.company
	co.home.civic.crew=[0,1]
	co.home.civic.bay="race"
	co.s.invited=true
	var g=co.competition
	g.launch()
	var ships=get_nodes_in_group("steamship").size()
	for i in range(1,4):
		m.survivor.global_position=co.scene.point(g.posts.places[i])+Vector3.UP*.1
		g.posts.timer=0.
		g.posts._process(.01)
		for j in 4:await physics_frame
		var row=g.posts.posts[i]
		check(g.posts.posts.size()==1 and row.root.get_node("Village").get_child_count()==m.world.village.starter_parts.size(),"Streamed starter layout "+str(i))
		check(row.root.get_node("StarterGrove").get_child_count()==4 and get_nodes_in_group("steamship").size()==ships,"Four trees and private fleet")
		check(g.s.firms[i].visited_office and m.interactions.best().get("key","")=="office"+str(i),"Local representative")
		for xy in [VL.DOCK,VL.PIER_END,VL.WORKBENCH,Vector2(14,58),VL.PLAZA]:
			var level=.8 if xy.y>100 else VL.RL.HILL
			var source=surface(0,xy,level)
			var dest=surface(i,xy,level)
			check(source> -99. and absf(dest-source)<.09,"Surface %s • %.2f vs %.2f"%[xy,source,dest])
		var berth=Sites.world(i,VL.SHIP)
		check(m.world.terrain.water_depth(berth.x,berth.y)>.2,"Navigable berth")
	var clues=[]
	g.ui.world(clues)
	check(clues.any(func(row):return row.get("line","").begins_with("Piedra Alta")),"Map offers story bearings")
	var saved=co.s.duplicate(true)
	var coords=[]
	for k in g.STORIES:
		var v=g.s.villages[k]
		coords.append(g.place(k+3))
		check(v.gift==g.STORIES[k][0] and v.bonus==g.STORIES[k][1],"Two alliance benefits • "+v.name)
		v.owner=0
		check(v.gift in g.benefits(0) and v.bonus in g.benefits(0),"Both active")
		v.trouble="test"
		check(not v.bonus in g.benefits(0),"Suspended when in trouble")
		v.owner=-1
		v.erase("trouble")
	var regular=g.s.villages[0]
	regular.tasks=[{"done":true},{"done":false}]
	check(not g.requests_done(regular),"Legacy requests require both favors")
	regular.tasks[1].done=true
	check(g.requests_done(regular),"Legacy terms remain completable")
	for v in g.s.villages:
		if not v.has("mine"):
			g.draw_tasks(v)
			check(v.tasks.size()==(2 if v.has("bonus") else (0 if v.entry=="economic" else 1)),"Entry terms • "+v.name)
	var draws={7:{},10:{},11:{}}
	var land=m.world.terrain
	var minimum=INF
	var worst=0.
	var ex=m.expedition
	var initial=co.home.civic.camps
	var camp_gap=INF
	var flag_gap=INF
	for day in 20:
		seed(735+day)
		ex.rng.seed=735+day
		co.s.erase("story_sites")
		co.s.spots={}
		co.home.civic.camps=[]
		var placed=[]
		for k in range(30):
			var p=g.place(k)
			if k in draws:
				draws[k][co.s.story_sites[str(k)]]=true
				if p not in g.STORY_ANCHORS[k]:check(false,"Story flag off terrace "+str(p))
			if not land.REGION.grow(-55.).has_point(p):check(false,"Flag on world boundary "+str(p))
			if land.obstructed(p,1.2):check(false,"Obstructed interaction "+str(k)+" at "+str(p))
			if k not in [0,5]:
				var slope=0.
				for d in [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN]:
					var q=p+d*3.
					slope=maxf(slope,absf(land.ground_height(p.x,p.y)-land.ground_height(q.x,q.y))/3.)
				worst=maxf(worst,slope)
				if slope>.50:check(false,"Steep interaction approach "+str(k)+" at "+str(p)+" grade "+str(slope))
			if k==7:
				var door=g.mine.portal()
				var h=land.ground_height(door.x,door.y)
				if land.ground_height(door.x,door.y-9.)<h+7.:check(false,"Missing rock face "+str(door))
				for j in 12:
					var q=p.lerp(door,j/11.)
					if absf(land.ground_height(q.x,q.y)-h)>.35 or land.obstructed(q,.7):check(false,"Blocked approach to headframe "+str(q))
			if m.world.terrain.water_depth(p.x,p.y)>.05 or Sites.reserved(p,25.):check(false,"Invalid site %s at %s"%[k,p])
			for prev in placed:
				minimum=minf(minimum,prev.distance_to(p))
				if prev.distance_to(p)<160:check(false,"Collision %s at %s with %s"%[k,p,prev])
			placed.append(p)
		var quadrants={"Army":[0,0,0,0],"Bandits":[0,0,0,0]}
		for i in 28:
			var kind="Army" if i%4==0 or i==27 else "Bandits"
			var index=ex.add_camp(false,kind)
			if index<0:
				check(false,"Camp placement exhausted at "+str(i))
				break
			var site=ex.at(ex.camps[index])
			quadrants[kind][int(site.x>0)+2*int(site.y> -810.)]+=1
			if land.near_water(site.x,site.y,10.) or Sites.reserved(site,25.):check(false,"Unsafe camp "+str(site))
			for j in i:camp_gap=minf(camp_gap,site.distance_to(ex.at(ex.camps[j])))
			for flag in placed:flag_gap=minf(flag_gap,site.distance_to(flag))
		if quadrants.Army.min()<2 or quadrants.Bandits.min()<5:check(false,"Sparse camp coverage "+str(quadrants))
		# Restore through a JSON round trip, querying the locations in reverse.
		co.s.spots=JSON.parse_string(JSON.stringify(co.s.spots,"",true,true))
		for k in range(29,-1,-1):
			if not g.place(k).is_equal_approx(placed[k]):check(false,"Coordinate changed after serialization "+str(k))
	co.home.civic.camps=initial
	check(camp_gap>=175. and flag_gap>=100.,"Camp spacing %.1f m • nearest flag %.1f m"%[camp_gap,flag_gap])
	print("20 seeds • minimum separation ",minimum," m • steepest approach ",worst)
	for k in draws:check(draws[k].size()==g.STORY_ANCHORS[k].size(),"All sites represented for "+str(k))
	co.s.erase("expanded_map")
	co.s.erase("story_sites")
	co.s.spots={"3":[-209,-306],"7":[95,-515],"10":[-103,-296],"11":[208,-503],"12":[70,-377]}
	check(g.place(7)==Vector2(95,-515) and g.place(3)==Vector2(-209,-306),"Old council and mine stay put")
	check(g.place(23)==Vector2(-103,-296) and g.place(24)==Vector2(208,-503) and g.place(25)==Vector2(70,-377),"Old post indices migrate once")
	check(g.place(6)==g.Road.trail(-531.)+Vector2(4.5,0),"Legacy Tres Palmas stays on highway")
	co.s=saved
	check(coords==[g.place(7),g.place(10),g.place(11)],"Campaign coordinates persist")
	print("RIVAL VILLAGE FAILURES ",errors)
	quit(int(errors>0))

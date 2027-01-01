extends Control
## A brass sounder and paper strip. The whole overlay ignores pointer input.
const Paper = preload("res://scripts/ui/paper.gd")
const Sfx = preload("res://scripts/fx/sfx.gd")
const INK = Color("282020")
const GOLD = Color("e6af52")
const BRASS = Color("a5682f")
const CREAM = Color("fff0c9")
const RED = Color("a32f20")
const PULSES = [.24,.38,.52,.79]
var slot := Control.new()
var tape := PanelContainer.new()
var headline := Paper.label("",18,RED,Paper.plate(),true)
var body := Paper.label("",16,INK,null,true)
var elapsed := 0.
var pulse := 0
var day: Node
var deadline := 0.
var last_minute := -1
var duration := 8.
var foot := Paper.label("",12,Color("21564b"),null,true)
var news := false        # good news rather than soldiers: no clock to run down
var waiting: Array = []  # more of it, shown one after the other

func _ready():
	process_mode=Node.PROCESS_MODE_ALWAYS
	hide()
	set_process(false)
	mouse_filter=MOUSE_FILTER_IGNORE
	add_child(slot)
	slot.clip_contents=true
	slot.mouse_filter=MOUSE_FILTER_IGNORE
	slot.add_child(tape)
	tape.mouse_filter=MOUSE_FILTER_IGNORE
	var sheet=Paper.sheet(CREAM,BRASS,2,15,3)
	sheet.border_width_right=6
	tape.add_theme_stylebox_override("panel",sheet)
	var stack=VBoxContainer.new()
	stack.mouse_filter=MOUSE_FILTER_IGNORE
	tape.add_child(stack)
	stack.add_child(headline)
	stack.add_child(body)
	stack.add_child(foot)

## Good news off the wire, in green. Soldiers on the way go first.
var game
var town
func record(title,details):
	if not town: return
	var logbook=town.civic.get("wire_history",[])
	logbook.push_front([Paper.when(town.trade.now()),title,details])
	if logbook.size()>80: logbook.pop_back()
	town.civic.wire_history=logbook

func notice(title:String,details:String,queued:=false) -> void:
	if not queued: record(title,details)
	if visible:
		waiting.append([title,details])
		return
	news=true
	headline.text=title
	headline.add_theme_color_override("font_color",Color("17692f"))
	body.text=details
	foot.text="PLATANERA   •   CABLE & WIRELESS"
	elapsed=0.
	pulse=0
	duration=6.5
	show()
	set_process(true)
	_process(0.)

# The player may click Visit while the matching telegram is still printing.
# Keep the archived report and any unrelated alerts in the queue.
func acknowledge_visit(village:String) -> void:
	for i in range(waiting.size()-1,-1,-1):
		if waiting[i][0]=="SCOUT REPORT" and (" found "+village+"   •") in waiting[i][1]:
			waiting.remove_at(i)
	if visible and news and headline.text=="SCOUT REPORT" and (" found "+village+"   •") in body.text:
		elapsed=duration
		_process(0.)

func warn(cycle:Node,details:String):
	record("TROOP WARNING",details)
	news=false
	headline.add_theme_color_override("font_color",RED)
	foot.text="PLATANERA   •   PRIORITY WIRE                  B   Build defenses" if cycle.home_defense() else "PLATANERA   •   PRIORITY WIRE                  Y   Fast travel home"
	day=cycle
	deadline=cycle.next_march()
	body.text=details
	elapsed=0.
	pulse=0
	last_minute=-1
	duration=8.
	show()
	set_process(true)
	_process(0.)

func _process(delta):
	# The journal and wire history already hold these reports. Resume the
	# printed notice at dawn without covering an incoming shell or a fuse.
	var fighting=news and game and game.get("standalone") and game.town_world.raid.active
	var board=news and game and game.get("standalone") and game.management and game.management.active and not game.management.overhead
	if board or (fighting and headline.text!="PLAZA OVERRUN"):
		modulate.a=0.
		return
	modulate.a=1.
	if news or not get_tree().paused: elapsed+=delta
	if not news:
		var remaining:=maxi(0,ceili(deadline-day.clock.minute))
		if remaining!=last_minute:
			headline.text="SOLDIERS   /   March begins in %d min"%remaining if remaining else "SOLDIERS   /   On the move"
			last_minute=remaining
		if remaining==0: duration=minf(duration,elapsed+.55)
	if elapsed>=duration:
		hide()
		set_process(false)
		if not waiting.is_empty():
			var next:Array=waiting.pop_front()
			notice(next[0],next[1],true)
		return
	var screen=get_viewport_rect().size
	var w=clampf(screen.x*.43, minf(395.,screen.x-132.),560.)
	var journal=news and game and game.management and game.management.active and game.management.panel.visible
	if journal: w=maxf(210.,screen.x-game.management.panel.size.x-116.)
	var pinned=news and game and game.get("standalone") and game.management and game.management.field and game.management.field.pins.visible
	if pinned: w=minf(w,screen.x-2*(game.management.field.SLIP_WIDTH+28.)-105.)
	tape.size=Vector2(w,0)
	var h=maxf(106.,tape.size.y)
	slot.size=Vector2(w,h)
	slot.position=Vector2(105,0)
	var enter=smoothstep(0.,.25,elapsed)
	var exit=smoothstep(duration-.35,duration,elapsed)
	var feed=smoothstep(.23,.97,elapsed)*(1.-exit)
	position=Vector2(lerpf(-115.,14.,enter*(1.-exit)),maxf(76.,screen.y*.105) if not news else maxf(140.,screen.y*.165))
	if game and game.get("standalone") and not news: position.y=maxf(166.,screen.y*.2)
	if pinned:
		position=Vector2((screen.x-w-105.)*.5,screen.y*.13)
	if journal: position=Vector2(screen.x-w-108.,screen.y-h-94.)
	tape.position=Vector2(roundf(w*(feed-1.)),(h-tape.size.y)*.5)
	if pulse<PULSES.size() and elapsed>=PULSES[pulse]:
		Sfx.play_ui(self,"wire_dash" if pulse==2 else "wire_dot",-17.)
		pulse+=1
	if elapsed<1.1 or exit>0: queue_redraw()

func _draw():
	var lit=pulse>0 and elapsed-PULSES[pulse-1]<(.17 if pulse==3 else .065)
	draw_set_transform(Vector2(0,(slot.size.y-106)*.5))
	# Lacquered timber housing, enamel face and slotted brass fasteners.
	draw_style_box(Paper.sheet(INK,INK,2,0,10),Rect2(0,5,106,100))
	draw_style_box(Paper.sheet(Color("71412a"),BRASS,3,0,10),Rect2(0,1,106,100))
	draw_style_box(Paper.sheet(Color("164a40"),GOLD,2,0,6),Rect2(7,8,92,86))
	for p in [Vector2(14,15),Vector2(92,15),Vector2(14,87),Vector2(92,87)]:
		draw_circle(p,3,GOLD)
		draw_line(p-Vector2.ONE,p+Vector2.ONE,INK,1)
	draw_rect(Rect2(99,19,6,66),INK)
	# Spinning paper reel, indicator lamp, copper coils and tapping arm.
	var hub=Vector2(36,34)
	draw_circle(hub,20,INK)
	draw_circle(hub,18,CREAM)
	draw_circle(hub,14,BRASS)
	for i in 5:
		draw_circle(hub+Vector2.RIGHT.rotated(i*TAU/5+minf(elapsed,1.)*8)*9,3,INK)
	draw_circle(hub,4,GOLD)
	draw_circle(Vector2(75,32),12,INK)
	draw_circle(Vector2(75,32),10,GOLD)
	draw_circle(Vector2(75,32),8,Color("ffda57") if lit else RED)
	draw_circle(Vector2(73,29),2,CREAM)
	for x in [29,48]:
		draw_rect(Rect2(x,63,16,18),INK)
		for i in 4: draw_rect(Rect2(x+1,65+i*4,14,2),Color("e98a45"))
	draw_rect(Rect2(20,81,65,4),GOLD)
	draw_line(Vector2(21,59),Vector2(79,62 if lit else 53),GOLD,5,true)
	draw_circle(Vector2(79,62 if lit else 53),6,INK)
	draw_circle(Vector2(25,59),5,BRASS)
	draw_circle(Vector2(25,59),2,CREAM)

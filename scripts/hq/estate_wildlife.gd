extends Node3D
## Reuse the village animal meshes and wing, head and flight shader. The
## simulation doesn't need actors or AI for these ambient details.
const Life=preload("res://scripts/world/village_life.gd")
var _kit={}
var sources=[]
var revision=-1

func update(g):
	visible=g.evening.fade<.84
	if revision==g.land.revision:return
	revision=g.land.revision
	var next=[]
	for b in g.s.buildings:
		if b.kind in ["farm","nursery","dock","coop","park","office"] and b.progress>=1 and b.hp>0:
			next.append([b.kind,b.x,b.z,b.get("turn",0)])
	if next==sources:return
	sources=next
	_kit=g.land.materials.kit
	for flock in get_children():flock.free()
	var animals=Life.new()
	animals.v=self
	var gulls=[]
	var pelicans=[]
	var butterflies=[]
	var hens=[]
	var macaws=[]
	for item in sources:
		var p=g.land.ground(Vector2(item[1],item[2]))
		var basis=Basis(Vector3.UP,item[3]*PI*.5)
		match item[0]:
			"dock":
				for i in 7:
					var at=Vector3(p.x,0,p.z)+basis*Vector3(-8.+2.6*i,10.+fmod(1.9*i,6.),19.+fmod(i*7.7,12.))
					gulls.append([at,i*.83,6.+fmod(i*3.7,11.),.34-.015*i,.7])
				for i in [4,7]:
					pelicans.append([Vector3(p.x,0,p.z)+basis*Vector3(2.79 if i==4 else -2.79,1.64,3.*i+.36),i*.7,0.,0.])
			"office":
				for i in 4:
					macaws.append([p+Vector3(-13.+19.*(i/2),15.+i*.65,8.-24.*(i/2)),i*.13,24.+i,.195,.84])
			"farm","nursery","park":
				if butterflies.size()>=80:continue
				for i in 3:
					butterflies.append([p+basis*Vector3(i*2.-1.8,1.2+i*.18,2.6),i+p.x*.48,1.16,.85+i*.15,.25])
			"coop":
				for i in [-1,0,1]:
					hens.append([p+basis*Vector3(i*1.75,.07,2.4),1.3*i,.68,.42])
	if gulls:animals._herd("gull",gulls,{"wing":Vector3(0,.03,0),"wing_amp":.55,"wing_rate":8.,"glide":1.,"bank":.38},[],270.)
	if pelicans:animals._herd("pelican",pelicans,{"head":Vector3(0,.48,.16),"head_amp":.45,"look":.5,"breathe":.02},[],110.)
	if macaws:animals._herd("macaw_fly",macaws,{"wing":Vector3(0,.02,0),"wing_amp":.8,"wing_rate":11.,"glide":.2,"bank":.25},[],200.)
	if butterflies:animals._herd("butterfly",butterflies,{"wing_amp":1.1,"wing_rate":15.,"glide":.4,"stop_go":1.2,"paint_by_phase":true},[],65.,1.5)
	if hens:animals._herd("hen",hens,{"head":Vector3(0,.28,.14),"head_amp":1.35,"look":.5,"pause_":1.,"stop_go":1.4},[],120.)

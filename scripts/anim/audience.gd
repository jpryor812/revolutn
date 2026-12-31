extends RefCounted
## Small motions for people at the negotiating table and in the journal.
## Evaluated on the posed skeleton before cloth, eyelashes and the gaze solve.

var leader := -1
var is_chief := false
var pause := 0.
var elapsed := 0.
var phase := 0.
var sightline := Vector3.ZERO
var reply := 0
var waiting := false
var lid := .13
var closed := 0.
var face := {"lid":.13, "up":-.004, "wide":-.002, "jaw":.0, "brow":.0, "skew":.0, "tilt":.0}

func setup(rig, p, framing: String, eye: Vector3) -> void:
	leader = int(p.get("rival",-1)) if framing=="leader" else -1
	is_chief = framing=="body"
	sightline = Vector3(eye.x, eye.y+.01, 3.)
	phase = fmod(float(absi(hash(p.get("name",""))) % 251) * .72, TAU)
	# The council elder uses the default closed jaw and resting lids.
	closed=0.
	lid=.13
	if p.get("rival",-1)==1: lid = .17
	face.jaw=closed
	rig._blink_left = 2.52 + .7*sin(phase)
	rig.clock = phase
	rig.look_at_point(sightline,1e5)
	face.lid=lid

func greet(rig) -> void:
	if leader>=0:
		# The president presents an offer. The banker weighs the terms.
		# The grower opens with a short wave.
		rig.play_gesture(["offer","terms","welcome"][leader])
	elif is_chief:
		rig.play_gesture("offer")

func answer(rig,accepted:bool) -> void:
	reply=1 if accepted else -1
	elapsed=0.
	pause=.25
	waiting=true
	# Let the hands return from the last pose before a new one takes over.
	rig.stop_gesture()

func advance(rig,dt:float) -> void:
	elapsed+=dt
	if waiting:
		pause-=dt
		if pause<=0. and not rig.acting:
			waiting=false
			rig.play_gesture("pledge" if reply==1 else "terms")
	# Read the table once in a while. The neck follows the eyes with a delay.
	var target=sightline
	if elapsed>4.5 and leader>=0:
		var beat=fmod(elapsed-4.5,6.8)
		if beat<1.1:
			var side=1. if int((elapsed-4.5)/6.8)%2 else -1.
			target+=Vector3(side*.63,-.62,0.)
	# Saccades around the other person's eyes.
	target.x+=.084*sin(phase+floor(elapsed*1.3)*5.5)
	target.y+=.045*sin(phase+floor(elapsed*.9)*3.9)
	rig.look_at_point(target)

func apply(rig, _dt:float) -> void:
	# Keep the elbow-to-wrist line and distribute supination along the arm.
	# A pure swing from the bind pose can leave the wrist twisted a half-turn.
	for wrist in [8,15]:
		var fore = wrist-1
		var axis:Vector3 = (rig.pose[wrist].origin-rig.pose[fore].origin).normalized()
		var bind_axis:Vector3 = (rig.bind[wrist]-rig.bind[fore]).normalized()
		var palm:Basis = rig.pose[wrist].basis
		var hand_line:Vector3 = palm*bind_axis
		var arc = hand_line.angle_to(axis)
		if arc>.57:
			var change=Basis(Quaternion(hand_line,axis)).slerp(Basis.IDENTITY,.57/arc)
			var pivot=Transform3D(change,rig.pose[wrist].origin-change*rig.pose[wrist].origin)
			var j=0 if wrist==8 else 1
			for digit in range(20+6*j,26+6*j):rig.pose[digit]=pivot*rig.pose[digit]
			rig.pose[18+j]=pivot*rig.pose[18+j]
			rig.pose[wrist].basis=change*palm
		rig.pose[fore].basis=Basis(Quaternion(hand_line,axis))*palm
	var t=elapsed
	var breath=sin(rig.clock*1.33)
	var talking=leader>=0 or is_chief
	var line=1.-smoothstep(1.85,2.30,t) if talking else 0.
	var assent=1.-smoothstep(1.65,2.25,t) if reply==1 else 0.
	var doubt=1.-smoothstep(1.7,2.3,t) if reply==-1 else 0.
	var emphasis=smoothstep(.02,.18,t)*(1.-smoothstep(.35,.7,t))
	var speech=sin(t*14.+phase)*sin(t*6.7)
	var words=smoothstep(-.35,.66,speech)*line*(1.-smoothstep(.79,.88,t)+smoothstep(1.13,1.26,t))
	var pitch=.014*breath+.030*words
	var roll=.026*sin(rig.clock*.96)+.05*emphasis*line
	var yaw=.024*sin(rig.clock*1.1)
	if reply==1:
		pitch+=.13*sin(t*10.)*assent*emphasis
	elif reply==-1:
		yaw+=.18*sin(t*10.)*doubt*smoothstep(.05,.25,t)*(1.-smoothstep(.58,1.05,t))
		roll-=.065*doubt
	rig.pose[2].basis=Basis.from_euler(Vector3(pitch,yaw,roll))*rig.pose[2].basis
	face.lid=lid+.025*breath+.055*doubt+.045*assent-.043*emphasis*line
	face.brow=.003+.002*breath+.004*emphasis*line-.002*doubt
	face.skew=.0015*sin(rig.clock*.89)+.004*emphasis*line+.005*doubt
	face.tilt=.04*assent-.105*doubt
	face.up=-.004+.005*assent-.003*doubt
	face.jaw=lerpf(closed,.035,maxf(words,.63*assent))

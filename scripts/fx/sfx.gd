extends RefCounted
## Sound effects. Each sound is looked up as res://assets/audio/<name>.ogg (or .wav);
## if that file isn't there, a placeholder is made in code so the game is never silent.
## Drop a real file with the same name in assets/audio/ to replace a placeholder.

const RATE := 22050
const MAX_VOICES := 28
const NAMES := ["rifle", "head", "impact_stone", "shot", "alien_shot", "impact_dirt", "impact_wood", "impact_metal", "hit_alien", "hit_flesh",
	"alien_die", "alien_alert", "hurt", "step", "land", "reload", "empty", "hitmarker", "kill", "whiz",
	"bugle", "retreat", "dizzy", "oof", "splat", "cash", "thud", "clop", "ship", "pluck"]

static var _cache: Dictionary = {}
static var _voices := 0
static var muted := false

static func stream(name: String) -> AudioStream:
	if _cache.has(name):
		return _cache[name]
	var s: AudioStream = null
	for ext in ["ogg", "wav", "mp3"]:
		var path := "res://assets/audio/%s.%s" % [name, ext]
		if ResourceLoader.exists(path):
			s = load(path)
			break
	if s == null:
		s = _synth(name)
	_cache[name] = s
	return s

## A sound in the world. volume_db 0 is a normal gunshot; range in metres.
static func play(from: Node, name: String, at: Vector3, volume_db: float = 0.0, pitch_jitter: float = 0.08, max_range: float = 120.0) -> void:
	if muted or from == null or not from.is_inside_tree() or _voices >= MAX_VOICES:
		return
	var tree := from.get_tree()
	var root: Node = tree.current_scene if tree.current_scene else tree.root
	var p := AudioStreamPlayer3D.new()
	p.stream = stream(name)
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	# Limit near-camera gain. Even a quiet step used to receive the same
	# +3 dB near-field boost as a shot at the shorter camera distance.
	p.max_db = volume_db - 5.0
	p.max_distance = max_range
	p.unit_size = 5.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	root.add_child(p)
	p.global_position = at
	_start(p)

## A sound with no position (UI and announcements).
static func play_ui(from: Node, name: String, volume_db: float = 0.0, pitch_jitter: float = 0.0) -> void:
	if muted or from == null or not from.is_inside_tree() or _voices >= MAX_VOICES:
		return
	var tree := from.get_tree()
	var root: Node = tree.current_scene if tree.current_scene else tree.root
	var p := AudioStreamPlayer.new()
	p.stream = stream(name)
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	root.add_child(p)
	_start(p)

static func _start(p: Node) -> void:
	_voices += 1
	p.finished.connect(p.queue_free)
	# A scene can also exit mid-sound, without emitting finished.
	p.tree_exiting.connect(func():
		p.stop()
		_voices -= 1, CONNECT_ONE_SHOT)
	p.play()

# ---------------------------------------------------------------- placeholder sounds

static func _synth(name: String) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name)
	var data: PackedFloat32Array
	match name:
		"pit_bell0", "pit_bell1", "pit_bell2":
			# Irregular overtones of three different cast iron bells.
			var hz:float=[286.,389.,527.][int(name.right(1))]
			data=_make(1.36,rng,func(t,n,_st):
				var phase=TAU*t*hz
				var ring=sin(phase)*exp(-3.8*t)+.32*sin(phase*1.97)*exp(-6.*t)+.25*sin(phase*2.73)*exp(-8.*t)
				return smoothstep(0.,.002,t)*smoothstep(1.36,1.22,t)*(ring+.4*n*exp(-120.*t)))
		"cavern_drop":
			data = _make(.65,rng,func(t,n,_st):
				var v=0.
				for delay in [0.,.098,.217]:
					var u=t-delay
					if u>=0:
						v+=exp(-delay*10.)*smoothstep(0.,.002,u)*(sin(TAU*(640.+2350.*u)*u)*exp(-u*42.)+.36*n*exp(-u*99.))
				return v)
		"timber_strain":
			data = _make(.94,rng,func(t,n,st):
				st.lp+=(n-st.lp)*.045
				st.ph+=TAU*(155.+42.*sin(4.*t)+8.*sin(17.*t))/RATE
				var strain=sin(PI*t/.94)*(.65+.35*sin(46.*t+8.*t*t))
				return strain*(st.lp+.17*sin(st.ph)+.09*sin(st.ph*1.957)))
		"wire_dot", "wire_dash":
			var length:=.17 if name=="wire_dash" else .065
			data=_make(length,rng,func(t,n,_st):
				var env=smoothstep(0.,.005,t)*smoothstep(0.,.012,length-t)
				return env*(sin(TAU*740.*t)+.15*sin(TAU*1480.*t)+.32*n*exp(-t*180.))
			)
		"shot":
			# A sharp crack, a low boom and a short tail.
			data = _make(0.55, rng, func(t, n, st):
				var crack: float = n * exp(-t * 75.0)
				st.lp += (n - st.lp) * 0.18
				var body: float = st.lp * exp(-t * 9.0) * 1.6
				var boom := sin(TAU * (70.0 - 30.0 * t) * t) * exp(-t * 14.0) * 0.9
				var snap := sin(TAU*t*(512.-4100.*t))*exp(-t*88.)
				var reflection:float = st.lp*.37*exp(-absf(t-.102)*41.)
				var cork := sin(TAU*t*(250.+1500.*t))*exp(-t*30.)
				return tanh(crack*.6+body*.8+boom*.78+snap*.2+cork*1.05+reflection)
			)
		"rifle":
			data = _make(0.82, rng, func(t, n, st):
				st.lp += (n - st.lp) * .137
				var boom := sin(TAU*t*(98.-82.*t))*exp(-t*11.)
				var echo := exp(-absf(t-.142)*32.)*.42+exp(-absf(t-.268)*26.)*.24
				var rumble:=sin(TAU*t*53.)*exp(-t*7.)*.37
				var cork := sin(TAU*t*(160.+900.*t))*exp(-t*21.)
				return tanh(boom+rumble+cork*.9+n*exp(-t*62.)*.7+st.lp*(1.6*exp(-t*6.8)+echo))
			)
		"head":
			data = _make(0.18, rng, func(t, n, st):
				return n*exp(-t*97.)*.43+(sin(TAU*1720.*t)+sin(TAU*2580.*t)*.62)*exp(-t*27.)*.47
			)
		"impact_stone":
			data = _make(0.19, rng, func(t, n, st):
				return (.72*n+.28*sin(TAU*1180.*t))*exp(-t*33.)
			)
		"alien_shot":
			data = _make(0.3, rng, func(t, n, st):
				st.lp += (n - st.lp) * 0.2
				st.ph += TAU * (330.0 + 1300.0 * t) / RATE
				return sin(st.ph) * exp(-t * 24.0) * 0.8 + st.lp * exp(-t * 13.0) * 1.3 + n * exp(-t * 70.0) * 0.5
			)
		"impact_dirt":
			data = _make(0.16, rng, func(t, n, st):
				st.lp += (n - st.lp) * 0.12
				return st.lp * exp(-t * 30.0) * 1.8
			)
		"impact_wood":
			data = _make(0.16, rng, func(t, n, st):
				st.lp += (n - st.lp) * 0.25
				return st.lp * exp(-t * 40.0) * 1.3 + sin(TAU * 210.0 * t) * exp(-t * 35.0) * 0.6
			)
		"impact_metal":
			data = _make(0.4, rng, func(t, n, st):
				var ring := sin(TAU * 2350.0 * t) * 0.5 + sin(TAU * 3720.0 * t) * 0.35 + sin(TAU * 5110.0 * t) * 0.2
				return ring * exp(-t * 14.0) * 0.6 + n * exp(-t * 90.0) * 0.6
			)
		"hit_alien", "hit_flesh":
			var low := 140.0 if name == "hit_alien" else 110.0
			data = _make(0.18, rng, func(t, n, st):
				st.lp += (n - st.lp) * 0.08
				return st.lp * exp(-t * 22.0) * 2.2 + sin(TAU * (low + 260.0 * exp(-t * 30.0)) * t) * exp(-t * 25.0) * 0.6
			)
		"alien_die":
			# A soldier goes over: slide whistle down, then the floor.
			data = _make(0.85, rng, func(t, n, st):
				var f: float = lerpf(1250.0, 330.0, smoothstep(0.0, 0.55, t)) * (1.0 + 0.02 * sin(TAU * 9.0 * t))
				st.ph += TAU * f / RATE
				var whistle: float = (sin(st.ph) + 0.15 * sin(st.ph * 2.0) + n * 0.04) * (1.0 - smoothstep(0.45, 0.6, t)) * minf(t * 30.0, 1.0)
				var u: float = maxf(t - 0.6, 0.0)
				return whistle * 0.55 + (sin(TAU * (120.0 - 120.0 * u) * u) * exp(-u * 18.0) * 1.1 if t > 0.6 else 0.0)
			)
		"alien_alert":
			# A sergeant's whistle.
			data = _make(0.5, rng, func(t, n, st):
				st.ph += TAU * (2350.0 + 130.0 * sin(TAU * 38.0 * t)) / RATE
				return (sin(st.ph) + n * 0.12) * minf(t * 60.0, 1.0) * (1.0 - smoothstep(0.34, 0.5, t)) * 0.6
			)
		"hurt":
			data = _make(0.22, rng, func(t, n, st):
				st.lp += (n - st.lp) * 0.06
				return sin(TAU * 85.0 * t) * exp(-t * 18.0) + st.lp * exp(-t * 20.0) * 2.0
			)
		"step", "land":
			var hard := 1.0 if name == "step" else 1.8
			data = _make(0.12 * hard, rng, func(t, n, st):
				st.lp += (n - st.lp) * 0.07
				st.hp += (n - st.hp) * 0.5
				return (st.lp * 2.2 + (n - st.hp) * 0.15) * exp(-t * 45.0 / hard)
			)
		"reload":
			# Cylinder swings out, a rattle of shells, cylinder snaps back.
			data = _make(1.2, rng, func(t, n, st):
				var v := 0.0
				for click in [0.02, 0.38, 0.47, 0.56, 1.05]:
					var dt: float = t - click
					if dt >= 0.0 and dt < 0.08:
						v += (sin(TAU * 3100.0 * dt) * 0.5 + n * 0.6) * exp(-dt * 120.0)
				return v
			)
		"empty":
			data = _make(0.08, rng, func(t, n, st):
				return (sin(TAU * 2800.0 * t) * 0.6 + n * 0.5) * exp(-t * 110.0)
			)
		"hitmarker":
			data = _make(0.06, rng, func(t, n, st):
				var tick:=sin(TAU*(2260.-9300.*t)*t)*.64
				return (tick+n*.54)*exp(-t*79.)+sin(TAU*t*862.)*.31*exp(-t*52.)
			)
		"kill":
			data = _make(0.3, rng, func(t, n, st):
				var glass := sin(TAU*1568.*t)+sin(TAU*2352.*t)*.47
				var thud := sin(TAU*t*(139.-195.*t))*exp(-t*23.)
				return (glass*.48+n*.42)*exp(-t*29.)+thud*.72
			)
		"bugle", "retreat":
			# The army's bugle. The charge climbs; the retreat falls over itself coming down.
			var notes: Array = [[0.0, 392.0, 0.13], [0.15, 523.0, 0.13], [0.3, 659.0, 0.13], [0.45, 784.0, 0.34], [0.85, 659.0, 0.14], [1.0, 784.0, 0.75]] if name == "bugle" \
				else [[0.0, 784.0, 0.16], [0.2, 659.0, 0.16], [0.4, 523.0, 0.16], [0.62, 494.0, 0.2], [0.9, 392.0, 0.22], [1.2, 262.0, 0.8]]
			data = _make(2.1, rng, func(t, n, st):
				var v := 0.0
				for note in notes:
					var u: float = t - note[0]
					if u >= 0.0 and u < note[2] + 0.1:
						var f: float = note[1] * (1.0 + 0.012 * sin(TAU * 6.5 * t)) * (1.0 - (0.16 * u if name == "retreat" and note[0] > 1.0 else 0.0))
						st.ph += TAU * f / RATE
						var env: float = minf(u * 40.0, 1.0) * clampf((note[2] + 0.1 - u) * 14.0, 0.0, 1.0)
						v += (sin(st.ph) + 0.6 * sin(2.0 * st.ph) + 0.45 * sin(3.0 * st.ph) + 0.25 * sin(4.0 * st.ph) + n * 0.03) * env
				return tanh(v * 0.7)
			)
		"dizzy":
			# Little birds.
			data = _make(1.6, rng, func(t, _n, st):
				var u: float = fmod(t, 0.2)
				var f: float = 2100.0 + 900.0 * sin(PI * u / 0.12) + 250.0 * floorf(fmod(t / 0.2, 3.0))
				st.ph += TAU * f / RATE
				return sin(st.ph) * (1.0 if u < 0.12 else 0.0) * sin(PI * minf(u / 0.12, 1.0)) * (1.0 - t / 1.6) * 0.5
			)
		"oof":
			data = _make(0.34, rng, func(t, n, st):
				var f: float = 210.0 - 260.0 * t
				st.ph += TAU * f / RATE
				var saw: float = fmod(st.ph / TAU, 1.0) * 2.0 - 1.0
				st.lp += (saw - st.lp) * 0.16
				return (st.lp * 1.5 + n * 0.05) * minf(t * 60.0, 1.0) * exp(-t * 7.0)
			)
		"splat":
			data = _make(0.22, rng, func(t, n, st):
				st.lp += (n - st.lp) * (0.35 * exp(-t * 14.0) + 0.04)
				return st.lp * 2.0 * exp(-t * 17.0) + sin(TAU * (180.0 + 420.0 * exp(-t * 60.0)) * t) * exp(-t * 34.0) * 0.6
			)
		"cash":
			data = _make(0.7, rng, func(t, n, _st):
				var v: float = n * exp(-t * 70.0) * 0.4
				for bell in [[0.05, 2093.0], [0.13, 2637.0]]:
					var u: float = t - bell[0]
					if u > 0.0:
						v += (sin(TAU * bell[1] * u) + 0.4 * sin(TAU * bell[1] * 2.76 * u)) * exp(-u * 9.0) * 0.5
				return v
			)
		"thud":
			data = _make(0.2, rng, func(t, n, st):
				st.lp += (n - st.lp) * 0.2
				return sin(TAU * (150.0 - 180.0 * t) * t) * exp(-t * 26.0) + st.lp * exp(-t * 38.0) * 1.1
			)
		"clop":
			data = _make(0.12, rng, func(t, n, _st):
				return (sin(TAU * 900.0 * t) * 0.8 + sin(TAU * 1430.0 * t) * 0.4 + n * 0.2) * exp(-t * 55.0)
			)
		"ship":
			data = _make(2.4, rng, func(t, _n, st):
				st.ph += TAU * 110.0 / RATE
				var v: float = sin(st.ph) + 0.7 * sin(st.ph * 1.5) + 0.4 * sin(st.ph * 2.0) + 0.2 * sin(st.ph * 3.01)
				return v * 0.4 * smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(1.7, 2.4, t))
			)
		"pluck":
			data = _make(0.16, rng, func(t, n, _st):
				return sin(TAU * (420.0 + 900.0 * t) * t) * exp(-t * 26.0) + n * exp(-t * 60.0) * 0.5
			)
		"whiz":
			data = _make(0.22, rng, func(t, n, st):
				st.lp += (n - st.lp) * 0.3
				var env: float = sin(PI * t / 0.22)
				return (n - st.lp) * env * env * 0.8
			)
		_:
			data = _make(0.05, rng, func(_t, _n, _st): return 0.0)
	return _to_wav(data)

## Renders `length` seconds: fn(t, white_noise, state) -> sample. `state` carries filters/phase.
static func _make(length: float, rng: RandomNumberGenerator, fn: Callable) -> PackedFloat32Array:
	var count := int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	var st := {"lp": 0.0, "hp": 0.0, "ph": 0.0}
	for i in count:
		out[i] = fn.call(float(i) / RATE, rng.randf_range(-1.0, 1.0), st)
	return out

static func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var peak := 0.001
	for v in samples:
		peak = maxf(peak, absf(v))
	var gain := 0.9 / peak
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i] * gain, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	return w

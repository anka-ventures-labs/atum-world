extends Node
## Main controller for the playable street. All live inputs and the recorder
## share LivingRun. The crash lab can still run as its own scene.
const Live:=preload("living_run.gd")
const Rig:=preload("living_camera.gd")
const Meter:=preload("living_meter.gd")
const Store:=preload("aftermath.gd")
const Lab:=preload("crash_lab.tscn")
const Bank:=preload("res://addons/anka_world/audio/bank.gd")
const Motor:=preload("res://addons/anka_world/audio/car_sound.gd")
const Voices:=preload("res://addons/anka_world/audio/voices.gd")
const SAMPLES:="res://assets/sounds/everyday/sounds"
const DT:=1./60.
var run:Live
var cam:Rig
var dash:Meter
var motor:Motor
var voices:Voices
var shelf:Bank
var lab:Node
var reduced:=false
var slow:=false
var save_path:=Live.SAVE
var _rate:=1.

func _ready() -> void:
	build.call_deferred()

func build() -> void:
	_rate=Engine.time_scale
	shelf=Bank.open(SAMPLES+".json",SAMPLES+".bin")
	start()
	get_tree().physics_frame.connect(_step)

func _silence() -> void:
	if is_instance_valid(motor): motor.stop()
	if is_instance_valid(voices): voices.silence(true)
	if is_instance_valid(run): run.sounds.stop()

func start(auto:=true,restored:={},test_speed:=0.,barrier_mode:=0) -> void:
	if lab:
		lab.free()
		lab=null
	if run:
		_silence()
		run.free()
	if not cam:
		cam=Rig.new()
		add_child(cam)
	cam.view=Rig.CHASE
	cam.fresh=true
	cam.make_current()
	run=Live.new()
	run.driving=auto
	run.barrier_mode=clampi(restored.get("incident",{}).get("barrier",barrier_mode),0,3)
	if run.barrier_mode:
		run.launch_kmh=57.394 if run.barrier_mode==Live.Barrier.WALL else 65.06
		cam.view=Rig.ROAD
	if test_speed>0.:
		run.brake_trial=true
		run.launch_kmh=test_speed
	if not auto: run.launch_kmh=0.
	run.detail=not reduced
	add_child(run)
	voices=Voices.new()
	run.add_child(voices)
	voices.setup(shelf,5)
	motor=Motor.new()
	run.add_child(motor)
	motor.setup(shelf,voices,run.player.car)
	if not dash:
		dash=Meter.new()
		add_child(dash)
	dash.guide=false
	dash.visible=true
	dash.bind(run,cam)
	if restored:
		if Store.restore(run,restored): dash.notice("Street restored")
		else:
			start(false)
			dash.notice("Incompatible snapshot")
			return
	cam.track(run,DT)

func _step() -> void:
	if not run or lab: return
	# Creation during an input event can precede the first Jolt step.
	# Match a cold launch by sampling the driver after the first roll.
	if run.driving and run.clock==0. and is_equal_approx(run.player.position.z,58.): return
	var dt:=DT*Engine.time_scale
	var was_auto:=run.driving
	run.step(dt,cam)
	if was_auto and run.trapped and not run.driving:
		cam.view=Rig.CHASE
		cam.fresh=true
		dash.notice("Stuck   •   WASD or R to reset")
	cam.track(run,dt)
	voices.listener=cam.global_position
	motor.sync(dt,cam.global_position,{"inside":cam.view==Rig.BELT,"awake":true,
		"horn":Input.is_physical_key_pressed(KEY_J),"load":absf(run.player.drive_force)/13200.})
	dash.queue_redraw()

func _input(event:InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo: return
	var key:int=event.physical_keycode
	if key==KEY_TAB:
		if lab:
			start()
		elif run:
			Engine.time_scale=_rate
			slow=false
			dash.hide()
			_silence()
			run.free()
			run=null
			cam.free()
			cam=null
			lab=Lab.instantiate()
			add_child(lab)
		return
	if not run or lab: return
	match key:
		KEY_ESCAPE: get_tree().quit()
		KEY_R: start(false)
		KEY_0: start()
		KEY_1,KEY_2:
			var speed:=100. if key==KEY_1 else 120.
			start(true,{},speed)
			dash.notice("Full brake from %d km/h"%int(speed))
		KEY_3,KEY_4,KEY_5:
			var mode:=int(key-KEY_3)+1
			start(true,{},0.,mode)
			dash.notice(Live.Barrier.NAMES[mode]+"   •   T for slow motion")
		KEY_H:
			dash.visible=true
			dash.guide=not dash.guide
		KEY_F2: dash.visible=not dash.visible
		KEY_L:
			reduced=not reduced
			run.detail=not reduced
			dash.notice("Reduced effects" if reduced else "Full effects")
		KEY_T:
			slow=not slow
			Engine.time_scale=.35 if slow else _rate
			dash.notice("Slow motion" if slow else "Normal speed")
		KEY_F5:
			dash.notice("Street saved" if Store.save(run,"living",save_path) else "Save failed")
		KEY_F9:
			var data:=Store.read(save_path)
			if data.get("mode")=="living": start(false,data)
			else: dash.notice("No valid street snapshot")
		KEY_B,KEY_I,KEY_C:
			match key:
				KEY_B: cam.view=Rig.CHASE if cam.view==Rig.BELT else Rig.BELT
				KEY_I: cam.view=Rig.CHASE if cam.view==Rig.INSPECT else Rig.INSPECT
				KEY_C: cam.view=(cam.view+1)%4 if cam.view<4 else Rig.CHASE
			cam.fresh=true
			dash.notice(dash.VIEWS[cam.view])
		KEY_W,KEY_S,KEY_A,KEY_D,KEY_SPACE:
			if run.driving:
				run.driving=false
				if cam.view in [Rig.ROAD,Rig.SHOP]:
					cam.view=Rig.CHASE
					cam.fresh=true
				dash.notice("Manual control")
			dash.guide=false

func _exit_tree() -> void:
	_silence()
	Engine.time_scale=_rate

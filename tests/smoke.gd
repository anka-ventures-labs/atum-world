extends SceneTree
const Frame = preload("res://addons/anka_world/lab/frame.gd")
const Chassis = preload("res://addons/anka_world/vehicles/chassis.gd")

func _initialize():
	run.call_deferred()

func run():
	bump_stops()
	var chart := Image.create(20, 10, false, Image.FORMAT_RGB8)
	chart.fill(Color.BLACK)
	chart.fill_rect(Rect2i(10,0,10,10), Color.WHITE)
	var args := OS.get_cmdline_user_args()
	if args.size() == 1:
		assert(chart.save_png(args[0].path_join("chart.png")) == OK)
	var result := Frame.measure(chart, Rect2i(), 1)
	assert(result.samples == 200 and result.mean_y == 127.5)
	assert(result.p5_y == 0 and result.p95_y == 255)
	assert(result.channel_clip_fraction == .5 and result.black_fraction == .5)
	assert(Frame.measure(chart, Rect2i(10,0,12,10),1).p50_y == 255)
	assert(Frame.measure(chart, Rect2i(30,0,5,5)).is_empty())
	assert(Frame.measure(chart, Rect2i(),0).is_empty())
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(2,3,7)
	var record := Frame.camera_record(camera,chart)
	assert(record.eye_m == [2.,3.,7.] and record.forward == [0.,0.,-1.])
	camera.free()
	var previous := 0.
	for lever in [.25,.65]:
		var car := Chassis.new()
		for i in 120:
			car.update(1./60., 8., float(i)/180., lever)
		assert(absf(car.roll)>previous and car.body().is_finite())
		previous=absf(car.roll)
		for i in 120:
			car.update(1./60.,0.,0.,lever,true)
		assert(absf(car.roll)<.0001 and absf(car.heave)<.0001)
	print("PASS chart, camera, two chassis heights and parked settling")
	quit()


# A long van can reach the end of its travel at smaller angles than a city car.
# Braking and steering load the same corner. Neither may move the axles.
func bump_stops():
	for length in [1.1, 2.8]:
		var parts := {}
		for side in [-.8, .8]:
			for end in [-length, length]:
				parts[parts.size()] = {"role": "wheel", "pivot": [side,.35,end]}
		var ride := Chassis.new()
		ride.mount({"parts": parts, "bump_travel": .048})
		var centre := Vector3.UP * .35
		ride.pitch = .003
		ride.roll = -.004
		var free := Basis(Vector3.RIGHT, .003) * Basis(Vector3.BACK, -.004)
		assert(ride.body().basis.is_equal_approx(free))
		assert((ride.body() * centre).is_equal_approx(centre))
		var previous := 0.
		var rate := 1.
		for i in range(1, 41):
			ride.pitch = .074 * i / 40.
			ride.roll = .095 * i / 40.
			var at := Vector3(.8, .35, -length)
			var rise: float = (ride.body() * at - at).y
			assert(rise > previous and rise < .0481)
			assert(rise - previous <= rate + .000002)
			rate = rise - previous
			previous = rise
		assert(previous > .042)
		ride.reset()
		assert(ride.body().is_equal_approx(Transform3D.IDENTITY))
	print("PASS axle-height rotation and progressive stops on short and long vehicles")
	# Single-track pitch rotates about the road. Rider lean comes from the controller.
	var bike := Chassis.new()
	var spec := {"parts": {"fore": {"role": "wheel", "pivot": [0.,.28,-.65]}, "aft": {"role": "wheel", "pivot": [0.,.26,.72]}}}
	var rear := Vector3(0.,.26,.72)
	for fitted in [false, true, false]:
		if fitted: spec.bump_travel = .024
		else: spec.erase("bump_travel")
		bike.mount(spec)
		bike.pitch = .074
		assert(bike.body().origin.is_equal_approx(Vector3.ZERO))
		var dip := (rear - bike.body() * rear).y
		if fitted: assert(dip > .022 and dip < .0241)
		else: assert(dip > .053)
	print("PASS optional pitch stop on two wheels and unmodified ride without one")

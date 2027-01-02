extends Node3D
## Live leather reins from the horse's bit rings to the rider's hands (or draped
## to the neck rein points when unmounted), and long driving reins when hitched
## to a `cart.gd` (or `long_reins = true`): from the bit through the harness
## terret rings on the collar/pad/yoke to the driver's palms, including a team
## of two, put away when nobody drives.
##
## Call `update()` right after stepping the horse, cart and rider/driver so both
## ends match the final bones.

const SEGMENTS := 10
const FRONT_SEGMENTS := 8
const BACK_SEGMENTS := 14
const BIGHT_SEGMENTS := 4
const WIDTH := 0.015
## How far off the line of the model the rein lies at most, for a horse of one metre: that line touches
## the neck where it bends.
const CLEAR := 0.020
const TERRET_RADIUS := 0.028

const _STRAP_SHADER_CODE := """shader_type spatial;
render_mode cull_disabled;
uniform vec3 albedo : source_color = vec3(0.11, 0.06, 0.032);
uniform float rough = 0.62;
void fragment() {
	vec3 n = cross(dFdy(VERTEX), dFdx(VERTEX));
	float l2 = dot(n, n);
	if (l2 > 1e-10) {
		n *= inversesqrt(l2);
		NORMAL = FRONT_FACING ? n : -n;
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
}
"""

var horse: Node3D
## Optional team of two horses `[near_left, off_right]` for pair driving.
## Auto-populated from `cart.mounts` when `cart` has two hitched mounts.
var horses: Array[Node3D] = []
## Optional `cart.gd` node: enables long driving reins, front-board clearance and pair detection.
var cart: Node3D = null
## Set true to draw long driving reins even without a `cart.gd` node.
var long_reins := false
## Draw small harness terret rings at each horse's `terret(side)` in long-reins mode.
var show_terrets := true
## Optional people/controller.gd (reads palm("left") and palm("right")).
var person: Node3D
## Optional func(side: float) -> Vector3 overriding where the rein ends at the hand (-1 left, +1 right).
var hand_at := Callable()
## Slack factor (1.08 means 8% extra length before pulling taut).
var slack := 1.08
## Slack factor for the long span from terret to driver's palms.
var long_slack := 1.05
var colour := Color(0.11, 0.06, 0.032)
var terret_colour := Color(0.58, 0.44, 0.18)
## Skip updating and hide straps beyond this distance from the active camera (<= 0 disables).
var cull_distance := 50.0
## Update every second step beyond this distance from the active camera (<= 0 disables).
var far_distance := 22.0
## Skip updating when the whole horse/cart rig lies outside the active camera's view cone.
var cull_offscreen := true

static var _tables_ready := false
static var _strap_shader: Shader = null
static var _back_t := PackedFloat32Array()
static var _back_arch := PackedFloat32Array()
static var _front_t := PackedFloat32Array()
static var _front_sin := PackedFloat32Array()
static var _front_arch := PackedFloat32Array()
static var _seg_t := PackedFloat32Array()
static var _seg_sin := PackedFloat32Array()
static var _seg_arch := PackedFloat32Array()
static var _bight_t := PackedFloat32Array()
static var _bight_arch := PackedFloat32Array()
static var _line_tabs := {}


class HorseClear:
	var horse: Node3D = null
	var xf := Transform3D.IDENTITY
	var inv := Transform3D.IDENTITY
	var basis := Basis.IDENTITY
	var withers := 1.3
	var half_w := 0.28
	var nose := -1.0
	var rump := 0.95
	var fallback_y := 1.34
	var neck_r := 0.1885
	var nr0 := 0.0
	var nr1 := 0.0
	var nr2 := 0.0
	var nr0_sq := 0.0
	var nr1_sq := 0.0
	var nr2_sq := 0.0
	var prof_x: Array[float] = []
	var prof_z: Array[float] = []
	var prof_y: Array[float] = []
	var prof_hw: Array[float] = []
	var prof_inv_span: Array[float] = []
	var prof_dpx: Array[float] = []
	var prof_dpy: Array[float] = []
	var prof_dhw: Array[float] = []
	var prof_n := 0
	var prof_min_x := 0.0
	var prof_max_x := 0.0
	var neck: Array[Vector3] = []
	var anchors: Array = [
		Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO,
		Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO,
	]
	var w_bones: Array[Transform3D] = []
	var drive_sides: Array = []
	var front_loc_l: Array[Vector3] = []
	var front_loc_r: Array[Vector3] = []
	var front_head_pos := Vector3.INF
	var front_head_z := Vector3.ZERO
	var front_age := 99
	var front_n := 0
	var croup_y := 0.0
	var last_pose_rev := -1
	var has_driving_data := false
	var has_rein_line := false
	var has_terret := false
	var has_harnessed := false
	var has_body_clear := false
	var is_ox := false
	var neck_is_local := false


class BoardClear:
	var valid := false
	var inv := Transform3D.IDENTITY
	var z := 0.0
	var half_x := 0.0
	var top_y0 := 0.0
	var top_yx := 0.0


var _mesh := ArrayMesh.new()
var _mesh_rid := RID()
var _view := MeshInstance3D.new()
var _mat := ShaderMaterial.new()
var _terret_mesh := ImmediateMesh.new()
var _terret_view := MeshInstance3D.new()
var _terret_mat := StandardMaterial3D.new()
var _hides: Array[Node3D] = []
var _lines := { -1: PackedVector3Array(), 1: PackedVector3Array() }
var _team_lines: Array[PackedVector3Array] = []
var _ends := { -1: [Vector3.ZERO, Vector3.ZERO], 1: [Vector3.ZERO, Vector3.ZERO] }
var _terrets: Array[Vector3] = []

var _cached_person: Node3D = null
var _person_has_palm := false
var _person_has_seated := false
var _person_skel: Skeleton3D = null
var _person_hand_l := -1
var _person_hand_r := -1
var _person_grip_l := Vector3.ZERO
var _person_grip_r := Vector3.ZERO
var _hands_buf: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _cached_cart: Node3D = null
var _cart_has_board := false
var _cached_horse: Node3D = null
var _horse_has_bit := false
var _horse_has_riding_bones := false
var _horse_has_line := false
var _horse_withers := 1.3
var _horse_bits: Array = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _ride_bones: Array[Transform3D] = []
var _ride_loc_l: Array[Vector3] = []
var _ride_loc_r: Array[Vector3] = []
var _ride_sides_ref: Array = []
var _ride_skin_age := 99
var _ride_head_pos := Vector3.INF
var _ride_head_z := Vector3.ZERO
var _ride_last_bl := Vector3.INF
var _ride_last_br := Vector3.INF
var _ride_last_hl := Vector3.INF
var _ride_last_hr := Vector3.INF
var _lift_valid := false
var _lift_age := 99
var _lift_n_team := 0
var _lift_h0 := 0
var _lift_h1 := 0
var _lift_cart_id := 0
var _lift_has_cart := false
var _lift_cart_y := 0.0
var _lift_fb_valid := false
var _lift_fb_top := 0.0
var _lift_fb_z := 0.0
var _lift_croup0 := 0.0
var _lift_croup1 := 0.0
var _lift_ring_wy0 := 0.0
var _lift_ring_wy1 := 0.0
var _lift_mcolin := INF
var _lift_ring: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _lift_tgt: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _lift_y: Array = []
var _lift_wc: Array = []
var _lift_buckle_i := PackedInt32Array([0, 0])
var _solve_mcolin := INF
var _ceil_src: Array[int] = []
var _f_count := 0
var _f_vi := 0
var _f_off := Vector3.ZERO
var _f_loc_a := Vector3.ZERO
var _f_loc_b := Vector3.ZERO
var _f_up_loc := Vector3.UP
var _f_flat_up := true
var _has_terret_mesh := false
var _aabb_is_local := false
var _lines_dirty := false
var _strand_count := 0
var _strand_vstart := PackedInt32Array([0, 0, 0, 0])
var _strand_len := PackedInt32Array([0, 0, 0, 0])
var _strand_is_local := false

var _team_buf: Array[Node3D] = []
var _clear_pool: Array[HorseClear] = []
var _board_clear := BoardClear.new()
var _strand_bufs: Array[PackedVector3Array] = [
	PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array()
]
var _model_line_buf := PackedVector3Array()
var _free_y: Array[float] = []
var _ceil_y: Array[float] = []
var _ys: Array[float] = []
var _prev_y: Array[float] = []
var _hull_i: Array[int] = []
var _hull_y: Array[float] = []
var _verts := PackedVector3Array()
var _indices := PackedInt32Array()
var _mesh_arrays: Array = []
var _topo_counts := PackedInt32Array()
var _cur_counts := PackedInt32Array()
var _vcursor := 0
var _rcursor := 0
var _far_tick := 0


static func _init_tables() -> void:
	if _tables_ready: return
	_tables_ready = true
	_strap_shader = Shader.new()
	_strap_shader.code = _STRAP_SHADER_CODE
	_back_t.resize(BACK_SEGMENTS + 1)
	_back_arch.resize(BACK_SEGMENTS + 1)
	for i in BACK_SEGMENTS + 1:
		var t := float(i) / float(BACK_SEGMENTS)
		_back_t[i] = t
		_back_arch[i] = 4.0 * t * (1.0 - t)
	_front_t.resize(FRONT_SEGMENTS + 1)
	_front_sin.resize(FRONT_SEGMENTS + 1)
	_front_arch.resize(FRONT_SEGMENTS + 1)
	for i in FRONT_SEGMENTS + 1:
		var t := float(i) / float(FRONT_SEGMENTS)
		_front_t[i] = t
		_front_sin[i] = sin(PI * t)
		_front_arch[i] = 4.0 * t * (1.0 - t)
	_seg_t.resize(SEGMENTS + 1)
	_seg_sin.resize(SEGMENTS + 1)
	_seg_arch.resize(SEGMENTS + 1)
	for i in SEGMENTS + 1:
		var t := float(i) / float(SEGMENTS)
		_seg_t[i] = t
		_seg_sin[i] = sin(PI * t)
		_seg_arch[i] = 4.0 * t * (1.0 - t)
	_bight_t.resize(BIGHT_SEGMENTS + 1)
	_bight_arch.resize(BIGHT_SEGMENTS + 1)
	for i in BIGHT_SEGMENTS + 1:
		var t := float(i) / float(BIGHT_SEGMENTS)
		_bight_t[i] = t
		_bight_arch[i] = 4.0 * t * (1.0 - t)


static func _line_tab(m: int) -> Dictionary:
	if _line_tabs.has(m): return _line_tabs[m]
	var n := m + 1
	var om2 := PackedFloat32Array()
	var t2 := PackedFloat32Array()
	var t12 := PackedFloat32Array()
	var sinp := PackedFloat32Array()
	om2.resize(n); t2.resize(n); t12.resize(n); sinp.resize(n)
	var inv_m := 1.0 / float(m)
	for i in n:
		var t := float(i) * inv_m
		var om := 1.0 - t
		om2[i] = om * om
		var sq := t * t
		t2[i] = sq
		var p4 := sq * sq
		t12[i] = p4 * p4 * p4
		sinp[i] = sin(PI * t)
	var tab := {"om2": om2, "t2": t2, "t12": t12, "sinp": sinp}
	_line_tabs[m] = tab
	return tab


func _init(of_horse: Node3D = null, of_person: Node3D = null, of_cart: Node3D = null) -> void:
	_init_tables()
	horse = of_horse
	person = of_person
	cart = of_cart
	top_level = true
	_mesh_rid = _mesh.get_rid()
	_mat.shader = _strap_shader
	_mat.set_shader_parameter("albedo", colour)
	_mat.set_shader_parameter("rough", 0.62)
	_view.mesh = _mesh
	_view.material_override = _mat
	_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_view)
	_terret_mat.albedo_color = terret_colour
	_terret_mat.metallic = 0.78
	_terret_mat.roughness = 0.34
	_terret_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_terret_view.mesh = _terret_mesh
	_terret_view.material_override = _terret_mat
	_terret_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_terret_view)
	_free_y.resize(BACK_SEGMENTS + 1)
	_ceil_y.resize(BACK_SEGMENTS + 1)
	_ceil_src.resize(BACK_SEGMENTS + 1)
	_ys.resize(BACK_SEGMENTS + 1)
	_prev_y.resize(BACK_SEGMENTS + 1)
	_hull_i.resize(BACK_SEGMENTS + 1)
	_hull_y.resize(BACK_SEGMENTS + 1)
	for _k in 4:
		var ly: Array[float] = []; ly.resize(BACK_SEGMENTS + 1)
		var lwc: Array[float] = []; lwc.resize(BACK_SEGMENTS + 1)
		_lift_y.append(ly)
		_lift_wc.append(lwc)
	_cur_counts.resize(6)
	_mesh_arrays.resize(Mesh.ARRAY_MAX)
	for _i in 2:
		_clear_pool.append(HorseClear.new())


func _exit_tree() -> void:
	_hide_horses([])


func _hide_horses(want: Array[Node3D]) -> void:
	var n := want.size()
	if _hides.size() == n:
		var same := true
		for i in n:
			if _hides[i] != want[i]:
				same = false
				break
		if same: return
	for prev in _hides:
		if is_instance_valid(prev) and not prev in want and prev.has_method("own_reins"):
			prev.own_reins(true)
	var kept: Array[Node3D] = []
	for h in want:
		if is_instance_valid(h) and h.has_method("own_reins"):
			if not h in _hides: h.own_reins(false)
			kept.append(h)
	_hides = kept


## True while reins are currently drawn (false when put away or untacked).
func active() -> bool:
	return _view.visible


## Returns [bit_world, hand_world] of the most recently drawn rein on `side` (-1 left, +1 right).
func endpoints(side: float) -> Array:
	return _ends[-1 if side < 0.0 else 1]


## The points of the rein drawn last on `side`, from the bit to the hand.
func line(side: float) -> PackedVector3Array:
	if _lines_dirty: _materialize_lines()
	return _lines[-1 if side < 0.0 else 1]


## Every drawn rein polyline (2 for single horse, 4 for a team of two).
func team_lines() -> Array[PackedVector3Array]:
	if _lines_dirty: _materialize_lines()
	return _team_lines


func _materialize_lines() -> void:
	_lines_dirty = false
	_team_lines.clear()
	if _strand_count <= 0:
		_lines[-1] = PackedVector3Array()
		_lines[1] = PackedVector3Array()
		return
	var xf := _view.transform
	var use_xf := _strand_is_local
	for k in _strand_count:
		var n := _strand_len[k]
		var vi := _strand_vstart[k]
		var pts := _strand_bufs[k]
		if pts.size() != n: pts.resize(n)
		if use_xf:
			for i in n:
				pts[i] = xf * ((_verts[vi] + _verts[vi + 1]) * 0.5)
				vi += 2
		else:
			for i in n:
				pts[i] = (_verts[vi] + _verts[vi + 1]) * 0.5
				vi += 2
		_team_lines.append(pts)
	_lines[-1] = _strand_bufs[0]
	_lines[1] = _strand_bufs[1] if _strand_count >= 2 else PackedVector3Array()


## World positions of the harness terrets used in the most recent long-reins update.
func terret_points() -> Array[Vector3]:
	return _terrets


func _sync_refs() -> void:
	if _cached_person != person:
		_cached_person = person
		_person_skel = null
		_person_hand_l = -1
		_person_hand_r = -1
		_person_has_palm = is_instance_valid(person) and person.has_method("palm")
		_person_has_seated = _person_has_palm and person.has_method("is_seated")
	if _cached_cart != cart:
		_cached_cart = cart
		_cart_has_board = is_instance_valid(cart) and cart.has_method("front_board")
		_lift_valid = false
	if _cached_horse != horse:
		_cached_horse = horse
		_ride_skin_age = 99
		_ride_head_pos = Vector3.INF
		_ride_last_bl = Vector3.INF
		_ride_sides_ref = []
		if is_instance_valid(horse):
			_horse_has_bit = horse.has_method("bit")
			_horse_has_riding_bones = horse.has_method("fill_riding_bones")
			_horse_has_line = _horse_has_riding_bones or horse.has_method("rein_line")
			_horse_withers = float(horse.size.get("withers", 1.3))
		else:
			_horse_has_bit = false
			_horse_has_riding_bones = false
			_horse_has_line = false
			_horse_withers = 1.3


func _is_long() -> bool:
	return long_reins or is_instance_valid(cart)


func _has_driver() -> bool:
	if hand_at.is_valid(): return true
	if _person_has_palm and is_instance_valid(person):
		return bool(person.is_seated()) if _person_has_seated else true
	return false


func _fill_team() -> int:
	_team_buf.clear()
	if not horses.is_empty():
		for h in horses:
			if is_instance_valid(h) and h.has_method("bit") and h.tacked():
				_team_buf.append(h)
		return _team_buf.size()
	if is_instance_valid(cart) and cart.mounts.size() >= 2:
		for m in cart.mounts:
			if is_instance_valid(m) and is_instance_valid(m.body):
				var b: Node3D = m.body
				if b.tacked(): _team_buf.append(b)
		if _team_buf.size() >= 2: return _team_buf.size()
		_team_buf.clear()
	if _horse_has_bit and is_instance_valid(horse) and horse.tacked():
		_team_buf.append(horse)
	return _team_buf.size()


func _put_away() -> void:
	if _mesh.get_surface_count() > 0:
		_mesh.clear_surfaces()
		_topo_counts.resize(0)
	if _has_terret_mesh:
		_terret_mesh.clear_surfaces()
		_has_terret_mesh = false
	_view.visible = false
	_terret_view.visible = false
	_lines_dirty = false
	_strand_count = 0
	_lines[-1] = PackedVector3Array()
	_lines[1] = PackedVector3Array()
	_team_lines.clear()
	_terrets.clear()
	_hide_horses([])
	_lift_valid = false


## Returns 0 to draw now, 1 to skip this frame while keeping the last mesh (far throttle),
## or -1 to hide and skip (beyond cull_distance or outside camera view cone).
func _visibility_state(center: Vector3, radius: float) -> int:
	if not is_inside_tree(): return 0
	var vp := get_viewport()
	if vp == null: return 0
	var cam := vp.get_camera_3d()
	if cam == null: return 0
	var cam_xf := cam.global_transform
	var rel := center - cam_xf.origin
	var d2 := rel.length_squared()
	if cull_distance > 0.0 and d2 > cull_distance * cull_distance:
		return -1
	if cull_offscreen:
		var fwd := -rel.dot(cam_xf.basis.z)
		if fwd < -radius:
			return -1
		if fwd > 0.0:
			var vp_sz := vp.get_visible_rect().size
			var aspect := vp_sz.x / maxf(vp_sz.y, 1.0)
			var half_tan := tan(deg_to_rad(cam.fov * 0.5)) * maxf(1.0, aspect) * 1.18
			var lim := fwd * half_tan + radius
			if d2 - fwd * fwd > lim * lim:
				return -1
	if far_distance > 0.0 and d2 > far_distance * far_distance and _view.visible and _mesh.get_surface_count() > 0:
		_far_tick += 1
		if (_far_tick & 1) == 1:
			return 1
	return 0


static func _ribbon_offset(span_dir: Vector3, hint: Vector3) -> Vector3:
	var across := span_dir.cross(hint)
	var a2 := across.length_squared()
	if a2 < 1e-6:
		across = span_dir.cross(Vector3.UP)
		a2 = across.length_squared()
		if a2 < 1e-6:
			across = span_dir.cross(Vector3.RIGHT)
			a2 = across.length_squared()
			if a2 < 1e-6:
				return Vector3(WIDTH * 0.5, 0.0, 0.0)
	return across * ((WIDTH * 0.5) / sqrt(a2))


func _reserve_ribbon(n: int) -> int:
	if _rcursor >= _cur_counts.size(): _cur_counts.resize(_rcursor + 2)
	_cur_counts[_rcursor] = n
	_rcursor += 1
	var vi := _vcursor
	_vcursor += n * 2
	if _verts.size() < _vcursor: _verts.resize(_vcursor)
	return vi


func _commit_mesh(bounds_center: Vector3, bounds_radius: float, is_local := false) -> void:
	if _vcursor == 0:
		if _mesh.get_surface_count() > 0:
			_mesh.clear_surfaces()
			_topo_counts.resize(0)
		return
	if _verts.size() != _vcursor:
		_verts.resize(_vcursor)
	var topo_changed := _topo_counts.size() != _rcursor or _mesh.get_surface_count() == 0
	if not topo_changed:
		for r in _rcursor:
			if _topo_counts[r] != _cur_counts[r]:
				topo_changed = true
				break
	if is_local:
		if not _aabb_is_local:
			var ext := Vector3(bounds_radius, bounds_radius, bounds_radius)
			_view.custom_aabb = AABB(bounds_center - ext, ext * 2.0)
			_aabb_is_local = true
	else:
		_aabb_is_local = false
		var ext := Vector3(bounds_radius, bounds_radius, bounds_radius)
		_view.custom_aabb = AABB(bounds_center - ext, ext * 2.0)
	if topo_changed:
		_topo_counts.resize(_rcursor)
		var total_idxs := 0
		for r in _rcursor:
			var n := _cur_counts[r]
			_topo_counts[r] = n
			if n >= 2: total_idxs += (n - 1) * 6
		_indices.resize(total_idxs)
		var ii := 0
		var vbase := 0
		for r in _rcursor:
			var n := _cur_counts[r]
			if n >= 2:
				for i in n - 1:
					var a := vbase + i * 2
					_indices[ii] = a; _indices[ii + 1] = a + 1; _indices[ii + 2] = a + 2
					_indices[ii + 3] = a + 1; _indices[ii + 4] = a + 3; _indices[ii + 5] = a + 2
					ii += 6
				vbase += n * 2
		_mesh_arrays[Mesh.ARRAY_VERTEX] = _verts
		_mesh_arrays[Mesh.ARRAY_INDEX] = _indices
		_mesh.clear_surfaces()
		_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _mesh_arrays, [], {}, Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
		_mesh_arrays[Mesh.ARRAY_VERTEX] = null
		_mesh_arrays[Mesh.ARRAY_INDEX] = null
	else:
		RenderingServer.mesh_surface_update_vertex_region(_mesh_rid, 0, 0, _verts.to_byte_array())


func update() -> void:
	_sync_refs()
	if _is_long():
		_update_long()
		return
	if _has_terret_mesh:
		_terret_mesh.clear_surfaces()
		_has_terret_mesh = false
	if _terret_view.visible: _terret_view.visible = false
	if not _terrets.is_empty(): _terrets.clear()
	if not _horse_has_bit or not is_instance_valid(horse) or not horse.tacked():
		_lines_dirty = false
		_strand_count = 0
		_team_lines.clear()
		if _mesh.get_surface_count() > 0:
			_mesh.clear_surfaces()
			_topo_counts.resize(0)
		_view.visible = false
		_hide_horses([])
		return
	if _hides.size() != 1 or _hides[0] != horse:
		_team_buf.clear()
		_team_buf.append(horse)
		_hide_horses(_team_buf)
	var withers := _horse_withers
	var h_xf := _rigid_xf(horse.global_transform)
	var vis := _visibility_state(h_xf.origin + Vector3(0.0, withers * 0.85, 0.0), withers * 1.9)
	if vis < 0:
		_view.visible = false
		return
	if vis > 0:
		return
	if not _view.visible: _view.visible = true
	_fill_hands()
	var hl := _hands_buf[0]
	var hr := _hands_buf[1]
	_vcursor = 0
	_rcursor = 0
	_strand_count = 2
	_lines_dirty = true
	if _horse_has_riding_bones:
		_view.transform = h_xf
		_strand_is_local = true
		var h_inv := _rigid_inv(h_xf)
		var hl_loc := h_inv * hl
		var hr_loc := h_inv * hr
		var head_l: Transform3D = horse.fill_head_bits(h_xf, _horse_bits)
		var epl: Array = _ends[-1]; epl[0] = _horse_bits[0]; epl[1] = hl
		var epr: Array = _ends[1]; epr[0] = _horse_bits[1]; epr[1] = hr
		var bl_loc: Vector3 = _horse_bits[2]
		var br_loc: Vector3 = _horse_bits[3]
		var need_skin := _ride_skin_age >= 3 or _ride_sides_ref.is_empty() \
			or _ride_head_pos.distance_squared_to(head_l.origin) > 9e-6 \
			or _ride_head_z.dot(head_l.basis.z) < 0.9994
		if not need_skin and _mesh.get_surface_count() > 0 \
			and _ride_last_bl.distance_squared_to(bl_loc) <= 9e-6 \
			and _ride_last_br.distance_squared_to(br_loc) <= 9e-6 \
			and _ride_last_hl.distance_squared_to(hl_loc) <= 9e-6 \
			and _ride_last_hr.distance_squared_to(hr_loc) <= 9e-6:
			_ride_skin_age += 1
			return
		_ride_last_bl = bl_loc; _ride_last_br = br_loc
		_ride_last_hl = hl_loc; _ride_last_hr = hr_loc
		if need_skin:
			_ride_sides_ref = horse.fill_riding_bones(_ride_bones)
			_ride_head_pos = head_l.origin
			_ride_head_z = head_l.basis.z
			_ride_skin_age = 1
			var rb_xfs := _ride_bones
			for si in 2:
				var lf: Dictionary = _ride_sides_ref[si]
				var n: int = lf.n
				var loc_dst: Array[Vector3] = _ride_loc_l if si == 0 else _ride_loc_r
				if loc_dst.size() != n: loc_dst.resize(n)
				var b0: PackedInt32Array = lf.b0
				var b1: PackedInt32Array = lf.b1
				var p0: PackedVector3Array = lf.p0
				var p1: PackedVector3Array = lf.p1
				var w0: PackedFloat32Array = lf.w0
				var w1: PackedFloat32Array = lf.w1
				for i in n:
					var bi1 := b1[i]
					loc_dst[i] = rb_xfs[b0[i]] * p0[i] if bi1 < 0 else (rb_xfs[b0[i]] * p0[i] * w0[i] + rb_xfs[bi1] * p1[i] * w1[i])
		else:
			_ride_skin_age += 1
		for si in 2:
			var sf := -1.0 if si == 0 else 1.0
			var la := bl_loc if si == 0 else br_loc
			var lb := hl_loc if si == 0 else hr_loc
			var off := _ribbon_offset(lb - la, Vector3(sf, 0.0, 0.0))
			var loc_src: Array[Vector3] = _ride_loc_l if si == 0 else _ride_loc_r
			var n := loc_src.size()
			var along := n - 1
			if along > 0:
				var vi := _reserve_ribbon(n)
				_strand_vstart[si] = vi
				_strand_len[si] = n
				var lf: Dictionary = _ride_sides_ref[si]
				var om2: PackedFloat32Array = lf.om2
				var t2: PackedFloat32Array = lf.t2
				var t12: PackedFloat32Array = lf.t12
				var sinp: PackedFloat32Array = lf.sinp
				var to_bit := la - loc_src[0]
				var to_hand := lb - loc_src[along]
				var in_x := minf(0.0, to_hand.x * sf) * sf
				var th_rem := Vector3(to_hand.x - in_x, to_hand.y, to_hand.z)
				var clear_x := sf * CLEAR * withers
				_verts[vi] = la - off; _verts[vi + 1] = la + off
				vi += 2
				for i in range(1, along):
					var lp := loc_src[i] + to_bit * om2[i] + th_rem * t2[i]
					lp.x += in_x * t12[i] + clear_x * sinp[i]
					_verts[vi] = lp - off; _verts[vi + 1] = lp + off
					vi += 2
				_verts[vi] = lb - off; _verts[vi + 1] = lb + off
			else:
				_fill_free_ride_verts(si, la, lb, withers, Vector3(sf, 0.0, 0.0), off)
		_emit_bight_verts(hl_loc, hr_loc, Vector3(0.0, 0.0, -1.0))
		_commit_mesh(Vector3.ZERO, 3.0, true)
		return
	_view.transform = Transform3D.IDENTITY
	_strand_is_local = false
	var basis := h_xf.basis
	var bit_l: Vector3 = horse.bit(-1)
	var bit_r: Vector3 = horse.bit(1)
	for idx in 2:
		var s := -1 if idx == 0 else 1
		var sf := float(s)
		var a := bit_l if idx == 0 else bit_r
		var b := hl if idx == 0 else hr
		var ep: Array = _ends[s]
		ep[0] = a
		ep[1] = b
		var out_dir := basis.x * sf
		var off := _ribbon_offset(b - a, out_dir)
		if _horse_has_line:
			var got: PackedVector3Array = horse.rein_line(s)
			var n := got.size()
			var along := n - 1
			if along > 0:
				var vi := _reserve_ribbon(n)
				_strand_vstart[idx] = vi
				_strand_len[idx] = n
				var tab := _line_tab(along)
				var om2: PackedFloat32Array = tab.om2
				var t2: PackedFloat32Array = tab.t2
				var t12: PackedFloat32Array = tab.t12
				var sinp: PackedFloat32Array = tab.sinp
				var to_bit := a - got[0]
				var to_hand := b - got[along]
				var inward := out_dir * minf(0.0, to_hand.dot(out_dir))
				var th_rem := to_hand - inward
				var out_clear := out_dir * (CLEAR * withers)
				_verts[vi] = a - off; _verts[vi + 1] = a + off
				vi += 2
				for i in range(1, along):
					var p := got[i] + to_bit * om2[i] + th_rem * t2[i] + inward * t12[i] + out_clear * sinp[i]
					_verts[vi] = p - off; _verts[vi + 1] = p + off
					vi += 2
				_verts[vi] = b - off; _verts[vi + 1] = b + off
			else:
				_fill_free_ride_verts(idx, a, b, withers, out_dir, off)
		else:
			_fill_free_ride_verts(idx, a, b, withers, out_dir, off)
	_emit_bight_verts(hl, hr, -basis.z)
	_commit_mesh(h_xf.origin, 3.0)


func _fill_free_ride_verts(slot: int, a: Vector3, b: Vector3, withers: float, out_dir: Vector3, off: Vector3) -> void:
	var dist := a.distance_to(b)
	var rest := maxf(dist, withers * 0.56 * slack)
	var sag := clampf(sqrt(maxf(0.0, rest - dist) * 0.16), 0.012, 0.18)
	var out_bow := out_dir * 0.022
	var n := SEGMENTS + 1
	var vi := _reserve_ribbon(n)
	_strand_vstart[slot] = vi
	_strand_len[slot] = n
	var ab := b - a
	for i in n:
		var p := a + ab * _seg_t[i] + out_bow * _seg_sin[i]
		p.y -= sag * _seg_arch[i]
		_verts[vi] = p - off; _verts[vi + 1] = p + off
		vi += 2


static func _rigid_xf(raw: Transform3D) -> Transform3D:
	return raw if absf(raw.basis.x.length_squared() - 1.0) < 1e-3 else raw.orthonormalized()


static func _rigid_inv(xf: Transform3D) -> Transform3D:
	var bt := xf.basis.transposed()
	return Transform3D(bt, -(bt * xf.origin))


func _update_long() -> void:
	var has_cart := is_instance_valid(cart)
	var quick_anchor := cart if has_cart else (horse if is_instance_valid(horse) else (horses[0] if not horses.is_empty() and is_instance_valid(horses[0]) else null))
	if quick_anchor != null:
		var qvis := _visibility_state(quick_anchor.global_position + Vector3(0.0, 1.1, 0.0), 5.2)
		if qvis < 0:
			_view.visible = false
			_terret_view.visible = false
			return
		if qvis > 0:
			return
	var n_team := _fill_team()
	if n_team == 0 or not _has_driver():
		_put_away()
		return
	_hide_horses(_team_buf)
	if not _view.visible: _view.visible = true
	_fill_hands()
	var hand_l := _hands_buf[0]
	var hand_r := _hands_buf[1]
	while _clear_pool.size() < n_team:
		_clear_pool.append(HorseClear.new())
	var h0_id := _team_buf[0].get_instance_id()
	var h1_id := _team_buf[1].get_instance_id() if n_team >= 2 else 0
	var cid := cart.get_instance_id() if has_cart else 0
	var fb_dict: Dictionary = cart.front_board() if (_cart_has_board and has_cart) else {}
	var fb_valid := not fb_dict.is_empty()
	var fb_top := float(fb_dict.top) if fb_valid else 0.0
	var fb_z := float(fb_dict.z) if fb_valid else 0.0
	var cart_xf := _rigid_xf(cart.global_transform) if has_cart else Transform3D.IDENTITY
	var cart_y := cart_xf.origin.y if has_cart else 0.0
	var can_try_lift := _lift_valid and _lift_age < 3 and _lift_n_team == n_team \
		and _lift_h0 == h0_id and _lift_h1 == h1_id and _lift_has_cart == has_cart \
		and _lift_cart_id == cid and _lift_fb_valid == fb_valid \
		and _mesh.get_surface_count() > 0 \
		and (not fb_valid or (absf(fb_top - _lift_fb_top) <= 1e-4 and absf(fb_z - _lift_fb_z) <= 1e-4 and absf(cart_y - _lift_cart_y) <= 0.004))
	for ti in n_team:
		_fill_horse_clear(_team_buf[ti], _clear_pool[ti], not can_try_lift)
	var c0 := _clear_pool[0]
	var need_fallback := false
	if show_terrets:
		for ti in n_team:
			var hc := _clear_pool[ti]
			if not (hc.has_harnessed and _team_buf[ti].harnessed()):
				need_fallback = true
				break
	if need_fallback:
		can_try_lift = false

	_vcursor = 0
	_rcursor = 0
	_lines_dirty = true
	if n_team == 1:
		var h := _team_buf[0]
		var bit_l: Vector3 = c0.anchors[0]; var bit_r: Vector3 = c0.anchors[1]
		var ring_l: Vector3 = c0.anchors[2]; var ring_r: Vector3 = c0.anchors[3]
		var rl_loc: Vector3 = c0.anchors[6]; var rr_loc: Vector3 = c0.anchors[7]
		var hl_loc := c0.inv * hand_l
		var hr_loc := c0.inv * hand_r
		var epl: Array = _ends[-1]; epl[0] = bit_l; epl[1] = hand_l
		var epr: Array = _ends[1]; epr[0] = bit_r; epr[1] = hand_r
		if _terrets.size() != 2: _terrets.resize(2)
		_terrets[0] = ring_l
		_terrets[1] = ring_r
		_view.transform = c0.xf
		_strand_is_local = true
		_strand_count = 2
		var up_loc := c0.inv.basis.y * 0.89
		if can_try_lift:
			var d_cy := c0.croup_y - _lift_croup0
			var d_ry := ring_l.y - _lift_ring_wy0
			var d_crel := d_cy - d_ry
			var d_rl := rl_loc - _lift_ring[0]; var d_rr := rr_loc - _lift_ring[1]
			var d_hl := hl_loc - _lift_tgt[0]; var d_hr := hr_loc - _lift_tgt[1]
			var dy_colin := 1.05 * absf(d_crel) + 0.5 * maxf(absf(d_hl.y - d_rl.y), absf(d_hr.y - d_rr.y)) + 0.001
			if absf(d_crel) <= 0.012 and absf(d_cy) <= 0.020 \
				and d_rl.length_squared() <= 2.25e-4 and d_rr.length_squared() <= 2.25e-4 \
				and d_hl.length_squared() <= 1.6e-3 and d_hr.length_squared() <= 1.6e-3 \
				and dy_colin < _lift_mcolin:
				_lift_age += 1
				_emit_cached_long_strand(0, h, -1, bit_l, ring_l, hand_l, c0, Vector3(-0.45, 0.0, 0.0) + up_loc, true, d_crel)
				_emit_cached_long_strand(1, h, 1, bit_r, ring_r, hand_r, c0, Vector3(0.45, 0.0, 0.0) + up_loc, true, d_crel)
				_emit_bight_verts(hl_loc, hr_loc, Vector3(0.0, 0.0, -1.0))
				_commit_mesh(Vector3(0.0, 1.0, 0.5), 4.2, true)
				if _terret_view.visible: _terret_view.visible = false
				return
			if c0.has_driving_data:
				h.fill_driving_spine(c0.xf, c0)
		if fb_valid:
			_fill_board_clear_from(_board_clear, fb_dict, cart_xf, _rigid_inv(cart_xf))
		else:
			_board_clear.valid = false
		_solve_mcolin = INF
		_build_long_strand(0, h, -1, bit_l, ring_l, hand_l, c0, 1, _board_clear, Vector3(-0.45, 0.0, 0.0) + up_loc, true)
		_build_long_strand(1, h, 1, bit_r, ring_r, hand_r, c0, 1, _board_clear, Vector3(0.45, 0.0, 0.0) + up_loc, true)
		_emit_bight_verts(hl_loc, hr_loc, Vector3(0.0, 0.0, -1.0))
		_commit_mesh(Vector3(0.0, 1.0, 0.5), 4.2, true)
		_lift_valid = not need_fallback
		_lift_age = 1
		_lift_n_team = 1
		_lift_h0 = h0_id; _lift_h1 = 0
		_lift_has_cart = has_cart; _lift_cart_id = cid; _lift_cart_y = cart_y
		_lift_fb_valid = fb_valid; _lift_fb_top = fb_top; _lift_fb_z = fb_z
		_lift_croup0 = c0.croup_y; _lift_ring_wy0 = ring_l.y
		_lift_ring[0] = rl_loc; _lift_ring[1] = rr_loc
		_lift_tgt[0] = hl_loc; _lift_tgt[1] = hr_loc
		_lift_mcolin = _solve_mcolin
	else:
		var near_h := _team_buf[0]
		var off_h := _team_buf[1]
		var c1 := _clear_pool[1]
		var near_bl: Vector3 = c0.anchors[0]; var near_br: Vector3 = c0.anchors[1]
		var near_rl: Vector3 = c0.anchors[2]; var near_rr: Vector3 = c0.anchors[3]
		var off_bl: Vector3 = c1.anchors[0]; var off_br: Vector3 = c1.anchors[1]
		var off_rl: Vector3 = c1.anchors[2]; var off_rr: Vector3 = c1.anchors[3]
		var nrl_loc: Vector3 = c0.anchors[6]; var nrr_loc: Vector3 = c0.anchors[7]
		var orl_loc: Vector3 = c1.anchors[6]; var orr_loc: Vector3 = c1.anchors[7]
		var epl: Array = _ends[-1]; epl[0] = near_bl; epl[1] = hand_l
		var epr: Array = _ends[1]; epr[0] = off_br; epr[1] = hand_r
		if _terrets.size() != 4: _terrets.resize(4)
		_terrets[0] = near_rl; _terrets[1] = near_rr; _terrets[2] = off_rl; _terrets[3] = off_rr
		_view.transform = Transform3D.IDENTITY
		_strand_is_local = false
		_strand_count = 4
		var up_h := Vector3.UP * 0.89
		var lead_fwd := -c0.basis.z
		var n_bx := c0.basis.x * 0.45
		var o_bx := c1.basis.x * 0.45
		var h0_hl := c0.inv * hand_l
		var h1_hr := c1.inv * hand_r
		if can_try_lift:
			var d_cy0 := c0.croup_y - _lift_croup0
			var d_cy1 := c1.croup_y - _lift_croup1
			var d_ry0 := near_rl.y - _lift_ring_wy0
			var d_ry1 := off_rr.y - _lift_ring_wy1
			var d_crel0 := d_cy0 - d_ry0
			var d_crel1 := d_cy1 - d_ry1
			var dr0 := nrl_loc - _lift_ring[0]; var dr1 := orr_loc - _lift_ring[1]
			var dr2 := nrr_loc - _lift_ring[2]; var dr3 := orl_loc - _lift_ring[3]
			var dt0 := h0_hl - _lift_tgt[0]; var dt1 := h1_hr - _lift_tgt[1]
			var dy_colin := 1.05 * maxf(absf(d_crel0), absf(d_crel1)) + 0.5 * maxf(absf(dt0.y - dr0.y), absf(dt1.y - dr1.y)) + 0.001
			if absf(d_crel0) <= 0.012 and absf(d_crel1) <= 0.012 \
				and absf(d_cy0) <= 0.020 and absf(d_cy1) <= 0.020 \
				and dr0.length_squared() <= 2.25e-4 and dr1.length_squared() <= 2.25e-4 \
				and dr2.length_squared() <= 2.25e-4 and dr3.length_squared() <= 2.25e-4 \
				and dt0.length_squared() <= 1.6e-3 and dt1.length_squared() <= 1.6e-3 \
				and dy_colin < _lift_mcolin:
				_lift_age += 1
				_emit_cached_long_strand(0, near_h, -1, near_bl, near_rl, hand_l, c0, -n_bx + up_h, false, d_crel0)
				_emit_cached_long_strand(1, off_h, 1, off_br, off_rr, hand_r, c1, o_bx + up_h, false, d_crel1)
				var bvi_lc := _strand_vstart[0] + _lift_buckle_i[0] * 2
				var bvi_rc := _strand_vstart[1] + _lift_buckle_i[1] * 2
				var bkl_l := (_verts[bvi_lc] + _verts[bvi_lc + 1]) * 0.5
				var bkl_r := (_verts[bvi_rc] + _verts[bvi_rc + 1]) * 0.5
				_emit_cached_long_strand(2, near_h, 1, near_br, near_rr, bkl_r, c0, n_bx + up_h, false, d_crel0)
				_emit_cached_long_strand(3, off_h, -1, off_bl, off_rl, bkl_l, c1, -o_bx + up_h, false, d_crel1)
				_emit_bight_verts(hand_l, hand_r, lead_fwd)
				var cc := (c0.xf.origin + c1.xf.origin) * 0.5 + Vector3(0.0, 1.1, 0.0)
				var cr := 3.6
				if has_cart:
					cc = (cc + cart_xf.origin + Vector3(0.0, 1.0, 0.0)) * 0.5
					cr = 4.2
				_commit_mesh(cc, cr)
				if _terret_view.visible: _terret_view.visible = false
				return
			for ti in n_team:
				var hc := _clear_pool[ti]
				if hc.has_driving_data: hc.horse.fill_driving_spine(hc.xf, hc)
		if fb_valid:
			_fill_board_clear_from(_board_clear, fb_dict, cart_xf, _rigid_inv(cart_xf))
		else:
			_board_clear.valid = false
		_solve_mcolin = INF
		var fl := _build_long_strand(0, near_h, -1, near_bl, near_rl, hand_l, c0, n_team, _board_clear, -n_bx + up_h, false)
		var fr := _build_long_strand(1, off_h, 1, off_br, off_rr, hand_r, c1, n_team, _board_clear, o_bx + up_h, false)
		# Coupling reins: each inner bit passes through its own inner terret to a buckle on the opposite outer rein
		# (4/14 along the back span for horses, 6/14 for oxen with procedural front span).
		var bi_l := mini(_strand_len[0] - 2, maxi(1, (fl - 1) + (6 if c0.is_ox else 4)))
		var bi_r := mini(_strand_len[1] - 2, maxi(1, (fr - 1) + (6 if c1.is_ox else 4)))
		var bvi_l := _strand_vstart[0] + bi_l * 2
		var bvi_r := _strand_vstart[1] + bi_r * 2
		var buckle_l := (_verts[bvi_l] + _verts[bvi_l + 1]) * 0.5
		var buckle_r := (_verts[bvi_r] + _verts[bvi_r + 1]) * 0.5
		_build_long_strand(2, near_h, 1, near_br, near_rr, buckle_r, c0, n_team, _board_clear, n_bx + up_h, false)
		_build_long_strand(3, off_h, -1, off_bl, off_rl, buckle_l, c1, n_team, _board_clear, -o_bx + up_h, false)
		_emit_bight_verts(hand_l, hand_r, lead_fwd)
		var center := (c0.xf.origin + c1.xf.origin) * 0.5 + Vector3(0.0, 1.1, 0.0)
		var radius := 3.6
		if has_cart:
			center = (center + cart_xf.origin + Vector3(0.0, 1.0, 0.0)) * 0.5
			radius = 4.2
		_commit_mesh(center, radius)
		_lift_valid = not need_fallback
		_lift_age = 1
		_lift_n_team = 2
		_lift_h0 = h0_id; _lift_h1 = h1_id
		_lift_has_cart = has_cart; _lift_cart_id = cid; _lift_cart_y = cart_y
		_lift_fb_valid = fb_valid; _lift_fb_top = fb_top; _lift_fb_z = fb_z
		_lift_croup0 = c0.croup_y; _lift_croup1 = c1.croup_y
		_lift_ring_wy0 = near_rl.y; _lift_ring_wy1 = off_rr.y
		_lift_ring[0] = nrl_loc; _lift_ring[1] = orr_loc
		_lift_ring[2] = nrr_loc; _lift_ring[3] = orl_loc
		_lift_tgt[0] = h0_hl; _lift_tgt[1] = h1_hr
		_lift_buckle_i[0] = bi_l; _lift_buckle_i[1] = bi_r
		_lift_mcolin = _solve_mcolin
	if _terret_view.visible and not need_fallback:
		_terret_view.visible = false
	if need_fallback and not _terrets.is_empty():
		_terret_mesh.clear_surfaces()
		_has_terret_mesh = true
		_terret_view.visible = true
		_terret_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for idx in _terrets.size():
			var ti := 0 if n_team == 1 else (idx >> 1)
			var hc := _clear_pool[ti]
			if not (hc.has_harnessed and _team_buf[ti].harnessed()):
				_emit_terret(_terrets[idx], hc.basis)
		_terret_mesh.surface_end()


## Emits the exact live front span (bit -> terret, clearing neck) into `_verts` and stores span
## cursor metadata in `_f_*` fields with zero heap allocation.
func _emit_front_verts(slot: int, h: Node3D, s: int, a: Vector3, ring: Vector3, target: Vector3, own_clear: HorseClear, hint: Vector3, emit_local: bool) -> void:
	var withers := own_clear.withers
	var sf := float(s)
	var h_xf := own_clear.xf
	var h_inv := own_clear.inv
	var neck: Array[Vector3] = own_clear.neck
	var neck_n := neck.size()
	var neck_loc := own_clear.neck_is_local
	var nr0 := own_clear.nr0; var nr1 := own_clear.nr1; var nr2 := own_clear.nr2
	var nr0_sq := own_clear.nr0_sq; var nr1_sq := own_clear.nr1_sq; var nr2_sq := own_clear.nr2_sq
	var front_n := own_clear.front_n
	var use_fast_front := own_clear.has_driving_data and front_n >= 3
	var use_fallback_line := false
	if not use_fast_front and not own_clear.has_driving_data and own_clear.has_rein_line:
		var got: PackedVector3Array = h.rein_line(s)
		front_n = got.size()
		if front_n >= 3:
			use_fallback_line = true
			_model_line_buf = got
	var f_count := front_n if (use_fast_front or use_fallback_line) else (FRONT_SEGMENTS + 1)
	var total_n := f_count + BACK_SEGMENTS
	var vi := _reserve_ribbon(total_n)
	_strand_vstart[slot] = vi
	_strand_len[slot] = total_n
	var la: Vector3 = own_clear.anchors[4 if s < 0 else 5]
	var own_loc_a: Vector3 = own_clear.anchors[6 if s < 0 else 7]
	var own_loc_b := h_inv * target
	var off := _ribbon_offset(own_loc_b - la, hint) if emit_local else _ribbon_offset(target - a, hint)
	var up_loc := h_inv.basis.y
	var flat_up := absf(up_loc.x) < 1e-4 and absf(up_loc.z) < 1e-4
	if use_fast_front:
		var neck_push_loc := Vector3(sf * 0.7826238, 0.6224950, 0.0)
		var loc_line: Array[Vector3] = own_clear.front_loc_l if s < 0 else own_clear.front_loc_r
		var lf: Dictionary = own_clear.drive_sides[0 if s < 0 else 1]
		var m := front_n - 1
		var om2: PackedFloat32Array = lf.om2
		var t2: PackedFloat32Array = lf.t2
		var sinp: PackedFloat32Array = lf.sinp
		var to_bit := la - loc_line[0]
		var to_ring := own_loc_a - loc_line[m]
		var clear_x := sf * CLEAR * 1.9 * withers
		var n0 := neck[0]; var n1 := neck[1]; var n2 := neck[2]
		if emit_local:
			_verts[vi] = la - off; _verts[vi + 1] = la + off
			vi += 2
			for i in range(1, m):
				var lp := loc_line[i] + to_bit * om2[i] + to_ring * t2[i]
				lp.x += clear_x * sinp[i]
				var d2 := lp.distance_squared_to(n0)
				if d2 < nr0_sq: lp += neck_push_loc * (nr0 - sqrt(d2) + 0.02)
				d2 = lp.distance_squared_to(n1)
				if d2 < nr1_sq: lp += neck_push_loc * (nr1 - sqrt(d2) + 0.02)
				d2 = lp.distance_squared_to(n2)
				if d2 < nr2_sq: lp += neck_push_loc * (nr2 - sqrt(d2) + 0.02)
				_verts[vi] = lp - off; _verts[vi + 1] = lp + off
				vi += 2
			_verts[vi] = own_loc_a - off; _verts[vi + 1] = own_loc_a + off
			vi += 2
		else:
			_verts[vi] = a - off; _verts[vi + 1] = a + off
			vi += 2
			for i in range(1, m):
				var lp := loc_line[i] + to_bit * om2[i] + to_ring * t2[i]
				lp.x += clear_x * sinp[i]
				var d2 := lp.distance_squared_to(n0)
				if d2 < nr0_sq: lp += neck_push_loc * (nr0 - sqrt(d2) + 0.02)
				d2 = lp.distance_squared_to(n1)
				if d2 < nr1_sq: lp += neck_push_loc * (nr1 - sqrt(d2) + 0.02)
				d2 = lp.distance_squared_to(n2)
				if d2 < nr2_sq: lp += neck_push_loc * (nr2 - sqrt(d2) + 0.02)
				var p := h_xf * lp
				_verts[vi] = p - off; _verts[vi + 1] = p + off
				vi += 2
			_verts[vi] = ring - off; _verts[vi + 1] = ring + off
			vi += 2
	elif use_fallback_line:
		var out_dir := own_clear.basis.x * sf
		var neck_push := (out_dir * 0.78 + Vector3.UP * 0.62).normalized()
		var m := front_n - 1
		var tab := _line_tab(m)
		var om2: PackedFloat32Array = tab.om2
		var t2: PackedFloat32Array = tab.t2
		var sinp: PackedFloat32Array = tab.sinp
		var to_bit := a - _model_line_buf[0]
		var to_ring := ring - _model_line_buf[m]
		var out_clear := out_dir * (CLEAR * 1.9 * withers)
		var p0v := la if emit_local else a
		var pmv := own_loc_a if emit_local else ring
		_verts[vi] = p0v - off; _verts[vi + 1] = p0v + off
		vi += 2
		for i in range(1, m):
			var p := _model_line_buf[i] + to_bit * om2[i] + to_ring * t2[i] + out_clear * sinp[i]
			if neck_n == 3:
				var d2 := p.distance_squared_to(neck[0])
				if d2 < nr0_sq: p += neck_push * (nr0 - sqrt(d2) + 0.02)
				d2 = p.distance_squared_to(neck[1])
				if d2 < nr1_sq: p += neck_push * (nr1 - sqrt(d2) + 0.02)
				d2 = p.distance_squared_to(neck[2])
				if d2 < nr2_sq: p += neck_push * (nr2 - sqrt(d2) + 0.02)
			if emit_local: p = h_inv * p
			_verts[vi] = p - off; _verts[vi + 1] = p + off
			vi += 2
		_verts[vi] = pmv - off; _verts[vi + 1] = pmv + off
		vi += 2
	else:
		var f_dist := a.distance_to(ring)
		var f_sag := clampf(f_dist * 0.035, 0.008, 0.045)
		var bow := maxf(0.055 * withers, own_clear.half_w * 0.32)
		var up_lift := 0.04 * withers
		if emit_local and neck_loc:
			var neck_push_loc := Vector3(sf * 0.7826238, 0.6224950, 0.0)
			var ab_loc := own_loc_a - la
			var bow_x := sf * bow
			_verts[vi] = la - off; _verts[vi + 1] = la + off
			vi += 2
			if neck_n == 3 and flat_up:
				var n0 := neck[0]; var n1 := neck[1]; var n2 := neck[2]
				for i in range(1, FRONT_SEGMENTS):
					var arch := _front_sin[i]
					var lp := la + ab_loc * _front_t[i]
					lp.x += bow_x * arch
					lp.y += up_lift * arch - f_sag * _front_arch[i]
					var d2 := lp.distance_squared_to(n0)
					if d2 < nr0_sq: lp += neck_push_loc * (nr0 - sqrt(d2) + 0.02)
					d2 = lp.distance_squared_to(n1)
					if d2 < nr1_sq: lp += neck_push_loc * (nr1 - sqrt(d2) + 0.02)
					d2 = lp.distance_squared_to(n2)
					if d2 < nr2_sq: lp += neck_push_loc * (nr2 - sqrt(d2) + 0.02)
					_verts[vi] = lp - off; _verts[vi + 1] = lp + off
					vi += 2
			elif neck_n == 3:
				var n0 := neck[0]; var n1 := neck[1]; var n2 := neck[2]
				for i in range(1, FRONT_SEGMENTS):
					var arch := _front_sin[i]
					var lp := la + ab_loc * _front_t[i] + up_loc * (up_lift * arch - f_sag * _front_arch[i])
					lp.x += bow_x * arch
					var d2 := lp.distance_squared_to(n0)
					if d2 < nr0_sq: lp += neck_push_loc * (nr0 - sqrt(d2) + 0.02)
					d2 = lp.distance_squared_to(n1)
					if d2 < nr1_sq: lp += neck_push_loc * (nr1 - sqrt(d2) + 0.02)
					d2 = lp.distance_squared_to(n2)
					if d2 < nr2_sq: lp += neck_push_loc * (nr2 - sqrt(d2) + 0.02)
					_verts[vi] = lp - off; _verts[vi + 1] = lp + off
					vi += 2
			else:
				for i in range(1, FRONT_SEGMENTS):
					var arch := _front_sin[i]
					var lp := la + ab_loc * _front_t[i]
					lp.x += bow_x * arch
					var dy_f := up_lift * arch - f_sag * _front_arch[i]
					if flat_up: lp.y += dy_f
					else: lp += up_loc * dy_f
					_verts[vi] = lp - off; _verts[vi + 1] = lp + off
					vi += 2
			_verts[vi] = own_loc_a - off; _verts[vi + 1] = own_loc_a + off
			vi += 2
		else:
			var out_dir := own_clear.basis.x * sf
			var neck_push := (out_dir * 0.78 + Vector3.UP * 0.62).normalized()
			var ab := ring - a
			var out_bow := out_dir * bow
			var p0v := la if emit_local else a
			var pmv := own_loc_a if emit_local else ring
			_verts[vi] = p0v - off; _verts[vi + 1] = p0v + off
			vi += 2
			for i in range(1, FRONT_SEGMENTS):
				var arch := _front_sin[i]
				var p := a + ab * _front_t[i] + out_bow * arch
				p.y += up_lift * arch - f_sag * _front_arch[i]
				if neck_n == 3:
					var np := (h_inv * p) if neck_loc else p
					var d2 := np.distance_squared_to(neck[0])
					if d2 < nr0_sq: p += neck_push * (nr0 - sqrt(d2) + 0.02); np = (h_inv * p) if neck_loc else p
					d2 = np.distance_squared_to(neck[1])
					if d2 < nr1_sq: p += neck_push * (nr1 - sqrt(d2) + 0.02); np = (h_inv * p) if neck_loc else p
					d2 = np.distance_squared_to(neck[2])
					if d2 < nr2_sq: p += neck_push * (nr2 - sqrt(d2) + 0.02)
				if emit_local: p = h_inv * p
				_verts[vi] = p - off; _verts[vi + 1] = p + off
				vi += 2
			_verts[vi] = pmv - off; _verts[vi + 1] = pmv + off
			vi += 2
	_f_count = f_count
	_f_vi = vi
	_f_off = off
	_f_loc_a = own_loc_a
	_f_loc_b = own_loc_b
	_f_up_loc = up_loc
	_f_flat_up = flat_up


## Fast cached driving strand: runs exact live front span + live sagging back chord with the
## previously solved obstacle lift and croup-bob sensitivity.
func _emit_cached_long_strand(slot: int, h: Node3D, s: int, a: Vector3, ring: Vector3, target: Vector3, own_clear: HorseClear, hint: Vector3, emit_local: bool, d_crel: float) -> void:
	_emit_front_verts(slot, h, s, a, ring, target, own_clear, hint, emit_local)
	var vi := _f_vi
	var off := _f_off
	var b_dist := ring.distance_to(target)
	var b_rest := maxf(b_dist, b_dist * long_slack)
	var sag := clampf(sqrt(maxf(0.0, b_rest - b_dist) * 0.14), 0.04, 0.16)
	var inv_bs := 1.0 / float(BACK_SEGMENTS)
	var base := _f_loc_a if emit_local else ring
	var step := (_f_loc_b - _f_loc_a) * inv_bs if emit_local else (target - ring) * inv_bs
	var ly: Array[float] = _lift_y[slot]
	var lwc: Array[float] = _lift_wc[slot]
	if not emit_local or _f_flat_up:
		for i in range(1, BACK_SEGMENTS):
			base += step
			var p := Vector3(base.x, base.y - sag * _back_arch[i] + ly[i] + d_crel * lwc[i], base.z)
			_verts[vi] = p - off; _verts[vi + 1] = p + off
			vi += 2
	else:
		var up_loc := _f_up_loc
		for i in range(1, BACK_SEGMENTS):
			base += step
			var p := base + up_loc * (-sag * _back_arch[i] + ly[i] + d_crel * lwc[i])
			_verts[vi] = p - off; _verts[vi + 1] = p + off
			vi += 2
	base += step
	_verts[vi] = base - off; _verts[vi + 1] = base + off


## One driving rein: bit -> harness terret (clearing neck) -> target (driver palm or coupling buckle),
## sagging naturally while staying strictly clear of every horse's body and the cart's front board.
func _build_long_strand(slot: int, h: Node3D, s: int, a: Vector3, ring: Vector3, target: Vector3, own_clear: HorseClear, n_team: int, fb: BoardClear, hint: Vector3, emit_local := false) -> int:
	# 1) Front span: bit -> terret ring, routing outside the neck and cheek.
	_emit_front_verts(slot, h, s, a, ring, target, own_clear, hint, emit_local)
	var f_count := _f_count
	var vi := _f_vi
	var off := _f_off
	var own_loc_a := _f_loc_a
	var own_loc_b := _f_loc_b
	var up_loc := _f_up_loc
	var flat_up := _f_flat_up
	var h_xf := own_clear.xf

	# 2) Back span: terret ring -> target (palm or coupling buckle), one smooth sagging curve
	# lifted only where the horse's real dorsal profile or the cart's front board is in the way.
	var b_dist := ring.distance_to(target)
	var b_rest := maxf(b_dist, b_dist * long_slack)
	var sag := clampf(sqrt(maxf(0.0, b_rest - b_dist) * 0.14), 0.04, 0.16)
	var inv_bs := 1.0 / float(BACK_SEGMENTS)
	var step := (own_loc_b - own_loc_a) * inv_bs if emit_local else (target - ring) * inv_bs
	var start_b := own_loc_a if emit_local else ring
	var dy := target.y - ring.y
	var free_y: Array[float] = _free_y
	var ceil_y: Array[float] = _ceil_y
	var ceil_src: Array[int] = _ceil_src
	free_y[0] = ring.y
	ceil_y[0] = -INF
	ceil_src[0] = 0
	free_y[BACK_SEGMENTS] = target.y
	ceil_y[BACK_SEGMENTS] = -INF
	ceil_src[BACK_SEGMENTS] = 0
	for i in range(1, BACK_SEGMENTS):
		free_y[i] = ring.y + dy * _back_t[i] - sag * _back_arch[i]
		ceil_y[i] = -INF
		ceil_src[i] = 0

	var hits := false
	var first_ceil := BACK_SEGMENTS
	var last_ceil := 0
	var first_hit := BACK_SEGMENTS
	var last_hit := 0

	# Evaluate horse body ceilings by transforming endpoints once and bounding active segment indices.
	for ti in n_team:
		var hc := _clear_pool[ti]
		var loc_a := own_loc_a if hc == own_clear else (hc.inv * ring)
		var loc_b := own_loc_b if hc == own_clear else (hc.inv * target)
		var ldx := loc_b.x - loc_a.x
		var ldz := loc_b.z - loc_a.z
		var iy_x := hc.inv.basis.y.x
		var iy_z := hc.inv.basis.y.z
		var sx_pad := absf(iy_x) * sag
		var sz_pad := absf(iy_z) * sag
		var min_lx := minf(loc_a.x, loc_b.x) - sx_pad
		var max_lx := maxf(loc_a.x, loc_b.x) + sx_pad
		var min_lz := minf(loc_a.z, loc_b.z) - sz_pad
		var max_lz := maxf(loc_a.z, loc_b.z) + sz_pad
		var pn := hc.prof_n
		if pn >= 2:
			var pz: Array[float] = hc.prof_z
			var z_min := pz[0] - 0.04
			var z_max := pz[pn - 1] + 0.08
			if max_lz < z_min or min_lz > z_max or max_lx < hc.prof_min_x or min_lx > hc.prof_max_x:
				continue
			var i_lo := 1
			var i_hi := BACK_SEGMENTS - 1
			if absf(ldz) > 1e-4:
				var t0 := (z_min - sz_pad - loc_a.z) / ldz
				var t1 := (z_max + sz_pad - loc_a.z) / ldz
				i_lo = maxi(1, int(floor(minf(t0, t1) * float(BACK_SEGMENTS))))
				i_hi = mini(BACK_SEGMENTS - 1, int(ceil(maxf(t0, t1) * float(BACK_SEGMENTS))))
				if i_lo > i_hi: continue
			var px: Array[float] = hc.prof_x
			var py: Array[float] = hc.prof_y
			var phw: Array[float] = hc.prof_hw
			var inv_sp: Array[float] = hc.prof_inv_span
			var dpx: Array[float] = hc.prof_dpx
			var dpy: Array[float] = hc.prof_dpy
			var dhw: Array[float] = hc.prof_dhw
			var drop_k := 0.022 * hc.withers
			var flat_inv := sz_pad < 1e-4 and sx_pad < 1e-4
			var mono := ldz >= 0.0 and sz_pad < 0.02
			var idx := 0
			var ldx_s := ldx * inv_bs
			var ldz_s := ldz * inv_bs
			var lx_cur := loc_a.x + ldx_s * float(i_lo - 1)
			var lz_cur := loc_a.z + ldz_s * float(i_lo - 1)
			for i in range(i_lo, i_hi + 1):
				var lx: float
				var lz: float
				if flat_inv:
					lx_cur += ldx_s; lz_cur += ldz_s
					lx = lx_cur; lz = lz_cur
				else:
					var t := _back_t[i]
					var drop := sag * _back_arch[i]
					lz = loc_a.z + ldz * t - iy_z * drop
					lx = loc_a.x + ldx * t - iy_x * drop
				if lz < z_min or lz > z_max: continue
				if not mono: idx = 0
				while idx < pn - 2 and pz[idx + 1] < lz:
					idx += 1
				var u := clampf((lz - pz[idx]) * inv_sp[idx], 0.0, 1.0)
				var spine_x := px[idx] + dpx[idx] * u
				var hw := phw[idx] + dhw[idx] * u
				var lat := absf(lx - spine_x)
				if lat > hw + 0.055: continue
				var top_y := py[idx] + dpy[idx] * u
				var frac := clampf((lat / maxf(hw, 0.06) - 0.50) * 2.0, 0.0, 1.0)
				var req := top_y - frac * frac * drop_k + 0.032
				if req > ceil_y[i]:
					ceil_y[i] = req
					ceil_src[i] = 1
					if i < first_ceil: first_ceil = i
					if i > last_ceil: last_ceil = i
					if req > free_y[i]:
						hits = true
						if i < first_hit: first_hit = i
						if i > last_hit: last_hit = i
		else:
			var hw_lim := hc.half_w + 0.045
			if max_lz < hc.nose or min_lz > hc.rump + 0.06 or max_lx < -hw_lim or min_lx > hw_lim:
				continue
			var fb_y := hc.fallback_y
			for i in range(1, BACK_SEGMENTS):
				var t := _back_t[i]
				var drop := sag * _back_arch[i]
				var lz := loc_a.z + ldz * t - iy_z * drop
				if lz < hc.nose or lz > hc.rump + 0.06: continue
				var lx := loc_a.x + ldx * t - iy_x * drop
				if absf(lx) > hw_lim: continue
				if fb_y > ceil_y[i]:
					ceil_y[i] = fb_y
					ceil_src[i] = 1
					if i < first_ceil: first_ceil = i
					if i > last_ceil: last_ceil = i
					if fb_y > free_y[i]:
						hits = true
						if i < first_hit: first_hit = i
						if i > last_hit: last_hit = i

	# Evaluate cart front-board ceiling only over the ~2-3 indices near the board plane.
	if fb.valid:
		var ba := fb.inv * ring
		var bb := fb.inv * target
		var bdx := bb.x - ba.x
		var bdz := bb.z - ba.z
		var biy_x := fb.inv.basis.y.x
		var biy_z := fb.inv.basis.y.z
		var b_pad := absf(biy_z) * sag + 0.14
		var bz := fb.z
		if maxf(ba.z, bb.z) + b_pad >= bz and minf(ba.z, bb.z) - b_pad <= bz:
			var i_lo := 1
			var i_hi := BACK_SEGMENTS - 1
			if absf(bdz) > 1e-4:
				var t0 := (bz - b_pad - ba.z) / bdz
				var t1 := (bz + b_pad - ba.z) / bdz
				i_lo = maxi(1, int(floor(minf(t0, t1) * float(BACK_SEGMENTS))))
				i_hi = mini(BACK_SEGMENTS - 1, int(ceil(maxf(t0, t1) * float(BACK_SEGMENTS))))
			var hx := fb.half_x
			var ty0 := fb.top_y0
			var tyx := fb.top_yx
			for i in range(i_lo, i_hi + 1):
				var t := _back_t[i]
				var drop := sag * _back_arch[i]
				var lz := ba.z + bdz * t - biy_z * drop
				if absf(lz - bz) > 0.14: continue
				var lx := ba.x + bdx * t - biy_x * drop
				if absf(lx) > hx: continue
				var req := ty0 + tyx * lx
				if req > ceil_y[i]:
					ceil_y[i] = req
					ceil_src[i] = 2
					if i < first_ceil: first_ceil = i
					if i > last_ceil: last_ceil = i
					if req > free_y[i]:
						hits = true
						if i < first_hit: first_hit = i
						if i > last_hit: last_hit = i

	var ly: Array[float] = _lift_y[slot]
	var lwc: Array[float] = _lift_wc[slot]
	if not hits:
		for i in range(1, BACK_SEGMENTS):
			ly[i] = 0.0
			lwc[i] = 0.0
			if ceil_y[i] > -INF:
				_solve_mcolin = minf(_solve_mcolin, free_y[i] - ceil_y[i])
		var base := start_b
		if not emit_local or flat_up:
			for i in range(1, BACK_SEGMENTS + 1):
				base += step
				var p := Vector3(base.x, base.y - sag * _back_arch[i], base.z)
				_verts[vi] = p - off; _verts[vi + 1] = p + off
				vi += 2
		else:
			for i in range(1, BACK_SEGMENTS + 1):
				base += step
				var p := base + up_loc * (-sag * _back_arch[i])
				_verts[vi] = p - off; _verts[vi + 1] = p + off
				vi += 2
		return f_count

	# Upper convex hull of endpoints + violated obstacle ceilings in (i, y) space.
	var hull_i: Array[int] = _hull_i
	var hull_y: Array[float] = _hull_y
	hull_i[0] = 0
	hull_y[0] = ring.y
	var h_len := 1
	for i in range(first_hit, last_hit + 1):
		var yi := ceil_y[i]
		if yi <= free_y[i]: continue
		while h_len >= 2:
			var ha := hull_i[h_len - 2]
			var hb := hull_i[h_len - 1]
			var ya := hull_y[h_len - 2]
			var yb := hull_y[h_len - 1]
			if (yb - ya) * float(i - hb) <= (yi - yb) * float(hb - ha):
				h_len -= 1
			else:
				break
		hull_i[h_len] = i
		hull_y[h_len] = yi
		h_len += 1
	while h_len >= 2:
		var ha := hull_i[h_len - 2]
		var hb := hull_i[h_len - 1]
		var ya := hull_y[h_len - 2]
		var yb := hull_y[h_len - 1]
		if (yb - ya) * float(BACK_SEGMENTS - hb) <= (target.y - yb) * float(hb - ha):
			h_len -= 1
		else:
			break
	hull_i[h_len] = BACK_SEGMENTS
	hull_y[h_len] = target.y
	h_len += 1

	for k in range(1, h_len - 1):
		var ha := hull_i[k - 1]
		var hb := hull_i[k + 1]
		if hb - ha >= 5:
			var ch := lerpf(hull_y[k - 1], hull_y[k + 1], float(hull_i[k] - ha) / float(hb - ha))
			_solve_mcolin = minf(_solve_mcolin, hull_y[k] - ch)

	# Fill each sub-span between consecutive hull vertices with bounded natural sag and exact
	# first-order croup-bob sensitivity `lwc` (including clamped sub-span sag amplification).
	var src: Array[float] = _ys
	var dst: Array[float] = _prev_y
	lwc[0] = 0.0; lwc[BACK_SEGMENTS] = 0.0
	for seg in h_len - 1:
		var ia := hull_i[seg]
		var ib := hull_i[seg + 1]
		var ya := hull_y[seg]
		var yb := hull_y[seg + 1]
		src[ia] = ya
		src[ib] = yb
		var wca := minf(1.0, float(ia) * 0.25) if ceil_src[ia] == 1 else 0.0
		var wcb := minf(1.0, float(ib) * 0.25) if ceil_src[ib] == 1 else 0.0
		lwc[ia] = wca; lwc[ib] = wcb
		var span_i := ib - ia
		if span_i <= 1: continue
		var span_frac := float(span_i) * inv_bs
		var max_sub_sag := sag * span_frac * span_frac
		var sub_sag := max_sub_sag
		var inv_span := 1.0 / float(span_i)
		var dy_s := yb - ya
		var clamp_j := -1
		var clamp_arch := 1.0
		var clamp_u := 0.0
		if ib > first_ceil and ia < last_ceil:
			for j in range(maxi(ia + 1, first_ceil), mini(ib, last_ceil + 1)):
				var cy := ceil_y[j]
				if cy > -INF:
					var u := float(j - ia) * inv_span
					var chord := ya + dy_s * u
					if span_i >= 5 and cy > free_y[j]:
						_solve_mcolin = minf(_solve_mcolin, chord - cy)
					var arch_u := maxf(4.0 * u * (1.0 - u), 0.01)
					var cand := maxf(0.0, (chord - cy) / arch_u)
					if cand < sub_sag:
						sub_sag = cand
						clamp_j = j
						clamp_arch = arch_u
						clamp_u = u
						if sub_sag <= 0.0: break
		var clamp_gain := 0.0
		if clamp_j >= 0 and ceil_src[clamp_j] == 1 and sub_sag > 1e-6:
			var wc_j := minf(1.0, float(clamp_j) * 0.25)
			clamp_gain = clampf((wc_j - lerpf(wca, wcb, clamp_u)) / clamp_arch, -3.5, 3.5)
		if sub_sag <= 1e-6:
			var dy_step := dy_s * inv_span
			var y_cur := ya
			for j in range(ia + 1, ib):
				y_cur += dy_step
				src[j] = y_cur
				lwc[j] = lerpf(wca, wcb, float(j - ia) * inv_span)
		else:
			for j in range(ia + 1, ib):
				var u := float(j - ia) * inv_span
				var arch_u := 4.0 * u * (1.0 - u)
				src[j] = ya + dy_s * u - sub_sag * arch_u
				lwc[j] = lerpf(wca, wcb, u) + clamp_gain * arch_u

	# Four exact [1,2,1]/4 passes round the corners (3 passes + 4th fused into vertex emission),
	# using typed Array[float] (zero COW), scalar sliding window, and skipping ceiling checks outside c_lo..c_hi.
	var c_lo := maxi(1, first_ceil - 1)
	var c_hi := mini(BACK_SEGMENTS - 1, last_ceil + 1)
	for _pass in 3:
		var s0 := src[0]
		var s1 := src[1]
		dst[0] = s0
		dst[BACK_SEGMENTS] = src[BACK_SEGMENTS]
		for i in range(1, c_lo):
			var s2 := src[i + 1]
			dst[i] = 0.25 * (s0 + s2) + 0.5 * s1
			s0 = s1; s1 = s2
		for i in range(c_lo, c_hi + 1):
			var s2 := src[i + 1]
			var avg := 0.25 * (s0 + s2) + 0.5 * s1
			var cy := ceil_y[i]
			if cy > -INF:
				dst[i] = maxf(cy, avg)
			else:
				dst[i] = maxf(s1, avg) if (ceil_y[i - 1] > -INF or ceil_y[i + 1] > -INF) else avg
			s0 = s1; s1 = s2
		for i in range(c_hi + 1, BACK_SEGMENTS):
			var s2 := src[i + 1]
			dst[i] = 0.25 * (s0 + s2) + 0.5 * s1
			s0 = s1; s1 = s2
		var tmp := src
		src = dst
		dst = tmp
	var base := start_b
	var oy_shift := h_xf.origin.y if emit_local else 0.0
	var s0 := src[0]
	var s1 := src[1]
	if not emit_local or flat_up:
		for i in range(1, c_lo):
			base += step
			var s2 := src[i + 1]
			var yv := 0.25 * (s0 + s2) + 0.5 * s1
			s0 = s1; s1 = s2
			ly[i] = yv - free_y[i]
			var p := Vector3(base.x, yv - oy_shift, base.z)
			_verts[vi] = p - off; _verts[vi + 1] = p + off
			vi += 2
		for i in range(c_lo, c_hi + 1):
			base += step
			var s2 := src[i + 1]
			var yv := 0.25 * (s0 + s2) + 0.5 * s1
			var cy := ceil_y[i]
			if cy > -INF:
				yv = maxf(cy, yv)
			elif ceil_y[i - 1] > -INF or ceil_y[i + 1] > -INF:
				yv = maxf(s1, yv)
			s0 = s1; s1 = s2
			ly[i] = yv - free_y[i]
			var p := Vector3(base.x, yv - oy_shift, base.z)
			_verts[vi] = p - off; _verts[vi + 1] = p + off
			vi += 2
		for i in range(c_hi + 1, BACK_SEGMENTS):
			base += step
			var s2 := src[i + 1]
			var yv := 0.25 * (s0 + s2) + 0.5 * s1
			s0 = s1; s1 = s2
			ly[i] = yv - free_y[i]
			var p := Vector3(base.x, yv - oy_shift, base.z)
			_verts[vi] = p - off; _verts[vi + 1] = p + off
			vi += 2
		base += step
		_verts[vi] = base - off; _verts[vi + 1] = base + off
	else:
		for i in range(1, BACK_SEGMENTS):
			base += step
			var s2 := src[i + 1]
			var yv := 0.25 * (s0 + s2) + 0.5 * s1
			if i >= c_lo and i <= c_hi:
				var cy := ceil_y[i]
				if cy > -INF:
					yv = maxf(cy, yv)
				elif ceil_y[i - 1] > -INF or ceil_y[i + 1] > -INF:
					yv = maxf(s1, yv)
			s0 = s1; s1 = s2
			var lift := yv - free_y[i]
			ly[i] = lift
			var p := base + up_loc * (-sag * _back_arch[i] + lift)
			_verts[vi] = p - off; _verts[vi + 1] = p + off
			vi += 2
		base += step
		_verts[vi] = base - off; _verts[vi + 1] = base + off
	return f_count


func _fill_horse_clear(h: Node3D, hc: HorseClear, need_spine := true) -> void:
	if hc.horse != h:
		hc.horse = h
		hc.has_driving_data = h.has_method("fill_driving_data")
		hc.has_rein_line = hc.has_driving_data or h.has_method("rein_line")
		hc.has_terret = h.has_method("terret")
		hc.has_harnessed = h.has_method("harnessed")
		hc.has_body_clear = h.has_method("body_clearance")
		hc.is_ox = h.get("kind") == "ox"
		hc.neck_is_local = hc.has_driving_data
		hc.withers = float(h.size.get("withers", 1.3))
		hc.half_w = float(h.size.get("width", 0.56)) * 0.5
		hc.nose = float(h.size.get("nose", -1.0))
		hc.rump = float(h.size.get("rump", 0.95))
		hc.neck_r = (0.21 if hc.is_ox else 0.145) * hc.withers
		hc.nr0 = hc.neck_r * 1.15
		hc.nr1 = hc.neck_r * 0.985
		hc.nr2 = hc.neck_r * 0.82
		hc.nr0_sq = hc.nr0 * hc.nr0
		hc.nr1_sq = hc.nr1 * hc.nr1
		hc.nr2_sq = hc.nr2 * hc.nr2
		hc.last_pose_rev = -1
		hc.prof_n = 0
		hc.front_n = 0
		hc.front_age = 99
		hc.front_head_pos = Vector3.INF
	var xf := _rigid_xf(h.global_transform)
	hc.xf = xf
	hc.basis = xf.basis
	hc.inv = _rigid_inv(xf)
	hc.fallback_y = xf.origin.y + maxf(float(h.size.get("height", 1.2)), hc.withers) + 0.04
	if hc.has_driving_data:
		h.fill_driving_data(xf, hc, need_spine)
		return
	hc.anchors[0] = h.bit(-1)
	hc.anchors[1] = h.bit(1)
	if hc.has_terret:
		hc.anchors[2] = h.terret(-1)
		hc.anchors[3] = h.terret(1)
	else:
		var off_x := hc.basis.x * (0.06 * hc.withers)
		var off_y := Vector3.UP * (0.06 * hc.withers)
		hc.anchors[2] = h.rein(-1) - off_x + off_y
		hc.anchors[3] = h.rein(1) + off_x + off_y
	hc.anchors[4] = hc.inv * (hc.anchors[0] as Vector3)
	hc.anchors[5] = hc.inv * (hc.anchors[1] as Vector3)
	hc.anchors[6] = hc.inv * (hc.anchors[2] as Vector3)
	hc.anchors[7] = hc.inv * (hc.anchors[3] as Vector3)
	if hc.has_body_clear:
		var info: Dictionary = h.body_clearance()
		hc.withers = float(info.withers)
		var nk: Array = info.neck
		if hc.neck.size() != nk.size(): hc.neck.resize(nk.size())
		for i in nk.size(): hc.neck[i] = nk[i]
		if info.has("profile"):
			var prof: Array = info.profile
			var pn := prof.size()
			hc.prof_n = pn
			if hc.prof_x.size() != pn:
				hc.prof_x.resize(pn); hc.prof_z.resize(pn); hc.prof_y.resize(pn); hc.prof_hw.resize(pn)
				var sm := maxi(pn - 1, 1)
				hc.prof_inv_span.resize(sm); hc.prof_dpx.resize(sm); hc.prof_dpy.resize(sm); hc.prof_dhw.resize(sm)
			var mn := INF
			var mx := -INF
			for i in pn:
				var row: Dictionary = prof[i]
				var at_w: Vector3 = row.at
				var loc := hc.inv * at_w
				hc.prof_x[i] = loc.x; hc.prof_z[i] = loc.z; hc.prof_y[i] = at_w.y
				var hw := float(row.hw)
				hc.prof_hw[i] = hw
				var pad := hw + 0.055
				mn = minf(mn, loc.x - pad)
				mx = maxf(mx, loc.x + pad)
			for i in pn - 1:
				hc.prof_inv_span[i] = 1.0 / maxf(float(hc.prof_z[i + 1]) - float(hc.prof_z[i]), 1e-4)
				hc.prof_dpx[i] = float(hc.prof_x[i + 1]) - float(hc.prof_x[i])
				hc.prof_dpy[i] = float(hc.prof_y[i + 1]) - float(hc.prof_y[i])
				hc.prof_dhw[i] = float(hc.prof_hw[i + 1]) - float(hc.prof_hw[i])
			hc.prof_min_x = mn
			hc.prof_max_x = mx
		else:
			hc.prof_n = 0
	else:
		hc.prof_n = 0
		if not hc.neck.is_empty(): hc.neck.resize(0)


func _fill_board_clear_from(bc: BoardClear, fb: Dictionary, xf: Transform3D, inv: Transform3D) -> void:
	if fb.is_empty() or not is_instance_valid(cart):
		bc.valid = false
		return
	var bz := float(fb.z)
	var ty := float(fb.top) + 0.032
	bc.valid = true
	bc.inv = inv
	bc.z = bz
	bc.half_x = float(fb.half_x) + 0.06
	bc.top_y0 = xf.origin.y + xf.basis.y.y * ty + xf.basis.z.y * bz
	bc.top_yx = xf.basis.x.y


func _fill_hands() -> void:
	if not hand_at.is_valid() and _person_has_palm and is_instance_valid(person):
		var sk: Variant = person.get("skeleton")
		if sk is Skeleton3D and is_instance_valid(sk):
			var skel: Skeleton3D = sk
			if skel != _person_skel:
				_person_skel = skel
				_person_hand_l = -1
				_person_hand_r = -1
				var wr: Variant = person.get("wrists")
				if wr != null and wr.has_method("grip") and wr.hands.has("left") and wr.hands.has("right"):
					_person_hand_l = int(wr.hands["left"].hand)
					_person_hand_r = int(wr.hands["right"].hand)
					_person_grip_l = (wr.grip("left") as Transform3D).origin
					_person_grip_r = (wr.grip("right") as Transform3D).origin
			if _person_hand_l >= 0 and _person_hand_r >= 0:
				var sxf := skel.global_transform
				_hands_buf[0] = sxf * (skel.get_bone_global_pose(_person_hand_l) * _person_grip_l)
				_hands_buf[1] = sxf * (skel.get_bone_global_pose(_person_hand_r) * _person_grip_r)
				return
	_hands_buf[0] = _hand(-1.0)
	_hands_buf[1] = _hand(1.0)


func _hand(side_sign: float) -> Vector3:
	if hand_at.is_valid():
		var p: Variant = hand_at.call(side_sign)
		if p is Vector3 and (p as Vector3).is_finite(): return p
	if _person_has_palm and is_instance_valid(person):
		return person.palm("left" if side_sign < 0.0 else "right")
	return horse.rein(side_sign)


func _emit_bight_verts(hl: Vector3, hr: Vector3, hint: Vector3) -> void:
	var d2 := hl.distance_squared_to(hr)
	if d2 <= 1e-4 or d2 >= 1.44: return
	var drop := clampf(0.04 + sqrt(d2) * 0.08, 0.03, 0.12)
	var ab := hr - hl
	var off := _ribbon_offset(ab, hint)
	var vi := _reserve_ribbon(BIGHT_SEGMENTS + 1)
	for i in BIGHT_SEGMENTS + 1:
		var p := hl + ab * _bight_t[i]
		p.y -= drop * _bight_arch[i]
		_verts[vi] = p - off; _verts[vi + 1] = p + off
		vi += 2


func _emit_terret(center: Vector3, basis: Basis) -> void:
	const SIDES := 12
	var r_out := TERRET_RADIUS
	var r_in := TERRET_RADIUS * 0.72
	var axis_x := basis.x
	var axis_y := basis.y
	var normal := basis.z
	for i in SIDES:
		var a0 := TAU * float(i) / float(SIDES)
		var a1 := TAU * float(i + 1) / float(SIDES)
		var d0 := axis_x * cos(a0) + axis_y * sin(a0)
		var d1 := axis_x * cos(a1) + axis_y * sin(a1)
		var o0 := center + d0 * r_out
		var o1 := center + d1 * r_out
		var i0 := center + d0 * r_in
		var i1 := center + d1 * r_in
		_terret_mesh.surface_set_normal(normal)
		_terret_mesh.surface_add_vertex(i0)
		_terret_mesh.surface_add_vertex(o0)
		_terret_mesh.surface_add_vertex(o1)
		_terret_mesh.surface_add_vertex(i0)
		_terret_mesh.surface_add_vertex(o1)
		_terret_mesh.surface_add_vertex(i1)

extends RefCounted
## Fewer passes for figures in the simple renderer (Compatibility, WebGL 2), with the same picture.
##
## There every surface of a figure costs one pass for each blend shape that is not zero and one for its bones, every frame, before anything is drawn. Three ways out:
##
##   part.mesh = Passes.bake(mesh, {"broad": 0.4})       shapes that never change for this figure, such as its build, go into the mesh. Same weights share one mesh.
##   part.mesh = Passes.merge(mesh)                      surfaces that look the same become one. Blend shapes stay alive.
##   var rest := Passes.new(skeleton, parts)             a figure that has come to lie still keeps its pose without bones:
##   rest.step()                                         each frame until it returns true, one part a frame,
##   rest.wake()                                         and back, with skin, materials and face as they were, before anything moves, carries, strikes or redresses it.
##
## Nothing here looks at which renderer runs. Ask `Simple.needed()` first: in the full renderer reading a posed mesh back stops the game for about 60 ms, and bones cost little there.
## See README.md, "Fewer passes", for cost and limits.

class _Prepared:
	var source: WeakRef
	var mode: Mesh.BlendShapeMode
	var names: PackedStringArray
	# Per surface: {base: Array, prim: Mesh.PrimitiveType, mat: Material, sname: String, sparse: Array[Dictionary]}
	var surfaces: Array[Dictionary] = []

static var _prepared: Dictionary = {} # int(instance_id) -> _Prepared
static var _cache: Dictionary = {}    # String -> WeakRef(ArrayMesh)
static var _merged: Dictionary = {}   # String -> WeakRef(ArrayMesh)
static var _bytes: Dictionary = {}    # String -> int
static var _builds := 0
static var _hits := 0
static var _evicted := 0
static var _ops := 0


## Returns a 0-blend-shape ArrayMesh with the given weights baked into its base
## vertices and normals. Shares results via WeakRef; returns `source` unchanged
## if `source` has no blend shapes.
static func bake(source: ArrayMesh, weights: Dictionary) -> ArrayMesh:
	if source == null or source.get_blend_shape_count() == 0:
		return source
	var sid := source.get_instance_id()
	var prep: _Prepared = _prepared.get(sid)
	if prep == null:
		prep = _prepare(source)
		prep.source = weakref(source)
		_prepared[sid] = prep

	var active_idx := PackedInt32Array()
	var active_w := PackedFloat32Array()
	var key_parts := PackedStringArray()
	for i in prep.names.size():
		var w: float = float(weights.get(prep.names[i], 0.0))
		if absf(w) < 0.0001: continue
		var q: float = snappedf(w, 0.0001)
		active_idx.append(i)
		active_w.append(q)
		key_parts.append("%d=%.4f" % [i, q])

	var key := "%d:%s" % [sid, ",".join(key_parts) if not key_parts.is_empty() else "0"]
	var wr: WeakRef = _cache.get(key)
	if wr != null:
		var existing: ArrayMesh = wr.get_ref()
		if existing != null:
			_hits += 1
			return existing
		_cache.erase(key)
		_bytes.erase(key)
		_evicted += 1

	var out := ArrayMesh.new()
	for mk: StringName in source.get_meta_list():
		out.set_meta(mk, source.get_meta(mk))
	var total_bytes := 0
	for surf: Dictionary in prep.surfaces:
		var base_arr: Array = surf.base
		var arr: Array = base_arr.duplicate()
		var v_base: PackedVector3Array = base_arr[Mesh.ARRAY_VERTEX]
		if not active_idx.is_empty():
			var v := v_base.duplicate()
			var has_n: bool = base_arr[Mesh.ARRAY_NORMAL] != null
			var n: PackedVector3Array = (base_arr[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate() if has_n else PackedVector3Array()
			var touched := PackedByteArray()
			if has_n: touched.resize(v.size())
			var sparse_list: Array = surf.sparse
			for a in active_idx.size():
				var sp: Dictionary = sparse_list[active_idx[a]]
				var idx: PackedInt32Array = sp.idx
				var dv: PackedVector3Array = sp.dv
				var dn: PackedVector3Array = sp.dn
				var w: float = active_w[a]
				var use_n: bool = has_n and not dn.is_empty()
				for j in idx.size():
					var vi := idx[j]
					v[vi] += dv[j] * w
					if use_n:
						n[vi] += dn[j] * w
						touched[vi] = 1
			if has_n:
				for vi in v.size():
					if touched[vi] != 0:
						n[vi] = n[vi].normalized()
				arr[Mesh.ARRAY_NORMAL] = n
			arr[Mesh.ARRAY_VERTEX] = v
		out.add_surface_from_arrays(surf.prim, arr, [], {}, surf.flags)
		var si := out.get_surface_count() - 1
		if surf.mat != null: out.surface_set_material(si, surf.mat)
		if surf.sname != "": out.surface_set_name(si, surf.sname)
		var idx_arr: Variant = arr[Mesh.ARRAY_INDEX]
		var idx_n: int = (idx_arr as PackedInt32Array).size() if idx_arr != null else 0
		# Approximate GPU vertex+index footprint (pos+norm+tan+uv+uv2+bones+weights ~ 64 B/vert).
		total_bytes += v_base.size() * 64 + idx_n * 4

	_cache[key] = weakref(out)
	_bytes[key] = total_bytes
	_builds += 1
	_ops += 1
	if _ops >= 32:
		_ops = 0
		_prune()
	return out


## Live cache metrics for profiling memory cost and reuse ratio.
static func stats() -> Dictionary:
	_prune()
	var bytes := 0
	for b: int in _bytes.values(): bytes += b
	return {
		"live": _cache.size(),
		"bytes": bytes,
		"builds": _builds,
		"hits": _hits,
		"evicted": _evicted,
	}


static func clear_prepared() -> void:
	_prepared.clear()


## The pose a part has now, as a mesh without bones or blend shapes. Returns what `thaw` needs, or {} if it could not be done yet.
static func freeze(part: MeshInstance3D) -> Dictionary:
	if not is_instance_valid(part) or not part.mesh is ArrayMesh or part.skin == null: return {}
	var held := part.get_skin_reference()
	if held == null or not held.get_skeleton().is_valid(): return {}
	var own: ArrayMesh = part.mesh
	var was := {"mesh": own, "skin": part.skin, "skeleton": part.skeleton, "weights": _weights(part)}
	var over := _overrides(part)
	# Godot bakes the bones and leaves the shapes out, so they go into the mesh before that.
	if own.get_blend_shape_count() > 0: part.mesh = bake(own, was.weights)
	var still := part.bake_mesh_from_current_skeleton_pose()
	if still == null or still.get_surface_count() != own.get_surface_count():
		part.mesh = own
		_restore(part, was.weights, over)
		return {}
	# Godot hands back the geometry alone. Without this, whatever is not overridden on the instance turns white.
	for i in own.get_surface_count():
		still.surface_set_material(i, own.surface_get_material(i))
		still.surface_set_name(i, own.surface_get_name(i))
	part.mesh = still
	part.skin = null
	part.skeleton = NodePath()
	_restore(part, {}, over)
	return was


## Back to what `freeze` found. A material laid over a surface in between stays.
static func thaw(part: MeshInstance3D, was: Dictionary) -> void:
	if not is_instance_valid(part) or was.is_empty(): return
	var over := _overrides(part)
	part.mesh = was.mesh
	part.skeleton = was.skeleton
	part.skin = was.skin
	_restore(part, was.weights, over)


static func _weights(part: MeshInstance3D) -> Dictionary:
	var out := {}
	for i in part.get_blend_shape_count():
		if part.get_blend_shape_value(i) != 0.0: out[String(part.mesh.get_blend_shape_name(i))] = part.get_blend_shape_value(i)
	return out


static func _overrides(part: MeshInstance3D) -> Array[Material]:
	var out: Array[Material] = []
	for i in part.get_surface_override_material_count(): out.append(part.get_surface_override_material(i))
	return out


static func _restore(part: MeshInstance3D, weights: Dictionary, over: Array[Material]) -> void:
	for i in part.get_blend_shape_count(): part.set_blend_shape_value(i, weights.get(String(part.mesh.get_blend_shape_name(i)), 0.0))
	for i in mini(over.size(), part.get_surface_override_material_count()): part.set_surface_override_material(i, over[i])


## Every part that is at rest now, and what it was.
var resting := {}
var _skeleton: Skeleton3D
var _todo: Array[MeshInstance3D] = []
var _posed := false
var _tries := 0


func _init(skeleton: Skeleton3D, parts: Array) -> void:
	_skeleton = skeleton
	for part: MeshInstance3D in parts:
		if part.visible and part.skin != null and part.mesh is ArrayMesh: _todo.append(part)


## One part comes to rest. True when there is nothing left to do.
func step() -> bool:
	if _todo.is_empty() or not is_instance_valid(_skeleton): return true
	if not _posed:
		# A skin that was only just put back is valid and has no bones in it until the skeleton's own update has run.
		_skeleton.force_update_all_bone_transforms()
		_posed = true
		return false
	var part := _todo[0]
	if is_instance_valid(part) and part.skin != null:
		var was := freeze(part)
		if was.is_empty():
			# No bones on the graphics card yet, or never any: a headless run has none.
			_tries += 1
			if _tries >= 4: _todo.clear()
			return _todo.is_empty()
		resting[part] = was
	_todo.pop_front()
	return _todo.is_empty()


## Everything as it was, also in the middle of coming to rest.
func wake() -> void:
	_todo.clear()
	for part in resting: thaw(part, resting[part])
	resting.clear()


## Merges surfaces of an ArrayMesh that share an identical material, primitive
## type and vertex attribute layout (preserving all blend shapes and metadata).
## When `keep_first` is true, surface 0 stays separate at index 0 for callers
## that override or read surface 0 directly. Shares results via WeakRef.
static func merge(source: ArrayMesh, keep_first: bool = false) -> ArrayMesh:
	if source == null: return null
	var scount := source.get_surface_count()
	if scount <= (2 if keep_first else 1): return source
	var key := "%d:%d" % [source.get_instance_id(), 1 if keep_first else 0]
	var wr: WeakRef = _merged.get(key)
	if wr != null:
		var existing: ArrayMesh = wr.get_ref()
		if existing != null: return existing
		_merged.erase(key)

	var order: Array[String] = []
	var groups: Dictionary = {} # sig -> Array[int]
	var any_merged := false
	for s in scount:
		var prim := source.surface_get_primitive_type(s)
		var arr := source.surface_get_arrays(s)
		var sig: String
		if (keep_first and s == 0) or prim != Mesh.PRIMITIVE_TRIANGLES or arr[Mesh.ARRAY_INDEX] == null:
			sig = "__solo_%d" % s
		else:
			var mask := 0
			for slot in Mesh.ARRAY_MAX:
				if arr[slot] != null: mask |= (1 << slot)
			sig = "%d|%d|%s" % [mask, _flags(source, s), _mat_sig(source.surface_get_material(s))]
		if not groups.has(sig):
			groups[sig] = []
			order.append(sig)
		else:
			any_merged = true
		(groups[sig] as Array).append(s)

	if not any_merged:
		_merged[key] = weakref(source)
		return source

	var out := ArrayMesh.new()
	out.blend_shape_mode = source.blend_shape_mode
	var bs_count := source.get_blend_shape_count()
	for k in bs_count:
		out.add_blend_shape(source.get_blend_shape_name(k))
	for mk: StringName in source.get_meta_list():
		out.set_meta(mk, source.get_meta(mk))

	for sig in order:
		var slist: Array = groups[sig]
		var first_s: int = slist[0]
		if slist.size() == 1:
			var a := source.surface_get_arrays(first_s)
			if bs_count > 0:
				out.add_surface_from_arrays(source.surface_get_primitive_type(first_s), a, source.surface_get_blend_shape_arrays(first_s), {}, _flags(source, first_s))
			else:
				out.add_surface_from_arrays(source.surface_get_primitive_type(first_s), a, [], {}, _flags(source, first_s))
		else:
			var merged_a: Array = []
			merged_a.resize(Mesh.ARRAY_MAX)
			var merged_bs: Array[Array] = []
			if bs_count > 0:
				merged_bs.resize(bs_count)
				for k in bs_count:
					var ba: Array = []
					ba.resize(Mesh.ARRAY_MAX)
					merged_bs[k] = ba
			var base_v := 0
			for s_idx: int in slist:
				var a := source.surface_get_arrays(s_idx)
				var vcount := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
				for slot in Mesh.ARRAY_MAX:
					if a[slot] == null: continue
					if slot == Mesh.ARRAY_INDEX:
						var src_i: PackedInt32Array = a[slot]
						var dst_i: PackedInt32Array = merged_a[slot] if merged_a[slot] != null else PackedInt32Array()
						var old_n := dst_i.size()
						dst_i.resize(old_n + src_i.size())
						for j in src_i.size():
							dst_i[old_n + j] = src_i[j] + base_v
						merged_a[slot] = dst_i
					else:
						if merged_a[slot] == null:
							merged_a[slot] = a[slot].duplicate()
						else:
							merged_a[slot].append_array(a[slot])
				if bs_count > 0:
					var bs := source.surface_get_blend_shape_arrays(s_idx)
					for k in bs_count:
						var src_b: Array = bs[k]
						var dst_b: Array = merged_bs[k]
						for slot in Mesh.ARRAY_MAX:
							if src_b[slot] == null: continue
							if dst_b[slot] == null:
								dst_b[slot] = src_b[slot].duplicate()
							else:
								dst_b[slot].append_array(src_b[slot])
				base_v += vcount
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, merged_a, merged_bs, {}, _flags(source, first_s))
		var out_s := out.get_surface_count() - 1
		var mat := source.surface_get_material(first_s)
		if mat != null: out.surface_set_material(out_s, mat)
		var sname := source.surface_get_name(first_s)
		if sname != "": out.surface_set_name(out_s, sname)

	_merged[key] = weakref(out)
	return out


# What add_surface_from_arrays cannot tell from the arrays: how the custom channels are packed, and whether a corner hangs on eight bones.
static func _flags(source: ArrayMesh, surface: int) -> int:
	var keep := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
	for i in 4: keep |= Mesh.ARRAY_FORMAT_CUSTOM_MASK << (Mesh.ARRAY_FORMAT_CUSTOM_BASE + i * Mesh.ARRAY_FORMAT_CUSTOM_BITS)
	return source.surface_get_format(surface) & keep


static func _mat_sig(mat: Material) -> String:
	if mat == null: return "null"
	if mat is StandardMaterial3D:
		var m := mat as StandardMaterial3D
		return "STD|%s|%.4f|%.4f|%.4f|%d|%.4f|%d|%d|%d|%d|%d|%d|%d|%d|%.4f|%d|%d|%d|%d|%d|%d|%s|%d|%s|%d|%.4f|%s|%s|%d|%d" % [
			m.albedo_color, m.roughness, m.metallic, m.metallic_specular,
			m.transparency, m.alpha_scissor_threshold, m.cull_mode, m.shading_mode,
			m.diffuse_mode, m.specular_mode, 1 if m.vertex_color_use_as_albedo else 0,
			m.albedo_texture.get_instance_id() if m.albedo_texture else 0,
			1 if m.normal_enabled else 0,
			m.normal_texture.get_instance_id() if m.normal_texture else 0, m.normal_scale,
			m.roughness_texture.get_instance_id() if m.roughness_texture else 0, m.roughness_texture_channel,
			m.metallic_texture.get_instance_id() if m.metallic_texture else 0,
			1 if m.ao_enabled else 0, m.ao_texture.get_instance_id() if m.ao_texture else 0,
			1 if m.emission_enabled else 0, m.emission,
			1 if m.backlight_enabled else 0, m.backlight,
			1 if m.subsurf_scatter_enabled else 0, m.subsurf_scatter_strength,
			m.uv1_scale, m.uv1_offset, 1 if m.rim_enabled else 0, 1 if m.clearcoat_enabled else 0
		]
	if mat is ShaderMaterial:
		var sm := mat as ShaderMaterial
		if sm.shader == null: return "SHD|null"
		var sid := "code:%d" % hash(sm.shader.code) if sm.shader.is_built_in() else str(sm.shader.get_instance_id())
		var parts := PackedStringArray(["SHD", sid])
		for u: Dictionary in sm.shader.get_shader_uniform_list():
			var uname: String = u.name
			var val: Variant = sm.get_shader_parameter(uname)
			parts.append("%s=%s" % [uname, str(val.get_instance_id()) if val is Object else str(val)])
		return "|".join(parts)
	return "MAT|%d" % mat.get_instance_id()


static func _prune() -> void:
	# A merged mesh can itself be the source of a baked one. Its arrays must not outlive the last figure that wears it.
	for sid: int in _prepared.keys():
		if _prepared[sid].source.get_ref() == null: _prepared.erase(sid)
	for k: String in _merged.keys():
		if _merged[k].get_ref() == null: _merged.erase(k)
	for k: String in _cache.keys():
		if (_cache[k] as WeakRef).get_ref() == null:
			_cache.erase(k)
			_bytes.erase(k)
			_evicted += 1


static func _prepare(source: ArrayMesh) -> _Prepared:
	var prep := _Prepared.new()
	prep.mode = source.blend_shape_mode
	var count := source.get_blend_shape_count()
	prep.names = PackedStringArray()
	prep.names.resize(count)
	for i in count:
		prep.names[i] = String(source.get_blend_shape_name(i))
	var rel := prep.mode == Mesh.BLEND_SHAPE_MODE_RELATIVE
	for s in source.get_surface_count():
		var base := source.surface_get_arrays(s)
		var base_v: PackedVector3Array = base[Mesh.ARRAY_VERTEX]
		var has_n: bool = base[Mesh.ARRAY_NORMAL] != null
		var base_n: PackedVector3Array = base[Mesh.ARRAY_NORMAL] if has_n else PackedVector3Array()
		var blends := source.surface_get_blend_shape_arrays(s)
		var sparse_list: Array = []
		for k in blends.size():
			var b: Array = blends[k]
			var bv: PackedVector3Array = b[Mesh.ARRAY_VERTEX]
			var has_bn: bool = has_n and b[Mesh.ARRAY_NORMAL] != null
			var bn: PackedVector3Array = b[Mesh.ARRAY_NORMAL] if has_bn else PackedVector3Array()
			var idx := PackedInt32Array()
			var dv := PackedVector3Array()
			var dn := PackedVector3Array()
			for i in base_v.size():
				var delta_v: Vector3 = bv[i] if rel else (bv[i] - base_v[i])
				var delta_n: Vector3 = (bn[i] if rel else (bn[i] - base_n[i])) if has_bn else Vector3.ZERO
				if delta_v.length_squared() > 1e-10 or delta_n.length_squared() > 1e-8:
					idx.append(i)
					dv.append(delta_v)
					if has_bn: dn.append(delta_n)
			sparse_list.append({"idx": idx, "dv": dv, "dn": dn})
		prep.surfaces.append({
			"base": base,
			"prim": source.surface_get_primitive_type(s),
			"flags": _flags(source, s),
			"mat": source.surface_get_material(s),
			"sname": source.surface_get_name(s),
			"sparse": sparse_list,
		})
	return prep

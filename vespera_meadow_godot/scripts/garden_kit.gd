extends Node3D
# Attrezzi comuni del giardino: materiali PSX, texture, primitive con collisione,
# fusione delle mesh ferme e controlli di posizione. Lo estendono garden_props.gd e forest.gd.

const Layout = preload("res://scripts/map_layout.gd")
const BATCH_CELL: float = 24.0

var _mat_cache := {}
var _solid_cache := {}
var psx_shader: Shader = null
var stone_tex: Texture2D = null
var dais_base_tex: Texture2D = null
var tile_tex: Texture2D = null
var cloth_tex: Texture2D = null
var gold_tex: Texture2D = null
var wood_tex: Texture2D = null
var sanctuary_center := Vector3(0.0, 0.0, -5.8)


func _load_res_texture(res_path: String, fallback: Texture2D = null) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var tex := load(res_path)
		if tex is Texture2D:
			return tex
	var abs_path := ProjectSettings.globalize_path(res_path)
	var img := Image.load_from_file(abs_path)
	if img != null and not img.is_empty():
		return ImageTexture.create_from_image(img)
	return fallback


func _load_pack_texture(rel_path: String, fallback: Texture2D = null) -> Texture2D:
	return _load_res_texture("res://assets/textures/tiny_texture_pack_2/" + rel_path, fallback)


func _psx_mat(tex: Texture2D, tint: Color = Color.WHITE) -> ShaderMaterial:
	var key := "%d_%s" % [tex.get_instance_id(), tint.to_html()]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var sm := ShaderMaterial.new()
	sm.shader = psx_shader
	sm.set_shader_parameter("albedo_tex", tex)
	sm.set_shader_parameter("tint_color", tint)
	_mat_cache[key] = sm
	return sm


# Fonde le mesh ferme che condividono materiale e zona: centinaia di draw call in meno
func _batch_static(parent: Node3D) -> void:
	var groups := {}
	for child in parent.get_children():
		var mi := child as MeshInstance3D
		if mi == null or mi.material_override == null:
			continue
		var cell := Vector2i(floori(mi.position.x / BATCH_CELL), floori(mi.position.z / BATCH_CELL))
		var key := [mi.material_override, mi.cast_shadow, mi.visibility_range_end, cell]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(mi)
	for key: Array in groups:
		var cell: Vector2i = key[3]
		var origin := Vector3((cell.x + 0.5) * BATCH_CELL, 0.0, (cell.y + 0.5) * BATCH_CELL)
		if parent != self:
			origin = Vector3.ZERO
		var st := SurfaceTool.new()
		for mi: MeshInstance3D in groups[key]:
			var xf := mi.transform
			xf.origin -= origin
			st.append_from(mi.mesh, 0, xf)
			mi.free()
		var merged := MeshInstance3D.new()
		merged.add_to_group("no_collision")   # tanti pezzi sparsi in una mesh: una scatola sola sarebbe un muro invisibile
		merged.mesh = st.commit()
		merged.material_override = key[0]
		merged.cast_shadow = key[1]
		merged.visibility_range_end = key[2]
		merged.position = origin
		parent.add_child(merged)


func _make_solid_texture(col: Color) -> ImageTexture:
	if not _solid_cache.has(col):
		var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(col)
		_solid_cache[col] = ImageTexture.create_from_image(img)
	return _solid_cache[col]


func _make_stone_texture() -> ImageTexture:
	var s := 64
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in range(s):
		for x in range(s):
			var n := sin(x * 0.45 + y * 0.35) * 0.5 + cos(x * 1.3 - y * 0.9) * 0.5
			var v := 0.80 + n * 0.08
			var moss := clampf((y / float(s) - 0.68) * 3.0, 0.0, 1.0)
			var col := Color(0.84 * v, 0.86 * v, 0.88 * v).lerp(Color(0.32, 0.54, 0.38), moss * 0.55)
			if x % 16 == 0 or y % 16 == 0:
				col = col.darkened(0.22)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


func _make_cloth_texture() -> ImageTexture:
	var s := 32
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in range(s):
		for x in range(s):
			var fold := sin(x * TAU / 8.0) * 0.07
			var c := Color(0.92 + fold, 0.92 + fold, 0.95 + fold)
			if y > s - 4:
				c = Color(0.78, 0.65, 0.38)  # gold lace border
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func _add_cylinder(parent: Node3D, pos: Vector3, r_top: float, r_bot: float, h: float, segs: int, mat: Material, add_col: bool = true) -> MeshInstance3D:
	var cyl := CylinderMesh.new()
	cyl.top_radius = r_top
	cyl.bottom_radius = r_bot
	cyl.height = h
	cyl.radial_segments = segs
	cyl.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cyl
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	if add_col:
		var sb := StaticBody3D.new()
		sb.position = pos
		var cs := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = maxf(r_top, r_bot)
		shape.height = h
		cs.shape = shape
		sb.add_child(cs)
		parent.add_child(sb)
	return mi


func _add_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, add_col: bool = false) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	if add_col:
		var sb := StaticBody3D.new()
		sb.position = pos
		sb.rotation_degrees = rot_deg
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		sb.add_child(cs)
		parent.add_child(sb)
	return mi


# Collisione a tronco di cono/piramide: niente scalini che bloccano la capsula
func _add_ramp(c: Vector3, bottom: Vector2, top: Vector2, y_bot: float, y_top: float, sides: int) -> void:
	var pts := PackedVector3Array()
	var turn := PI / 4.0 if sides == 4 else 0.0
	var stretch := sqrt(2.0) if sides == 4 else 1.0
	for i in range(sides):
		var a := i * TAU / sides + turn
		pts.append(c + Vector3(cos(a) * bottom.x * stretch, y_bot, sin(a) * bottom.y * stretch))
		pts.append(c + Vector3(cos(a) * top.x * stretch, y_top, sin(a) * top.y * stretch))
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	var cs := CollisionShape3D.new()
	cs.shape = shape
	var sb := StaticBody3D.new()
	sb.add_child(cs)
	add_child(sb)


func _is_in_lake(x: float, z: float, margin: float = 1.4) -> bool:
	return Layout.in_lake(x, z, margin)


func _is_clear_of_landmarks(x: float, z: float, margin: float = 0.0) -> bool:
	if not Layout.is_free(x, z, 0.8 + margin):
		return false
	# Corridoio visivo verso la luna
	return not (absf(x) < 3.6 and z < -4.0 and z > -34.0)


func _glow_mat(albedo: Color, emission: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.emission_enabled = true
	m.emission = emission
	m.emission_energy_multiplier = energy
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _too_close(x: float, z: float, min_r: float, placed_list: Array[Vector3]) -> bool:
	for p in placed_list:
		var req := min_r + p.z
		var dx := x - p.x
		var dz := z - p.y
		if dx * dx + dz * dz < req * req:
			return true
	return false


func _transformed_aabb(basis: Basis, aabb: AABB) -> AABB:
	var res := AABB(basis * aabb.position, Vector3.ZERO)
	for i in range(8):
		var corner := Vector3(
			aabb.position.x + (aabb.size.x if (i & 1) != 0 else 0.0),
			aabb.position.y + (aabb.size.y if (i & 2) != 0 else 0.0),
			aabb.position.z + (aabb.size.z if (i & 4) != 0 else 0.0)
		)
		res = res.expand(basis * corner)
	return res


func _collect_fbx_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			out.append(mi)
	for ch in node.get_children():
		_collect_fbx_meshes(ch, out)

extends "res://scripts/garden_kit.gd"
# I luoghi del giardino: santuario col tè, colonne, lanterne, pontile, rovine, belvedere, funghi, farfalle.


var table_cups := {}  # lato del tavolo (-1 / 1) -> tazzina
var butterflies: Array[Node3D] = []
var crystal_node: Node3D = null
var boat_node: Node3D = null
var boat_base_y: float = 0.28
var butter_time: float = 0.0


func build_garden(terrain_fn: Callable) -> void:
	psx_shader = load("res://shaders/psx_terrain.gdshader")
	var fallback_stone := _make_stone_texture()
	stone_tex = _load_pack_texture("Stone/Stone_07-128x128.png", fallback_stone)
	dais_base_tex = _load_pack_texture("Stone/Stone_05-128x128.png", fallback_stone)
	tile_tex = _load_pack_texture("Tile/Tile_07-128x128.png", fallback_stone)
	cloth_tex = _load_pack_texture("Plaster/Plaster_01-128x128.png", _make_cloth_texture())
	gold_tex = _load_pack_texture("Metal/Metal_09-128x128.png", _make_solid_texture(Color(0.80, 0.66, 0.38)))
	wood_tex = _load_pack_texture("Wood/Wood_05-128x128.png", _make_solid_texture(Color(0.42, 0.28, 0.18)))

	var base_y: float = terrain_fn.call(sanctuary_center.x, sanctuary_center.z)
	sanctuary_center.y = base_y

	_build_dais(sanctuary_center)
	_build_tea_set(sanctuary_center + Vector3(0.0, 0.24, 0.0))
	_build_columns(sanctuary_center, terrain_fn)
	_build_wildflowers(terrain_fn)
	_build_path_lanterns(terrain_fn)
	_build_lake_pier(terrain_fn)
	_build_moonstone_ruins(terrain_fn)
	_build_lookout_terrace(terrain_fn)
	var forest: Node3D = load("res://scripts/forest.gd").new()
	forest.name = "Forest"
	add_child(forest)
	forest._build_psx_forest(terrain_fn)
	_build_glowing_mushrooms(terrain_fn)
	_batch_static(self)
	_batch_static(boat_node)
	_build_butterflies(sanctuary_center + Vector3(0.0, 1.35, 0.0))


func _build_dais(c: Vector3) -> void:
	var mat_stone := _psx_mat(dais_base_tex, Color(0.84, 0.88, 0.90))
	var mat_top := _psx_mat(tile_tex, Color(0.88, 0.93, 0.98))
	# Deep foundation extending below terrain slope so dais never floats at edges
	_add_cylinder(self, c + Vector3(0.0, -0.27, 0.0), 3.15, 3.35, 0.80, 16, mat_stone, false)
	_add_cylinder(self, c + Vector3(0.0, 0.18, 0.0), 2.50, 2.65, 0.12, 16, mat_top, false)
	_add_ramp(c, Vector2(3.9, 3.9), Vector2(2.5, 2.5), -0.08, 0.24, 16)


func _build_tea_set(top_c: Vector3) -> void:
	var mat_marble := _psx_mat(stone_tex, Color(0.84, 0.88, 0.94))
	var mat_base := _psx_mat(dais_base_tex, Color(0.68, 0.72, 0.78))
	var mat_cloth := _psx_mat(cloth_tex, Color(0.94, 0.96, 1.0))
	var mat_gold := _psx_mat(gold_tex, Color(0.95, 0.78, 0.42))
	var mat_wood := _psx_mat(wood_tex, Color(0.85, 0.78, 0.70))
	var mat_china := _psx_mat(_make_solid_texture(Color(0.95, 0.96, 1.0)))
	var mat_tea := _psx_mat(_make_solid_texture(Color(0.24, 0.15, 0.12)))
	var mat_tome := _psx_mat(wood_tex, Color(0.38, 0.24, 0.52))

	# Grounded pedestal tea table (flush at y=0 on top_c)
	_add_cylinder(self, top_c + Vector3(0.0, 0.04, 0.0), 0.26, 0.34, 0.10, 10, mat_base, true)
	_add_cylinder(self, top_c + Vector3(0.0, 0.36, 0.0), 0.09, 0.13, 0.58, 8, mat_marble, true)
	_add_cylinder(self, top_c + Vector3(0.0, 0.67, 0.0), 0.62, 0.60, 0.05, 12, mat_marble, true)
	# Crisp thin draped lace tablecloth (no giant floating drum)
	_add_cylinder(self, top_c + Vector3(0.0, 0.665, 0.0), 0.63, 0.65, 0.075, 12, mat_cloth, false)

	# Porcelain teapot + lid + teacups (seated flush on tablecloth top = 0.703)
	_add_cylinder(self, top_c + Vector3(-0.08, 0.765, -0.05), 0.07, 0.09, 0.12, 8, mat_china, false)
	_add_cylinder(self, top_c + Vector3(-0.08, 0.84, -0.05), 0.02, 0.05, 0.04, 8, mat_gold, false)
	for cup_off in [Vector3(0.22, 0.71, 0.06), Vector3(-0.24, 0.71, 0.14)]:
		_add_cylinder(self, top_c + cup_off, 0.065, 0.045, 0.015, 8, mat_gold, false)  # piattino
		var cup := Node3D.new()
		add_child(cup)
		_add_cylinder(cup, top_c + cup_off + Vector3(0.0, 0.03, 0.0), 0.042, 0.032, 0.045, 8, mat_china, false)
		_add_cylinder(cup, top_c + cup_off + Vector3(0.0, 0.053, 0.0), 0.034, 0.034, 0.005, 8, mat_tea, false)
		table_cups[signf(cup_off.x)] = cup

	# Small closed grimoire resting flush on the table
	_add_box(self, top_c + Vector3(0.14, 0.722, -0.22), Vector3(0.18, 0.038, 0.24), mat_tome, Vector3(0.0, 22.0, 0.0), false)

	# Two ornate garden chairs grounded on dais
	for side in [-1.0, 1.0]:
		var ch := top_c + Vector3(side * 0.92, 0.0, 0.05)
		_add_cylinder(self, ch + Vector3(0.0, 0.03, 0.0), 0.18, 0.22, 0.08, 8, mat_base, true)
		_add_cylinder(self, ch + Vector3(0.0, 0.23, 0.0), 0.06, 0.12, 0.38, 8, mat_marble, true)
		_add_box(self, ch + Vector3(0.0, 0.44, 0.0), Vector3(0.42, 0.05, 0.42), mat_wood, Vector3.ZERO, true)
		_add_box(self, ch + Vector3(side * 0.19, 0.72, 0.0), Vector3(0.05, 0.52, 0.38), mat_gold, Vector3(0.0, 0.0, -side * 5.0), true)


func _build_columns(c: Vector3, terrain_fn: Callable) -> void:
	var mat_col := _psx_mat(stone_tex, Color(0.88, 0.91, 0.95))
	var offsets := [
		Vector2(-3.6, -1.6),
		Vector2(-2.3, -3.5),
		Vector2( 2.3, -3.5),
		Vector2( 3.6, -1.6),
	]
	var max_py := -999.0
	for off in offsets:
		max_py = maxf(max_py, terrain_fn.call(c.x + off.x, c.z + off.y))
	var col_top_y := max_py + 4.35

	for off in offsets:
		var px: float = c.x + off.x
		var pz: float = c.z + off.y
		var py: float = terrain_fn.call(px, pz)
		var p := Vector3(px, py, pz)
		var h: float = maxf(1.5, col_top_y - (py + 0.40))
		# Plinth sinks 0.35m into terrain so columns never float on hillside
		_add_box(self, p + Vector3(0.0, 0.05, 0.0), Vector3(0.74, 0.70, 0.74), mat_col, Vector3.ZERO, true)
		_add_cylinder(self, p + Vector3(0.0, 0.40 + h * 0.5, 0.0), 0.22, 0.26, h, 10, mat_col, true)
		_add_box(self, Vector3(px, col_top_y + 0.12, pz), Vector3(0.68, 0.24, 0.68), mat_col, Vector3.ZERO, false)

	# Marble lintels connecting all 4 columns at a level height
	var lintel_y := col_top_y + 0.39
	_add_box(self, Vector3(c.x, lintel_y, c.z - 3.5), Vector3(5.3, 0.30, 0.56), mat_col, Vector3.ZERO, false)
	for side in [-1.0, 1.0]:
		var a := Vector2(c.x + side * 3.6, c.z - 1.6)
		var b := Vector2(c.x + side * 2.3, c.z - 3.5)
		var mid := (a + b) * 0.5
		var span := a.distance_to(b) + 0.58
		var yaw_deg := rad_to_deg(atan2(b.x - a.x, b.y - a.y))
		_add_box(self, Vector3(mid.x, lintel_y, mid.y), Vector3(0.54, 0.30, span), mat_col, Vector3(0.0, yaw_deg, 0.0), false)


func _build_wildflowers(terrain_fn: Callable) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := 0.055
	var c_pet := Color(0.95, 0.96, 1.0)
	for i in range(4):
		var a := i * TAU / 4.0
		var b := (i + 1) * TAU / 4.0
		st.set_color(c_pet); st.add_vertex(Vector3(0.0, 0.22, 0.0))
		st.set_color(c_pet); st.add_vertex(Vector3(cos(a) * r, 0.24, sin(a) * r))
		st.set_color(c_pet); st.add_vertex(Vector3(cos(b) * r, 0.24, sin(b) * r))
	st.generate_normals()
	var flower_mesh := st.commit()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/grass_sway.gdshader")
	flower_mesh.surface_set_material(0, sm)

	var count := 260
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = flower_mesh
	mm.instance_count = count

	var rng := RandomNumberGenerator.new()
	rng.seed = 771
	for i in range(count):
		var ang := rng.randf_range(0.0, TAU)
		var rad := 2.4 + pow(rng.randf(), 0.78) * 24.0
		var x := cos(ang) * rad
		var z := sin(ang) * rad
		while not Layout.is_free(x, z, 0.2):
			ang = rng.randf_range(0.0, TAU)
			rad = 2.4 + pow(rng.randf(), 0.78) * 24.0
			x = cos(ang) * rad
			z = sin(ang) * rad
		var y: float = terrain_fn.call(x, z)
		var bs := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * rng.randf_range(0.75, 1.35))
		mm.set_instance_transform(i, Transform3D(bs, Vector3(x, y, z)))
		mm.set_instance_color(i, Color(0.95, 0.97, 1.0) if rng.randf() > 0.35 else Color(0.80, 0.78, 1.0))

	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 36.0
	mmi.visibility_range_end_margin = 4.0
	add_child(mmi)


# Segnaletica: il colore della lanterna dice dove porta il sentiero
func _build_path_lanterns(terrain_fn: Callable) -> void:
	var mat_wood := _psx_mat(wood_tex, Color(0.75, 0.68, 0.60))
	var mat_iron := _psx_mat(dais_base_tex, Color(0.28, 0.30, 0.36))
	var lake_glow := _glow_mat(Color(0.75, 0.94, 1.0), Color(0.62, 0.88, 1.0), 2.0)
	var ruin_glow := _glow_mat(Color(0.80, 0.62, 1.0), Color(0.66, 0.40, 1.0), 2.2)
	var gold_glow := _glow_mat(Color(1.0, 0.88, 0.56), Color(1.0, 0.82, 0.42), 2.2)
	var posts := [
		[Vector2(5.4, -7.2), lake_glow],
		[Vector2(-6.6, -4.9), ruin_glow],
		[Vector2(-13.8, -9.0), ruin_glow],
		[Vector2(1.4, 4.6), gold_glow],
		[Vector2(-1.5, 10.2), gold_glow],
		[Vector2(-14.4, 5.8), gold_glow],
	]
	for p: Array in posts:
		var at: Vector2 = p[0]
		var y: float = terrain_fn.call(at.x, at.y)
		_add_lantern_post(Vector3(at.x, y, at.y), mat_wood, mat_iron, p[1])


func _add_lantern_post(pos: Vector3, mat_wood: Material, mat_iron: Material, mat_glow: Material) -> void:
	_add_box(self, pos + Vector3(0.0, 0.02, 0.0), Vector3(0.24, 0.28, 0.24), mat_iron, Vector3.ZERO, true)
	_add_cylinder(self, pos + Vector3(0.0, 0.78, 0.0), 0.05, 0.07, 1.56, 6, mat_wood, true)
	_add_box(self, pos + Vector3(0.18, 1.50, 0.0), Vector3(0.42, 0.06, 0.06), mat_wood, Vector3.ZERO, false)
	_add_box(self, pos + Vector3(0.34, 1.34, 0.0), Vector3(0.14, 0.18, 0.14), mat_glow, Vector3.ZERO, false)
	_add_box(self, pos + Vector3(0.34, 1.45, 0.0), Vector3(0.18, 0.04, 0.18), mat_iron, Vector3.ZERO, false)
	var light := OmniLight3D.new()
	light.position = pos + Vector3(0.34, 1.30, 0.0)
	light.light_color = Color(1.0, 0.84, 0.52)
	light.light_energy = 1.15
	light.omni_range = 5.2
	light.distance_fade_enabled = true
	light.distance_fade_begin = 30.0
	light.distance_fade_length = 8.0
	add_child(light)


func _build_lake_pier(terrain_fn: Callable) -> void:
	var mat_wood := _psx_mat(wood_tex, Color(0.72, 0.64, 0.54))
	var mat_post := _psx_mat(wood_tex, Color(0.52, 0.45, 0.38))
	var mat_iron := _psx_mat(dais_base_tex, Color(0.28, 0.30, 0.36))
	var mat_glow := StandardMaterial3D.new()
	mat_glow.albedo_color = Color(0.75, 0.94, 1.0)
	mat_glow.emission_enabled = true
	mat_glow.emission = Color(0.62, 0.88, 1.0)
	mat_glow.emission_energy_multiplier = 2.0
	mat_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Find exact dry shore point pointing toward the lake center (18, -16)
	var dir := Vector3(1.0, 0.0, -0.32).normalized()
	var right := Vector3(-dir.z, 0.0, dir.x)
	var yaw_deg := rad_to_deg(atan2(dir.x, dir.z))
	var shore_pt := Vector3(9.8, 0.0, -13.4)
	for step_i in range(20):
		var cand := Vector3(8.5, 0.0, -13.0) + dir * (step_i * 0.25)
		var h: float = terrain_fn.call(cand.x, cand.z)
		if h <= 0.42:
			shore_pt = Vector3(cand.x, h, cand.z) - dir * 0.35
			break

	var deck_y := 0.52
	# Grounded entry plank flush on shore
	var shore_h: float = terrain_fn.call(shore_pt.x, shore_pt.z)
	_add_box(self, Vector3(shore_pt.x, shore_h + 0.04, shore_pt.z), Vector3(1.25, 0.14, 0.46), mat_wood, Vector3(0.0, yaw_deg, 0.0), true)

	# Wooden deck planks extending smoothly over the moonlit lake
	for i in range(9):
		var p := Vector3(shore_pt.x, deck_y, shore_pt.z) + dir * ((i + 1) * 0.44)
		_add_box(self, p, Vector3(1.25, 0.08, 0.39), mat_wood, Vector3(0.0, yaw_deg, 0.0), true)
		if i % 3 == 0 or i == 8:
			for s: float in [-0.56, 0.56]:
				var post_p: Vector3 = p + right * s
				var ground_y: float = terrain_fn.call(post_p.x, post_p.z)
				var post_top := deck_y + 0.36
				var h := maxf(0.9, post_top - ground_y)
				_add_cylinder(self, Vector3(post_p.x, ground_y + h * 0.5, post_p.z), 0.055, 0.065, h, 6, mat_post, true)

	# Pier tip lantern
	var tip := Vector3(shore_pt.x, deck_y, shore_pt.z) + dir * (9 * 0.44 + 0.10) + right * 0.56
	_add_lantern_post(Vector3(tip.x, deck_y - 0.04, tip.z), mat_post, mat_iron, mat_glow)

	# Moored wooden rowboat cleanly offset beside the outer end of the pier (zero clipping)
	var boat_pos := Vector3(shore_pt.x, boat_base_y, shore_pt.z) + dir * (7.5 * 0.44) - right * 1.65
	boat_node = Node3D.new()
	boat_node.position = boat_pos
	boat_node.rotation_degrees = Vector3(0.0, yaw_deg - 16.0, 0.0)
	add_child(boat_node)
	_add_box(boat_node, Vector3(0.0, 0.0, 0.0), Vector3(1.15, 0.14, 2.25), mat_wood, Vector3.ZERO, true)
	_add_box(boat_node, Vector3(-0.52, 0.18, 0.0), Vector3(0.10, 0.28, 2.15), mat_post, Vector3(0.0, 0.0, 12.0), true)
	_add_box(boat_node, Vector3( 0.52, 0.18, 0.0), Vector3(0.10, 0.28, 2.15), mat_post, Vector3(0.0, 0.0, -12.0), true)
	_add_box(boat_node, Vector3(0.0, 0.18, 1.05), Vector3(1.05, 0.28, 0.12), mat_post, Vector3.ZERO, true)
	_add_box(boat_node, Vector3(0.0, 0.18, -1.05), Vector3(0.95, 0.28, 0.12), mat_post, Vector3.ZERO, true)
	_add_box(boat_node, Vector3(0.0, 0.16, 0.0), Vector3(0.96, 0.06, 0.28), mat_wood, Vector3.ZERO, false)


func _build_moonstone_ruins(terrain_fn: Callable) -> void:
	var rc := Vector3(-18.0, 0.0, -12.0)
	rc.y = terrain_fn.call(rc.x, rc.z)
	var mat_stone := _psx_mat(dais_base_tex, Color(0.76, 0.80, 0.88))
	var mat_runes := _psx_mat(stone_tex, Color(0.84, 0.88, 0.96))
	var mat_cryst := StandardMaterial3D.new()
	mat_cryst.albedo_color = Color(0.55, 0.88, 1.0)
	mat_cryst.emission_enabled = true
	mat_cryst.emission = Color(0.38, 0.78, 1.0)
	mat_cryst.emission_energy_multiplier = 2.4
	mat_cryst.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Stone circle floor + central altar
	_add_cylinder(self, rc + Vector3(0.0, -0.20, 0.0), 3.1, 3.3, 0.70, 14, mat_stone, false)
	_add_ramp(rc, Vector2(3.8, 3.8), Vector2(3.0, 3.0), -0.12, 0.15, 14)
	_add_box(self, rc + Vector3(0.0, 0.45, 0.0), Vector3(0.95, 0.75, 0.95), mat_runes, Vector3.ZERO, true)

	# Hovering glowing Moon Crystal
	crystal_node = Node3D.new()
	crystal_node.position = rc + Vector3(0.0, 1.35, 0.0)
	add_child(crystal_node)
	_add_box(crystal_node, Vector3.ZERO, Vector3(0.28, 0.46, 0.28), mat_cryst, Vector3(25.0, 45.0, 25.0), false)
	var clight := OmniLight3D.new()
	clight.light_color = Color(0.45, 0.82, 1.0)
	clight.light_energy = 1.6
	clight.omni_range = 7.5
	crystal_node.add_child(clight)

	# 6 Standing Monoliths around the circle (with full collision)
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for k in range(6):
		var ang := k * TAU / 6.0 + 0.92
		var mx := rc.x + cos(ang) * 2.65
		var mz := rc.z + sin(ang) * 2.65
		var my: float = terrain_fn.call(mx, mz)
		var mh := rng.randf_range(2.1, 3.2)
		_add_box(self, Vector3(mx, my + mh * 0.5 - 0.2, mz), Vector3(0.55, mh, 0.42), mat_stone, Vector3(rng.randf_range(-5.0, 5.0), rad_to_deg(-ang), rng.randf_range(-5.0, 5.0)), true)


func _build_lookout_terrace(terrain_fn: Callable) -> void:
	var lc := Vector3(0.0, 0.0, 16.0)
	lc.y = terrain_fn.call(lc.x, lc.z)
	var mat_stone := _psx_mat(dais_base_tex, Color(0.80, 0.84, 0.88))
	var mat_tile := _psx_mat(tile_tex, Color(0.88, 0.92, 0.96))
	var mat_wood := _psx_mat(wood_tex, Color(0.75, 0.66, 0.56))
	var mat_iron := _psx_mat(dais_base_tex, Color(0.28, 0.30, 0.36))
	var mat_glow := StandardMaterial3D.new()
	mat_glow.albedo_color = Color(1.0, 0.88, 0.56)
	mat_glow.emission_enabled = true
	mat_glow.emission = Color(1.0, 0.82, 0.42)
	mat_glow.emission_energy_multiplier = 2.0
	mat_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Terrace platform
	_add_box(self, lc + Vector3(0.0, -0.15, 0.0), Vector3(4.2, 0.70, 3.4), mat_stone, Vector3.ZERO, false)
	_add_box(self, lc + Vector3(0.0, 0.22, 0.0), Vector3(4.0, 0.08, 3.2), mat_tile, Vector3.ZERO, false)
	_add_ramp(lc, Vector2(2.7, 2.3), Vector2(2.0, 1.6), -0.10, 0.26, 4)

	# Wooden parapet railings (con varco centrale dove arriva il sentiero)
	for half_x: float in [-1.40, 1.40]:
		_add_box(self, lc + Vector3(half_x, 0.75, -1.50), Vector3(1.10, 0.10, 0.10), mat_wood, Vector3.ZERO, true)
	for rx: float in [-1.85, -0.85, 0.85, 1.85]:
		_add_box(self, lc + Vector3(rx, 0.52, -1.50), Vector3(0.12, 0.60, 0.12), mat_wood, Vector3.ZERO, true)
	for side_x in [-1.90, 1.90]:
		_add_box(self, lc + Vector3(side_x, 0.75, 0.0), Vector3(0.10, 0.10, 3.0), mat_wood, Vector3.ZERO, true)
		_add_box(self, lc + Vector3(side_x, 0.52, 0.0), Vector3(0.12, 0.60, 0.12), mat_wood, Vector3.ZERO, true)
		_add_box(self, lc + Vector3(side_x, 0.52, 1.42), Vector3(0.12, 0.60, 0.12), mat_wood, Vector3.ZERO, true)

	# Wooden lookout bench + lantern
	_add_box(self, lc + Vector3(0.0, 0.68, 0.85), Vector3(1.65, 0.08, 0.52), mat_wood, Vector3.ZERO, true)
	for leg_x: float in [-0.72, 0.72]:
		_add_box(self, lc + Vector3(leg_x, 0.45, 0.85), Vector3(0.10, 0.40, 0.44), mat_wood, Vector3.ZERO, false)
	_add_box(self, lc + Vector3(0.0, 0.98, 1.08), Vector3(1.65, 0.46, 0.08), mat_wood, Vector3.ZERO, true)
	_add_lantern_post(lc + Vector3(1.75, 0.26, -1.35), mat_wood, mat_iron, mat_glow)


func _build_glowing_mushrooms(terrain_fn: Callable) -> void:
	var mat_stem := _psx_mat(_make_solid_texture(Color(0.86, 0.88, 0.92)))
	var mat_cap := StandardMaterial3D.new()
	mat_cap.albedo_color = Color(0.45, 0.88, 0.95)
	mat_cap.emission_enabled = true
	mat_cap.emission = Color(0.32, 0.80, 0.92)
	mat_cap.emission_energy_multiplier = 1.4
	mat_cap.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var rng := RandomNumberGenerator.new()
	rng.seed = 808
	for _i in range(28):
		var ang := rng.randf_range(0.0, TAU)
		var rad := rng.randf_range(8.5, 24.0)
		var x := cos(ang) * rad
		var z := sin(ang) * rad
		if Vector2(x - sanctuary_center.x, z - sanctuary_center.z).length() < 4.5:
			continue
		if not Layout.is_free(x, z, 0.4):
			continue
		var y: float = terrain_fn.call(x, z)
		for m in range(rng.randi_range(2, 3)):
			var mx := x + rng.randf_range(-0.22, 0.22)
			var mz := z + rng.randf_range(-0.22, 0.22)
			var my: float = terrain_fn.call(mx, mz)
			var h := rng.randf_range(0.08, 0.16)
			var st_mi := _add_cylinder(self, Vector3(mx, my + h * 0.5, mz), 0.015, 0.022, h, 5, mat_stem, false)
			var cap_mi := _add_cylinder(self, Vector3(mx, my + h + 0.015, mz), 0.025, 0.065, 0.04, 6, mat_cap, false)
			st_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cap_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			st_mi.visibility_range_end = 30.0
			cap_mi.visibility_range_end = 30.0


func _build_butterflies(center: Vector3) -> void:
	var mat_wing := _psx_mat(_make_solid_texture(Color(0.14, 0.11, 0.20)))
	for i in range(2):
		var root := Node3D.new()
		root.position = center + Vector3((i - 0.5) * 0.7, 0.0, 0.0)
		add_child(root)
		for side in [-1.0, 1.0]:
			var wing := _add_box(root, Vector3(side * 0.045, 0.0, 0.0), Vector3(0.08, 0.008, 0.10), mat_wing, Vector3.ZERO, false)
			wing.rotation_degrees.z = side * 20.0
		butterflies.append(root)


func _process(delta: float) -> void:
	butter_time += delta
	if crystal_node:
		crystal_node.rotation.y += delta * 0.9
		crystal_node.position.y += sin(butter_time * 2.2) * delta * 0.12
	if boat_node:
		boat_node.position.y = boat_base_y + sin(butter_time * 1.4) * 0.035
		boat_node.rotation.z = sin(butter_time * 1.1) * 0.035
	for i in range(butterflies.size()):
		var b := butterflies[i]
		var t := butter_time * 1.4 + i * 2.5
		b.position = sanctuary_center + Vector3(sin(t * 0.7) * 0.85, 1.25 + sin(t * 1.9) * 0.22, cos(t * 0.5) * 0.65)
		b.rotation.y = atan2(cos(t * 0.7) * 0.7, -sin(t * 0.5) * 0.5)
		var flap := sin(butter_time * 14.0 + i * 1.7) * 38.0
		if b.get_child_count() >= 2:
			b.get_child(0).rotation_degrees.z = -flap
			b.get_child(1).rotation_degrees.z = flap

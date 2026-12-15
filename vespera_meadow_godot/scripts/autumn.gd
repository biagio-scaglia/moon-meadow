extends "res://scripts/kaykit_props.gd"
# Il Bosco delle Foglie: la seconda zona, d'autunno. Pini arancioni e gialli (KayKit, CC0),
# erba ocra, un tappeto di foglie, foglie che cadono, l'orto delle zucche, lanterne, una panchina
# al tramonto, l'altalena sotto il grande pino e i mucchi di foglie in cui tuffarsi (più avanti).
# Ci si arriva dall'arco a ovest della radura, ma solo mano nella mano: è un posto per due.
# La mappa sta in autumn_layout.gd; cielo e luci cambiano con sky.set_zone().

const Zone = preload("res://scripts/autumn_layout.gd")
const Util = preload("res://scripts/util.gd")

const TERRAIN_RES: int = 42
const MASK_RES: int = 256
const GRASS_COUNT: int = 2800
const LEAF_COUNT: int = 3400
const GATE_REACH: float = 1.5   # quanto vicino all'arco si passa

var main: Node3D
var rng := RandomNumberGenerator.new()
var grass_mat: ShaderMaterial
var leaf_tex: ImageTexture
var falling: CPUParticles3D
var swing_pivot: Node3D
var veils: Array[MeshInstance3D] = []
var in_autumn: bool = false
var traveling: bool = false
var gate_warned: bool = false
var fade: ColorRect


func setup(main_node: Node3D) -> void:
	main = main_node
	rng.seed = 2024
	terrain_fn = Callable(main, "terrain_height")
	material = ShaderMaterial.new()
	material.shader = load("res://shaders/psx_terrain.gdshader")
	material.set_shader_parameter("albedo_tex", load(DIR + "halloweenbits_texture.png"))
	material.set_shader_parameter("tint_color", Color(1.0, 0.93, 0.86))
	body = StaticBody3D.new()
	add_child(body)
	leaf_tex = _make_leaf_texture()
	_build_ground()
	_build_grass()
	_build_leaf_carpet()
	_build_trees()
	_build_patch()
	_build_lanterns()
	_build_bench()
	_build_piles()
	_build_swing()
	_build_gates()
	_flush()
	_build_bushes()
	_build_falling_leaves()
	_build_animals()
	_build_fade()


func _w(p: Vector2) -> Vector2:
	return Zone.to_world(p)


# ---------------------------------------------------------------- terreno
func _build_ground() -> void:
	var half := Zone.SIZE * 0.5
	var step := Zone.SIZE / float(TERRAIN_RES)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/psx_ground.gdshader")
	var tex := Util.load_texture("res://assets/psx_forest/PSX_ForestGround_Tex/PSX_Seamless_ForestDryGround_128px.png")
	var tint := Color(1.0, 0.74, 0.50)
	if tex == null:
		tex = Util.load_texture("res://assets/textures/tiny_texture_pack_2/Dirt/Dirt_05-128x128.png")
		tint = Color(1.0, 0.72, 0.48)
	var gravel := Util.load_texture("res://assets/psx_forest/PSX_ForestGround_Tex/PSX_Seamless_ForestEarthGround_128px.png")
	if gravel == null:
		gravel = Util.load_texture("res://assets/textures/tiny_texture_pack_2/Dirt/Dirt_01-128x128.png")
	mat.set_shader_parameter("albedo_tex", tex)
	mat.set_shader_parameter("tint_color", tint)
	mat.set_shader_parameter("path_tex", gravel)
	mat.set_shader_parameter("path_tint", Color(0.95, 0.74, 0.56))
	mat.set_shader_parameter("path_mask", _make_path_mask())
	mat.set_shader_parameter("map_size", Zone.SIZE)
	mat.set_shader_parameter("map_center", Zone.ORIGIN)

	var faces := PackedVector3Array()
	var chunk := 14
	for cz in range(0, TERRAIN_RES, chunk):
		for cx in range(0, TERRAIN_RES, chunk):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for gz in range(cz, mini(cz + chunk, TERRAIN_RES)):
				for gx in range(cx, mini(cx + chunk, TERRAIN_RES)):
					var corners: Array[Vector2i] = [Vector2i(gx, gz), Vector2i(gx + 1, gz), Vector2i(gx + 1, gz + 1), Vector2i(gx, gz + 1)]
					for k: int in [0, 1, 2, 0, 2, 3]:
						var c := corners[k]
						var x := Zone.ORIGIN.x - half + c.x * step
						var z := Zone.ORIGIN.y - half + c.y * step
						var v := Vector3(x, Zone.height(x, z), z)
						# più scuro sotto i pini lontani, più caldo nella radura
						var d := Zone.to_local(x, z).length()
						var col := Color(1.0, 1.0, 1.0).lerp(Color(0.62, 0.48, 0.46), smoothstep(14.0, 34.0, d))
						st.set_color(col)
						st.set_uv(Vector2(c) * 1.2)
						st.set_normal(_normal(x, z))
						st.add_vertex(v)
						faces.append(v)
			var mi := MeshInstance3D.new()
			mi.mesh = st.commit()
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
	var ground := StaticBody3D.new()
	ground.add_to_group("terrain")
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	cs.shape = shape
	ground.add_child(cs)
	# confine circolare dentro i pini
	var segments := 30
	for i in range(segments):
		var ang := i * TAU / float(segments)
		var wcs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(TAU * Zone.PLAY_RADIUS / segments + 0.6, 30.0, 1.0)
		wcs.shape = box
		var at := Vector3(sin(ang), 0.0, cos(ang)) * (Zone.PLAY_RADIUS + 0.5)
		wcs.position = Vector3(Zone.ORIGIN.x + at.x, 8.0, Zone.ORIGIN.y + at.z)
		wcs.rotation.y = ang
		ground.add_child(wcs)
	add_child(ground)


func _normal(x: float, z: float) -> Vector3:
	var e := 0.6
	return Vector3(Zone.height(x - e, z) - Zone.height(x + e, z), 2.0 * e, Zone.height(x, z - e) - Zone.height(x, z + e)).normalized()


func _make_path_mask() -> ImageTexture:
	var img := Image.create(MASK_RES, MASK_RES, false, Image.FORMAT_L8)
	var px := Zone.SIZE / float(MASK_RES)
	for y in range(MASK_RES):
		for x in range(MASK_RES):
			var p := Vector2(x + 0.5, y + 0.5) * px - Vector2.ONE * Zone.SIZE * 0.5
			var w := _w(p)
			var d := Zone.path_dist(w.x, w.y)
			var v := clampf(0.5 + (Zone.PATH_HALF_WIDTH - d) / 0.7, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v, v))
	return ImageTexture.create_from_image(img)


# ---------------------------------------------------------------- erba e foglie
func _build_grass() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in range(3):
		var ang := b * TAU / 3.0 + 0.25
		var ca := cos(ang)
		var sa := sin(ang)
		var o := Vector3(ca, 0.0, sa) * 0.03
		var t := Vector3(-sa, 0.0, ca)
		var p0l := o - t * 0.032
		var p0r := o + t * 0.032
		var p1l := o + Vector3(ca, 0.0, sa) * 0.03 - t * 0.02 + Vector3(0.0, 0.17, 0.0)
		var p1r := o + Vector3(ca, 0.0, sa) * 0.03 + t * 0.02 + Vector3(0.0, 0.17, 0.0)
		var p2 := o + Vector3(ca, 0.0, sa) * 0.09 + Vector3(0.0, 0.34, 0.0)
		var root := Color(0.42, 0.26, 0.14)
		var mid := Color(0.80, 0.56, 0.26)
		var tip := Color(1.0, 0.82, 0.46)
		for tri: Array in [[p0l, root, p0r, root, p1r, mid], [p0l, root, p1r, mid, p1l, mid], [p1l, mid, p1r, mid, p2, tip]]:
			for k in range(3):
				st.set_color(tri[k * 2 + 1])
				st.add_vertex(tri[k * 2])
	st.generate_normals()
	var tuft := st.commit()
	grass_mat = ShaderMaterial.new()
	grass_mat.shader = load("res://shaders/grass_sway.gdshader")
	grass_mat.set_shader_parameter("tip_color", Vector3(1.0, 0.80, 0.42))
	tuft.surface_set_material(0, grass_mat)
	var cells := {}
	var placed := 0
	var tries := 0
	while placed < GRASS_COUNT and tries < GRASS_COUNT * 6:
		tries += 1
		var a := rng.randf() * TAU
		var r := 0.5 + pow(rng.randf(), 0.75) * (Zone.PLAY_RADIUS + 3.0)
		var w := _w(Vector2(cos(a), sin(a)) * r)
		if not Zone.is_free(w.x, w.y, 0.1):
			continue
		placed += 1
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(rng.randf_range(0.9, 1.5), rng.randf_range(0.6, 1.3), rng.randf_range(0.9, 1.5)))
		var col := Color.from_hsv(rng.randf_range(0.05, 0.12), rng.randf_range(0.5, 0.75), rng.randf_range(0.6, 0.92))
		_cell_add(cells, Transform3D(basis, Vector3(w.x, Zone.height(w.x, w.y) - 0.02, w.y)), col)
	_commit_cells(cells, tuft, 34.0)


# Una foglia in pixel: acero stilizzato a 12x12, ritagliato
func _make_leaf_texture() -> ImageTexture:
	var rows := [
		"......#.....",
		".....###....",
		"..#..###..#.",
		"..##.###.##.",
		"..#########.",
		"#.#########.#",
		"############",
		".##########.",
		"..########..",
		"....####....",
		".....##.....",
		".....#......",
	]
	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	for y in range(12):
		var row: String = rows[y]
		for x in range(12):
			if x < row.length() and row[x] == "#":
				var vein := 0.82 if x == 5 or x == 6 else 1.0
				img.set_pixel(x, y, Color(vein, vein, vein, 1.0))
	return ImageTexture.create_from_image(img)


func _leaf_material(billboard: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = leaf_tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _leaf_color() -> Color:
	var pick := rng.randf()
	if pick < 0.38:
		return Color.from_hsv(rng.randf_range(0.04, 0.08), 0.85, rng.randf_range(0.75, 0.95))   # arancio
	if pick < 0.62:
		return Color.from_hsv(rng.randf_range(0.0, 0.03), 0.8, rng.randf_range(0.62, 0.85))     # rosso
	if pick < 0.84:
		return Color.from_hsv(rng.randf_range(0.10, 0.14), 0.8, rng.randf_range(0.85, 1.0))     # giallo
	return Color.from_hsv(rng.randf_range(0.05, 0.08), 0.6, rng.randf_range(0.38, 0.52))        # secca


# Il tappeto di foglie: più fitto ai bordi dei sentieri e sotto i pini, mai sopra i luoghi
func _build_leaf_carpet() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.22, 0.22)
	quad.orientation = PlaneMesh.FACE_Y
	quad.material = _leaf_material(false)
	var cells := {}
	var placed := 0
	var tries := 0
	while placed < LEAF_COUNT and tries < LEAF_COUNT * 6:
		tries += 1
		var a := rng.randf() * TAU
		var r := pow(rng.randf(), 0.6) * (Zone.PLAY_RADIUS + 2.0)
		var w := _w(Vector2(cos(a), sin(a)) * r)
		var on_path := Zone.path_dist(w.x, w.y) < Zone.PATH_HALF_WIDTH
		if on_path and rng.randf() < 0.75:
			continue   # sul sentiero ne restano poche, calpestate
		placed += 1
		var basis := Basis(Vector3.UP, rng.randf() * TAU).rotated(Vector3(1, 0, 0), rng.randf_range(-0.25, 0.25))
		basis = basis.scaled(Vector3.ONE * rng.randf_range(0.7, 1.4))
		_cell_add(cells, Transform3D(basis, Vector3(w.x, Zone.height(w.x, w.y) + 0.03, w.y)), _leaf_color())
	_commit_cells(cells, quad, 30.0)


func _cell_add(cells: Dictionary, xf: Transform3D, col: Color) -> void:
	var key := Vector2i(floori(xf.origin.x / 12.0), floori(xf.origin.z / 12.0))
	if not cells.has(key):
		cells[key] = []
	cells[key].append([xf, col])


func _commit_cells(cells: Dictionary, mesh: Mesh, reach: float) -> void:
	for key: Vector2i in cells:
		var list: Array = cells[key]
		var origin := Vector3((key.x + 0.5) * 12.0, 0.0, (key.y + 0.5) * 12.0)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in range(list.size()):
			var xf: Transform3D = list[i][0]
			xf.origin -= origin
			mm.set_instance_transform(i, xf)
			mm.set_instance_color(i, list[i][1])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.position = origin
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = reach
		add_child(mmi)


# ---------------------------------------------------------------- alberi e luoghi
func _build_trees() -> void:
	var kinds := ["tree_pine_orange_large", "tree_pine_orange_medium", "tree_pine_yellow_large", "tree_pine_yellow_medium",
		"tree_pine_orange_small", "tree_pine_yellow_small"]
	# la corona di pini che chiude il bosco
	var count := 0
	var tries := 0
	while count < 90 and tries < 900:
		tries += 1
		var a := rng.randf() * TAU
		var r := rng.randf_range(Zone.PLAY_RADIUS - 6.0, Zone.PLAY_RADIUS + 9.0)
		var p := Vector2(cos(a), sin(a)) * r
		if p.distance_to(Zone.GATE) < 4.5:
			continue
		var w := _w(p)
		put(kinds[rng.randi() % 4], w.x, w.y, rng.randf() * 360.0, rng.randf_range(1.3, 2.0), "trunk" if r < Zone.PLAY_RADIUS + 1.0 else "")
		count += 1
	# boschetti dentro, a gruppi, lasciando liberi sentieri e luoghi
	for g in range(12):
		var spot := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(8.0, Zone.PLAY_RADIUS - 7.0)
		for k in range(rng.randi_range(2, 4)):
			var p: Vector2 = spot + Vector2(rng.randf_range(-2.4, 2.4), rng.randf_range(-2.4, 2.4))
			var w := _w(p)
			if not Zone.is_free(w.x, w.y, 1.4):
				continue
			put(kinds[rng.randi() % kinds.size()], w.x, w.y, rng.randf() * 360.0, rng.randf_range(1.0, 1.6), "trunk")
	# qualche albero spoglio, per contrasto
	for p: Vector2 in [Vector2(16.0, -12.0), Vector2(-17.0, 8.0), Vector2(9.0, 17.5)]:
		var w := _w(p)
		put("tree_dead_medium", w.x, w.y, rng.randf() * 360.0, 1.2, "trunk")
	# il grande pino dell'altalena
	var t := _w(Zone.BIG_TREE)
	put("tree_pine_orange_large", t.x, t.y, 30.0, 2.8, "trunk")


func _build_patch() -> void:
	var r: Rect2 = Zone.PATCH
	var seg := 2.0
	# recinto con l'ingresso a nord-ovest, dove arriva il sentiero
	for i in range(4):
		var t := seg * (i + 0.5)
		var top := _w(Vector2(r.position.x + t, r.position.y))
		var bottom := _w(Vector2(r.position.x + t, r.end.y))
		put("fence", top.x, top.y, 0.0, 1.0, "box")
		if i != 0:
			put("fence", bottom.x, bottom.y, 0.0, 1.0, "box")
	for i in range(4):
		var t := 1.75 * (i + 0.5)
		var right := _w(Vector2(r.end.x, r.position.y + t))
		put("fence", right.x, right.y, 90.0, 1.0, "box")
		if i < 3:
			var left := _w(Vector2(r.position.x, r.position.y + t))
			put("fence_broken" if i == 1 else "fence", left.x, left.y, 90.0, 1.0, "box")
	# file di zucche, con qualche zucca-lanterna accesa
	var kinds := ["pumpkin_orange", "pumpkin_yellow", "pumpkin_orange_small", "pumpkin_yellow_small"]
	for row in range(3):
		for col in range(4):
			var p := r.position + Vector2(1.3 + col * 1.8, 1.4 + row * 2.0) + Vector2(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3))
			var w := _w(p)
			if (row + col) % 4 == 1:
				var jack := put("pumpkin_orange_jackolantern" if col % 2 == 0 else "pumpkin_yellow_jackolantern", w.x, w.y, rng.randf() * 360.0, 0.9, "box")
				_light(jack + Vector3(0.0, 0.6, 0.0), Color(1.0, 0.52, 0.15), 0.9, 3.4)
			else:
				put(kinds[rng.randi() % kinds.size()], w.x, w.y, rng.randf() * 360.0, rng.randf_range(0.8, 1.15))


func _build_lanterns() -> void:
	var spots := [Vector2(1.6, 18.5), Vector2(-1.7, 13.0), Vector2(1.5, 7.2), Vector2(-2.2, -2.6), Vector2(-5.0, -7.8),
		Vector2(3.6, -3.4), Vector2(9.2, 6.2), Vector2(-6.6, 9.4)]
	for i in range(spots.size()):
		var w := _w(spots[i])
		var p := put("post_lantern", w.x, w.y, rng.randf() * 360.0, 1.0, "trunk")
		_light(p + Vector3(0.0, 1.75, 0.0), Color(1.0, 0.64, 0.28), 1.1, 5.0)


func _build_bench() -> void:
	var w := _w(Zone.BENCH)
	put("bench_decorated", w.x, w.y, 90.0, 1.2, "box")
	var j := _w(Zone.BENCH + Vector2(0.4, 1.6))
	var jack := put("pumpkin_orange_jackolantern", j.x, j.y, -90.0, 0.7, "box")
	_light(jack + Vector3(0.0, 0.5, 0.0), Color(1.0, 0.55, 0.2), 0.7, 3.0)


# Mucchi di foglie: una cupola bassa ricoperta di foglie (ci si tufferà più avanti)
func _build_piles() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.24, 0.24)
	quad.material = _leaf_material(false)
	var cells := {}
	for c: Vector2 in Zone.PILES:
		var w := _w(c)
		var base := Vector3(w.x, Zone.height(w.x, w.y), w.y)
		var mound := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 1.0
		sphere.height = 0.9
		sphere.radial_segments = 10
		sphere.rings = 5
		mound.mesh = sphere
		mound.material_override = _flat_mat(Color(0.55, 0.24, 0.10))
		mound.position = base + Vector3(0.0, 0.05, 0.0)
		mound.scale = Vector3(1.0, 0.8, 1.0)
		add_child(mound)
		for i in range(320):
			var a := rng.randf() * TAU
			var r := sqrt(rng.randf()) * 1.05
			var y := sqrt(maxf(0.0, 1.0 - r * r)) * 0.36 + 0.06
			var n := Vector3(cos(a) * r, 0.9, sin(a) * r).normalized()
			var basis := Basis(Quaternion(Vector3.FORWARD, n)).rotated(n, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.5))
			_cell_add(cells, Transform3D(basis, base + Vector3(cos(a) * r, y + 0.05, sin(a) * r)), _leaf_color())
	_commit_cells(cells, quad, 40.0)


# L'altalena per due: un telaio di legno, due corde e una seduta larga che dondola piano col vento
func _build_swing() -> void:
	var w := _w(Zone.SWING)
	var base := Vector3(w.x, Zone.height(w.x, w.y), w.y)
	var root := Node3D.new()
	root.position = base
	root.rotation.y = deg_to_rad(35.0)   # guarda verso la radura delle foglie
	add_child(root)
	var wood := _flat_mat(Color(0.48, 0.30, 0.18))
	var rope := _flat_mat(Color(0.86, 0.76, 0.58))
	var seat_mat := _flat_mat(Color(0.62, 0.40, 0.24))
	var height := 2.5
	for side: float in [-1.0, 1.0]:
		for lean: float in [-1.0, 1.0]:
			var post := _box(Vector3(0.12, height + 0.2, 0.12), wood)
			post.position = Vector3(side * 1.05, height * 0.5, lean * 0.42)
			post.rotation.x = lean * -0.33
			root.add_child(post)
	var beam := _box(Vector3(2.5, 0.16, 0.16), wood)
	beam.position = Vector3(0.0, height, 0.0)
	root.add_child(beam)
	_collider(base + Vector3(0.0, 1.2, 0.0) + Basis(Vector3.UP, root.rotation.y) * Vector3(-1.05, 0.0, 0.0), Vector3(0.3, 2.4, 1.0), rad_to_deg(root.rotation.y))
	_collider(base + Vector3(0.0, 1.2, 0.0) + Basis(Vector3.UP, root.rotation.y) * Vector3(1.05, 0.0, 0.0), Vector3(0.3, 2.4, 1.0), rad_to_deg(root.rotation.y))
	swing_pivot = Node3D.new()
	swing_pivot.position = Vector3(0.0, height - 0.06, 0.0)
	root.add_child(swing_pivot)
	var drop := height - 0.62
	for side: float in [-0.62, 0.62]:
		var r := _box(Vector3(0.035, drop, 0.035), rope)
		r.position = Vector3(side, -drop * 0.5, 0.0)
		swing_pivot.add_child(r)
	var seat := _box(Vector3(1.45, 0.07, 0.42), seat_mat)
	seat.position = Vector3(0.0, -drop, 0.0)
	swing_pivot.add_child(seat)


func _flat_mat(color: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/psx_prop.gdshader")
	m.set_shader_parameter("albedo_color", color)
	return m


func _box(size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	return mi


# ---------------------------------------------------------------- cespugli (pacchetto esterno, se c'è)
func _build_bushes() -> void:
	var dir := "res://assets/esterni/bushes/bushes_autumn/"
	var names := ["bush_overgrown_autumn", "bush_full_overgrown_autumn", "bush_tall_full_overgrown_autumn",
		"bush_long_full_overgrown_autumn", "bush_tall_overgrown_autumn", "bush_long_overgrown_autumn"]
	var kinds: Array[PackedScene] = []
	for n: String in names:
		if ResourceLoader.exists(dir + n + ".glb"):
			kinds.append(load(dir + n + ".glb"))
	if kinds.is_empty():
		return
	# extra_props.gd sa già appoggiarli al terreno e dar loro lo shader PSX
	var placer: Node3D = load("res://scripts/extra_props.gd").new()
	placer.name = "AutumnBushes"
	add_child(placer)
	placer.main = main
	for c in range(20):
		var spot := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(5.0, Zone.PLAY_RADIUS - 2.0)
		for k in range(rng.randi_range(1, 3)):
			var p: Vector2 = spot + Vector2(rng.randf_range(-1.3, 1.3), rng.randf_range(-1.3, 1.3))
			var w := _w(p)
			if Zone.is_free(w.x, w.y, 0.9):
				var bush: Node3D = placer._place(kinds[rng.randi() % kinds.size()].instantiate(), w, rng.randf() * TAU, rng.randf_range(1.1, 1.5))
				# la texture d'autunno da sola è color paglia: la scaldiamo verso il rame
				var warm := Color.from_hsv(rng.randf_range(0.03, 0.08), 0.55, 1.0)
				for mi: MeshInstance3D in bush.find_children("*", "MeshInstance3D", true, false):
					for i in range(mi.get_surface_override_material_count()):
						var sm := mi.get_surface_override_material(i) as ShaderMaterial
						if sm:
							sm.set_shader_parameter("albedo_color", warm)


# ---------------------------------------------------------------- foglie che cadono
func _build_falling_leaves() -> void:
	falling = CPUParticles3D.new()
	falling.local_coords = false
	falling.amount = 150
	falling.lifetime = 8.0
	falling.preprocess = 8.0
	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.16)
	quad.material = _leaf_material(true)
	falling.mesh = quad
	falling.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	falling.emission_box_extents = Vector3(13.0, 0.6, 13.0)
	falling.direction = Vector3(0.4, -1.0, 0.2)
	falling.spread = 35.0
	falling.initial_velocity_min = 0.2
	falling.initial_velocity_max = 0.6
	falling.gravity = Vector3(0.22, -0.55, 0.12)
	falling.angular_velocity_min = -140.0
	falling.angular_velocity_max = 140.0
	falling.angle_max = 360.0
	falling.scale_amount_min = 0.7
	falling.scale_amount_max = 1.4
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.95, 0.42, 0.12))
	ramp.set_color(1, Color(1.0, 0.82, 0.30))
	ramp.add_point(0.35, Color(0.82, 0.18, 0.10))
	ramp.add_point(0.7, Color(0.98, 0.62, 0.18))
	falling.color_initial_ramp = ramp
	falling.emitting = false
	add_child(falling)


# ---------------------------------------------------------------- animali
func _build_animals() -> void:
	var fauna: Node = main.get_node_or_null("Fauna")
	if fauna == null:
		return
	var herd := [["volpe", Vector2(-13.0, 1.0)], ["volpe", Vector2(14.0, -15.0)], ["cervo", Vector2(15.0, 14.0)],
		["cervo_reale", Vector2(-15.0, -4.0)]]
	for entry: Array in herd:
		fauna._spawn(entry[0], _w(entry[1]), rng)


# ---------------------------------------------------------------- gli archi
func _build_gates() -> void:
	_gate(Layout.WEST_GATE, 90.0, true)
	_gate(_w(Zone.GATE), 0.0, false)


# Arco con un velo di luce: dalla radura il velo è dorato (dietro c'è l'autunno), dal bosco è azzurro
func _gate(at: Vector2, yaw: float, from_meadow: bool) -> void:
	var size := 1.3
	var p := put("arch", at.x, at.y, yaw, size)
	# span: da un pilone all'altro; through: la direzione in cui si attraversa
	var span := Basis(Vector3.UP, deg_to_rad(yaw)) * Vector3(1.0, 0.0, 0.0)
	var through := Basis(Vector3.UP, deg_to_rad(yaw)) * Vector3(0.0, 0.0, 1.0)
	for side: float in [-1.5, 1.5]:
		_collider(p + span * side + Vector3(0.0, 1.8, 0.0), Vector3(0.5, 3.6, 0.5), yaw)
	var visitor := 1.0 if from_meadow else -1.0   # il lato da cui ci si avvicina
	for side: float in [-2.3, 2.3]:
		var q := p + span * side + through * 0.9 * visitor
		var jack := put("pumpkin_orange_jackolantern", q.x, q.z, yaw if from_meadow else yaw + 180.0, 0.8, "box")
		_light(jack + Vector3(0.0, 0.6, 0.0), Color(1.0, 0.55, 0.18), 0.9, 3.5)
	var veil := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2.4, 3.0)
	veil.mesh = quad
	var m := StandardMaterial3D.new()
	m.albedo_texture = _veil_texture(Color(1.0, 0.62, 0.24) if from_meadow else Color(0.62, 0.78, 1.0))
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	veil.material_override = m
	veil.position = p + Vector3(0.0, 1.55, 0.0)
	veil.rotation.y = deg_to_rad(yaw)
	add_child(veil)
	veils.append(veil)
	if from_meadow:
		# qualche foglia cade già davanti all'arco: dall'altra parte è autunno
		var leaves := CPUParticles3D.new()
		leaves.amount = 18
		leaves.lifetime = 4.0
		leaves.preprocess = 4.0
		var lq := QuadMesh.new()
		lq.size = Vector2(0.15, 0.15)
		lq.material = _leaf_material(true)
		leaves.mesh = lq
		leaves.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		leaves.emission_box_extents = Vector3(1.6, 0.2, 1.6)
		leaves.gravity = Vector3(0.1, -0.5, 0.0)
		leaves.angular_velocity_min = -120.0
		leaves.angular_velocity_max = 120.0
		leaves.angle_max = 360.0
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.95, 0.42, 0.12))
		ramp.set_color(1, Color(1.0, 0.82, 0.30))
		leaves.color_initial_ramp = ramp
		leaves.position = p + Vector3(0.0, 3.4, 0.0)
		add_child(leaves)


func _veil_texture(color: Color) -> ImageTexture:
	var w := 24
	var h := 30
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			var u := (x + 0.5) / float(w) * 2.0 - 1.0
			var v := (y + 0.5) / float(h)
			var edge := 1.0 - smoothstep(0.55, 1.0, absf(u))
			var a := edge * lerpf(0.15, 0.55, v) * (0.8 + 0.2 * sin(y * 1.7 + x * 0.6))
			img.set_pixel(x, y, Color(color.r, color.g, color.b, clampf(a, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


func _build_fade() -> void:
	fade = ColorRect.new()
	fade.anchor_right = 1.0
	fade.anchor_bottom = 1.0
	fade.color = Color(0.06, 0.03, 0.05, 0.0)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main.hud.add_child(fade)


# ---------------------------------------------------------------- passaggio
func _physics_process(_delta: float) -> void:
	if traveling or main.opening_active:
		return
	var hero: CharacterBody3D = main.controlled()
	var at := Vector2(hero.global_position.x, hero.global_position.z)
	var gate := _w(Zone.GATE) if in_autumn else Layout.WEST_GATE
	if at.distance_to(gate) > GATE_REACH:
		gate_warned = false
		return
	var couple: Node = main.get_node_or_null("Couple")
	if couple and couple.holding:
		_travel(not in_autumn)
	elif not gate_warned:
		gate_warned = true
		main.get_node("Interactions")._say("L'arco si apre solo per due: prendetevi per mano (G).")


func _travel(to_autumn: bool) -> void:
	traveling = true
	var t := create_tween()
	t.tween_property(fade, "color:a", 1.0, 0.5)
	t.tween_callback(func() -> void:
		in_autumn = to_autumn
		# si arriva qualche passo oltre l'arco, rivolti verso il nuovo posto
		var arrive := _w(Zone.ARRIVAL) if to_autumn else Layout.WEST_GATE + Vector2(2.8, 0.0)
		var facing := PI if to_autumn else PI * 0.5
		var leader: CharacterBody3D = main.controlled()
		var other: CharacterBody3D = main.knight if leader == main.player_node else main.player_node
		var left := Vector3(cos(facing), 0.0, -sin(facing))
		var side := 1.0 if leader == main.player_node else -1.0   # lei sta sempre alla sinistra di lui
		leader.global_position = Vector3(arrive.x, main.terrain_height(arrive.x, arrive.y) + 0.1, arrive.y)
		var o := leader.global_position - left * 0.62 * side
		other.global_position = Vector3(o.x, main.terrain_height(o.x, o.z) + 0.1, o.z)
		for h: CharacterBody3D in [leader, other]:
			h.velocity = Vector3.ZERO
			h.visual_root.rotation.y = facing
			h.yaw = facing + PI
		main.sky.set_zone("autunno" if to_autumn else "radura")
		falling.emitting = to_autumn
		main.get_node("Interactions")._say("Il Bosco delle Foglie: foglie che cadono, zucche accese, e voi due." if to_autumn else "Di nuovo nella radura, sotto la luna.")
	)
	t.tween_interval(0.15)
	t.tween_property(fade, "color:a", 0.0, 0.8)
	t.tween_callback(func() -> void: traveling = false)


func _process(delta: float) -> void:
	super._process(delta)
	var hero: Node3D = main.controlled()
	if grass_mat:
		grass_mat.set_shader_parameter("player_pos", hero.global_position)
	if falling and in_autumn:
		falling.global_position = hero.global_position + Vector3(0.0, 7.0, 0.0)
	if swing_pivot:
		swing_pivot.rotation.x = sin(time * 1.1) * 0.06 + sin(time * 0.37) * 0.03
	for v: MeshInstance3D in veils:
		(v.material_override as StandardMaterial3D).albedo_color.a = 0.75 + 0.25 * sin(time * 2.2)

extends Node3D

const TERRAIN_SIZE: float = 140.0
const TERRAIN_RES: int = 72
const TERRAIN_CHUNK: int = 12  # celle per blocco
const GRASS_COUNT: int = 6500
const GRASS_RADIUS: float = 36.0
const VEG_CELL: float = 12.0
const MASK_RES: int = 384
const Layout = preload("res://scripts/map_layout.gd")
const MOTE_COUNT: int = 80
const LAKE_CENTER := Layout.LAKE_CENTER
const LAKE_RADIUS: float = Layout.LAKE_RADIUS
const LAKE_WATER_Y: float = 0.25
const Util = preload("res://scripts/util.gd")
const Autumn = preload("res://scripts/autumn_layout.gd")

var motes_mm: MultiMeshInstance3D = null
var mote_bases: Array[Vector4] = []
var grass_mat: ShaderMaterial = null
var player_node: Node3D = null
var hud: Node = null
var hint_label: Control = null   # l'etichetta "Esc · Menù" (menu.gd)
# i moduli (vedi sky.gd, opening.gd, heroes.gd)
var sky: Node3D
var opening: Node
var heroes: Node
# porte d'accesso di prima, così il resto del gioco non cambia
var is_day: bool:
	get: return sky.is_day
var opening_active: bool:
	get: return opening.opening_active
var knight: CharacterBody3D:
	get: return heroes.knight
var knight_active: bool:
	get: return heroes.knight_active
var time_acc: float = 0.0


func _ready() -> void:
	player_node = get_node_or_null("Player")
	hud = get_node_or_null("/root/Root/HUD")
	if hud == null:
		var layer := CanvasLayer.new()
		layer.layer = 10
		add_child(layer)
		hud = layer
	# il menù (Esc) e la sua etichetta nell'angolo, sopra a tutto nell'HUD
	var menu: Control = load("res://scripts/menu.gd").new()
	hud.add_child(menu)
	menu.setup(self)
	hint_label = menu.badge
	sky = _module("res://scripts/sky.gd", "Sky")
	sky.build()
	_build_terrain()
	_build_lake()
	_build_grass_blades()
	_build_motes()
	var garden_script: GDScript = load("res://scripts/garden_props.gd")
	var garden: Node3D = garden_script.new()
	garden.name = "Garden"
	add_child(garden)
	garden.build_garden(Callable(self, "terrain_height"))
	var props: Node3D = load("res://scripts/kaykit_props.gd").new()
	props.name = "KayKit"
	add_child(props)
	props.build(Callable(self, "terrain_height"))
	opening = _module("res://scripts/opening.gd", "Opening")
	opening.setup(self)
	heroes = _module("res://scripts/heroes.gd", "Heroes")
	heroes.setup(self)
	var interactions: Node3D = load("res://scripts/interactions.gd").new()
	interactions.name = "Interactions"
	add_child(interactions)
	interactions.setup(self)
	# cespugli e rocce dai pacchetti esterni, se ci sono (extra_props.gd)
	var extra: Node3D = load("res://scripts/extra_props.gd").new()
	extra.name = "ExtraProps"
	add_child(extra)
	extra.setup(self)
	# la coppia: mano nella mano e abbracci (couple.gd)
	var couple: Node = _module("res://scripts/couple.gd", "Couple")
	couple.setup(self)
	# animali della radura (fauna.gd): cervi, volpi, il cavallo bianco, lupi di notte
	var fauna: Node3D = load("res://scripts/fauna.gd").new()
	fauna.name = "Fauna"
	add_child(fauna)
	fauna.setup(self)
	# il Bosco delle Foglie, la seconda zona, e l'arco che ci porta (autumn.gd)
	var autumn: Node3D = load("res://scripts/autumn.gd").new()
	autumn.name = "Autumn"
	add_child(autumn)
	autumn.setup(self)
	var music: Node = load("res://scripts/music.gd").new()
	music.name = "Music"
	add_child(music)
	music.setup(player_node)
	if player_node and player_node.has_method("prewarm_effects"):
		player_node.prewarm_effects()
	_sweep_collisions()


# A mondo costruito: ogni oggetto alto rimasto senza collisione ne riceve una (collisions.gd)
func _sweep_collisions() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var added: int = preload("res://scripts/collisions.gd").sweep(self, Callable(self, "terrain_height"))
	print("collisioni automatiche aggiunte: ", added)


func _module(path: String, node_name: String) -> Node:
	var node: Node = load(path).new()
	node.name = node_name
	add_child(node)
	return node


func controlled() -> CharacterBody3D:
	return heroes.controlled()


func switch_character() -> void:
	heroes.switch_character()


func _toggle_day_night() -> void:
	sky.toggle_day_night()


func _end_opening_cutscene() -> void:
	opening.finish()


func _play_voice_blip(ch_code: int) -> void:
	opening._play_voice_blip(ch_code)


func lake_dist(x: float, z: float) -> float:
	return Layout.lake_dist(x, z)


func terrain_height(x: float, z: float) -> float:
	if Autumn.contains(x, z):   # il Bosco delle Foglie ha il suo terreno (autumn_layout.gd)
		return Autumn.height(x, z)
	var dist := sqrt(x * x + z * z)
	var flat := smoothstep(2.0, 9.0, dist)
	var roll := sin(x * 0.10 + 0.4) * cos(z * 0.09) * 1.45 + sin((x - z) * 0.055) * 1.85
	var rim := pow(clamp(dist / 64.0, 0.0, 1.6), 2.1) * 4.4
	var h := (roll + rim) * flat

	# Smoothly level sanctuary, ruins, and lookout plateaus so structures never clip or float
	var d_sanc := Vector2(x, z + 5.8).length()
	if d_sanc < 7.6:
		h = lerpf(h, 0.22, smoothstep(7.6, 3.8, d_sanc))

	var d_ruin := Vector2(x + 18.0, z + 12.0).length()
	if d_ruin < 7.4:
		h = lerpf(h, 0.95, smoothstep(7.4, 3.8, d_ruin))

	var d_look := Vector2(x, z - 16.0).length()
	if d_look < 7.2:
		h = lerpf(h, 1.45, smoothstep(7.2, 3.5, d_look))

	var d_cem := Layout.cemetery_dist(x, z)
	if d_cem < 4.5:
		h = lerpf(h, Layout.CEMETERY_HEIGHT, smoothstep(4.5, 0.5, d_cem))

	var ld := lake_dist(x, z)
	if ld < LAKE_RADIUS + 4.5:
		var rim_blend := smoothstep(LAKE_RADIUS + 4.5, LAKE_RADIUS + 1.2, ld)
		h = lerpf(h, maxf(h, LAKE_WATER_Y + 0.42), rim_blend)
		var basin := smoothstep(LAKE_RADIUS + 1.1, LAKE_RADIUS - 3.0, ld)
		h = lerpf(h, LAKE_WATER_Y - 1.35, basin)
	return h


func _terrain_vertex_color(x: float, z: float) -> Color:
	var dist := sqrt(x * x + z * z)
	var ld := lake_dist(x, z)
	var col := Color(1.0, 1.0, 1.0)
	# Subtle deep forest shadow & cool twilight rim
	var forest_ao := smoothstep(14.0, 42.0, dist)
	col = col.lerp(Color(0.56, 0.68, 0.72), forest_ao * 0.65)
	# Damp pebble/earth darkening near lake shore and lakebed
	if ld < LAKE_RADIUS + 2.4:
		var shore := smoothstep(LAKE_RADIUS + 2.4, LAKE_RADIUS - 0.8, ld)
		col = col.lerp(Color(0.42, 0.50, 0.48), shore * 0.78)
	# Soft warm glow in the clearing
	if dist < 11.0:
		col = col.lerp(Color(1.04, 1.04, 0.98), smoothstep(11.0, 3.0, dist) * 0.25)
	return col


func _load_pack_texture(rel_path: String) -> Texture2D:
	return Util.load_texture("res://assets/textures/tiny_texture_pack_2/" + rel_path)


func _make_grass_texture() -> ImageTexture:
	var s := 64
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in range(s):
		for x in range(s):
			var n := sin(x * 0.7 + y * 0.3) * 0.5 + cos(x * 1.9 - y * 1.3) * 0.5
			var blade := 1.0 if ((x * 13 + y * 29) % 11 == 0) else 0.0
			var r := (36.0 + n * 12.0 + blade * 18.0) / 255.0
			var g := (108.0 + n * 22.0 + blade * 32.0) / 255.0
			var b := (60.0 + n * 12.0 + blade * 12.0) / 255.0
			img.set_pixel(x, y, Color(r, g, b, 1.0))
	return ImageTexture.create_from_image(img)


func _terrain_normal(x: float, z: float) -> Vector3:
	var e := 0.6
	return Vector3(terrain_height(x - e, z) - terrain_height(x + e, z), 2.0 * e,
		terrain_height(x, z - e) - terrain_height(x, z + e)).normalized()


# Maschera dei sentieri (bianco = ghiaia), dipinta solo attorno a ogni segmento
func _make_path_mask() -> ImageTexture:
	var img := Image.create(MASK_RES, MASK_RES, false, Image.FORMAT_L8)
	var px := TERRAIN_SIZE / float(MASK_RES)
	var reach := Layout.PATH_HALF_WIDTH + 0.6
	for path: Array in Layout.PATHS:
		for i in range(path.size() - 1):
			var a: Vector2 = path[i]
			var b: Vector2 = path[i + 1]
			var lo := (a.min(b) - Vector2(reach, reach) + Vector2.ONE * TERRAIN_SIZE * 0.5) / px
			var hi := (a.max(b) + Vector2(reach, reach) + Vector2.ONE * TERRAIN_SIZE * 0.5) / px
			for y in range(int(lo.y), int(hi.y) + 1):
				for x in range(int(lo.x), int(hi.x) + 1):
					var p := Vector2(x + 0.5, y + 0.5) * px - Vector2.ONE * TERRAIN_SIZE * 0.5
					var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
					var v := clampf(0.5 + (Layout.PATH_HALF_WIDTH - d) / 0.7, 0.0, 1.0)
					if v > img.get_pixel(x, y).r:
						img.set_pixel(x, y, Color(v, v, v))
	return ImageTexture.create_from_image(img)


func _build_terrain() -> void:
	var half := TERRAIN_SIZE * 0.5
	var step := TERRAIN_SIZE / float(TERRAIN_RES)

	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/psx_ground.gdshader")
	var terrain_tex := Util.load_texture("res://assets/psx_forest/PSX_ForestGround_Tex/PSX_Seamless_WildForestGrass_128px.png")
	if terrain_tex == null:
		terrain_tex = _load_pack_texture("Dirt/Dirt_05-128x128.png")
	var tint := Color(0.74, 0.92, 0.82, 1.0)
	if terrain_tex == null:
		terrain_tex = _make_grass_texture()
		tint = Color(0.84, 1.0, 0.88, 1.0)
	var gravel_tex := Util.load_texture("res://assets/psx_forest/PSX_ForestGround_Tex/PSX_Seamless_ForestGravel_Ground_128px.png")
	if gravel_tex == null:
		gravel_tex = _load_pack_texture("Dirt/Dirt_01-128x128.png")
	mat.set_shader_parameter("albedo_tex", terrain_tex)
	mat.set_shader_parameter("tint_color", tint)
	mat.set_shader_parameter("path_tex", gravel_tex)
	mat.set_shader_parameter("path_mask", _make_path_mask())
	mat.set_shader_parameter("map_size", TERRAIN_SIZE)

	# A blocchi: ciò che è fuori vista non si disegna e ogni blocco ha le sue luci
	var faces := PackedVector3Array()
	for cz in range(0, TERRAIN_RES, TERRAIN_CHUNK):
		for cx in range(0, TERRAIN_RES, TERRAIN_CHUNK):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for gz in range(cz, cz + TERRAIN_CHUNK):
				for gx in range(cx, cx + TERRAIN_CHUNK):
					var corners: Array[Vector2i] = [Vector2i(gx, gz), Vector2i(gx + 1, gz), Vector2i(gx + 1, gz + 1), Vector2i(gx, gz + 1)]
					for k: int in [0, 1, 2, 0, 2, 3]:
						var c := corners[k]
						var x := -half + c.x * step
						var z := -half + c.y * step
						var v := Vector3(x, terrain_height(x, z), z)
						st.set_color(_terrain_vertex_color(x, z))
						st.set_uv(Vector2(c) * 0.6)
						st.set_normal(_terrain_normal(x, z))
						st.add_vertex(v)
						faces.append(v)
			var mi := MeshInstance3D.new()
			mi.mesh = st.commit()
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)

	# Collision so Vespera walks and jumps cleanly over the hills
	var sb := StaticBody3D.new()
	sb.add_to_group("terrain")
	var cs := CollisionShape3D.new()
	var ground := ConcavePolygonShape3D.new()
	ground.set_faces(faces)
	cs.shape = ground
	sb.add_child(cs)
	# Confine circolare dentro la fascia di bosco
	var segments := 36
	for i in range(segments):
		var ang := i * TAU / float(segments)
		var wcs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(TAU * Layout.PLAY_RADIUS / segments + 0.6, 30.0, 1.0)
		wcs.shape = box
		wcs.position = Vector3(sin(ang), 0.0, cos(ang)) * (Layout.PLAY_RADIUS + 0.5) + Vector3(0.0, 8.0, 0.0)
		wcs.rotation.y = ang
		sb.add_child(wcs)
	# Deep-water barrier so Vespera can walk the shore & pier without walking underwater
	var deep_cs := CollisionShape3D.new()
	var deep_cyl := CylinderShape3D.new()
	deep_cyl.radius = 5.35
	deep_cyl.height = 2.6
	deep_cs.shape = deep_cyl
	deep_cs.position = Vector3(18.8, LAKE_WATER_Y + 0.6, -16.2)
	sb.add_child(deep_cs)
	add_child(sb)


func _build_lake() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_x := 14.0
	var half_z := 12.0
	var res := 24
	var step_x := (half_x * 2.0) / float(res)
	var step_z := (half_z * 2.0) / float(res)
	for gz in range(res):
		for gx in range(res):
			var lx0 := -half_x + gx * step_x
			var lx1 := lx0 + step_x
			var lz0 := -half_z + gz * step_z
			var lz1 := lz0 + step_z
			var cx := LAKE_CENTER.x + (lx0 + lx1) * 0.5
			var cz := LAKE_CENTER.y + (lz0 + lz1) * 0.5
			if lake_dist(cx, cz) > LAKE_RADIUS + 2.2:
				continue
			var p00 := Vector3(lx0, 0.0, lz0)
			var p10 := Vector3(lx1, 0.0, lz0)
			var p11 := Vector3(lx1, 0.0, lz1)
			var p01 := Vector3(lx0, 0.0, lz1)
			var u00 := Vector2(gx / float(res), gz / float(res))
			var u10 := Vector2((gx + 1) / float(res), gz / float(res))
			var u11 := Vector2((gx + 1) / float(res), (gz + 1) / float(res))
			var u01 := Vector2(gx / float(res), (gz + 1) / float(res))
			for tri in [[p00, u00, p10, u10, p11, u11], [p00, u00, p11, u11, p01, u01]]:
				st.set_uv(tri[1]); st.add_vertex(tri[0])
				st.set_uv(tri[3]); st.add_vertex(tri[2])
				st.set_uv(tri[5]); st.add_vertex(tri[4])
	st.generate_normals()

	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.position = Vector3(LAKE_CENTER.x, LAKE_WATER_Y, LAKE_CENTER.y)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/psx_water.gdshader")
	var wtex := _load_pack_texture("Elements/Elements_19-128x128.png")
	if wtex == null:
		wtex = _make_grass_texture()
	mat.set_shader_parameter("water_tex", wtex)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _build_grass_blades() -> void:
	# Multi-blade curved tuft (3 crossed 2-segment blades per tuft for lush volume)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var c_root := Color(0.16, 0.42, 0.25)
	var c_mid := Color(0.32, 0.68, 0.42)
	var c_tip := Color(0.58, 0.92, 0.66)

	for b_idx in range(3):
		var ang := b_idx * TAU / 3.0 + 0.25
		var ca := cos(ang)
		var sa := sin(ang)
		var ox := ca * 0.032
		var oz := sa * 0.032
		var tx := -sa
		var tz := ca

		var w0 := 0.032
		var w1 := 0.020
		var h1 := 0.19
		var h2 := 0.39
		var lean1 := 0.030
		var lean2 := 0.085

		var p0l := Vector3(ox - tx * w0, 0.0, oz - tz * w0)
		var p0r := Vector3(ox + tx * w0, 0.0, oz + tz * w0)
		var p1l := Vector3(ox + ca * lean1 - tx * w1, h1, oz + sa * lean1 - tz * w1)
		var p1r := Vector3(ox + ca * lean1 + tx * w1, h1, oz + sa * lean1 + tz * w1)
		var p2  := Vector3(ox + ca * lean2, h2, oz + sa * lean2)

		# Lower quad
		st.set_color(c_root); st.add_vertex(p0l)
		st.set_color(c_root); st.add_vertex(p0r)
		st.set_color(c_mid);  st.add_vertex(p1r)
		st.set_color(c_root); st.add_vertex(p0l)
		st.set_color(c_mid);  st.add_vertex(p1r)
		st.set_color(c_mid);  st.add_vertex(p1l)
		# Upper tip
		st.set_color(c_mid);  st.add_vertex(p1l)
		st.set_color(c_mid);  st.add_vertex(p1r)
		st.set_color(c_tip);  st.add_vertex(p2)

	st.generate_normals()
	var tuft_mesh := st.commit()

	grass_mat = ShaderMaterial.new()
	grass_mat.shader = load("res://shaders/grass_sway.gdshader")
	tuft_mesh.surface_set_material(0, grass_mat)

	# Un MultiMesh per cella: il taglio a distanza si misura dalla cella, non dal centro mappa
	var cells := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 4219
	var placed := 0
	while placed < GRASS_COUNT:
		var ang := rng.randf_range(0.0, TAU)
		var rad := 0.25 + pow(rng.randf(), 0.7) * GRASS_RADIUS
		var x := cos(ang) * rad
		var z := sin(ang) * rad
		if not Layout.is_free(x, z, 0.1):
			continue
		placed += 1
		var y := terrain_height(x, z) - 0.02
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU))
		# Ciuffi più bassi lungo i sentieri, più alti lontano
		var edge := smoothstep(0.8, 3.0, Layout.path_dist(x, z))
		var sc_xz := rng.randf_range(0.95, 1.65)
		var sc_y := rng.randf_range(0.70, 1.45) * lerpf(0.55, 1.0, edge)
		basis = basis.scaled(Vector3(sc_xz, sc_y, sc_xz))
		var col := Color.from_hsv(0.36 + rng.randf_range(-0.035, 0.035), rng.randf_range(0.45, 0.62), rng.randf_range(0.55, 0.85))
		var key := Vector2i(floori(x / VEG_CELL), floori(z / VEG_CELL))
		if not cells.has(key):
			cells[key] = []
		cells[key].append([Transform3D(basis, Vector3(x, y, z)), col])

	for key: Vector2i in cells:
		var list: Array = cells[key]
		var origin := Vector3((key.x + 0.5) * VEG_CELL, 0.0, (key.y + 0.5) * VEG_CELL)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = tuft_mesh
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
		mmi.visibility_range_end = 34.0
		add_child(mmi)


func _build_motes() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 0.03
	sphere.height = 0.06
	sphere.radial_segments = 6
	sphere.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.78, 1.0, 0.90)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sphere.material = mat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = sphere
	mm.instance_count = MOTE_COUNT

	var rng := RandomNumberGenerator.new()
	rng.seed = 991
	for i in range(MOTE_COUNT):
		var x := 0.0
		var z := 0.0
		if i < 24:
			# Fireflies hovering over the moonlit lake & reeds
			var a := rng.randf_range(0.0, TAU)
			var r := rng.randf_range(2.0, 9.0)
			x = LAKE_CENTER.x + cos(a) * r
			z = LAKE_CENTER.y + sin(a) * r
		elif i < 42:
			# Arcane motes around the Moonstone Ruins
			var a := rng.randf_range(0.0, TAU)
			var r := rng.randf_range(1.0, 4.5)
			x = -18.0 + cos(a) * r
			z = -12.0 + sin(a) * r
		else:
			x = rng.randf_range(-24.0, 24.0)
			z = rng.randf_range(-24.0, 24.0)
		var y := maxf(terrain_height(x, z), LAKE_WATER_Y) + rng.randf_range(0.35, 2.3)
		mote_bases.append(Vector4(x, y, z, rng.randf_range(0.0, TAU)))
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(x, y, z)))

	motes_mm = MultiMeshInstance3D.new()
	motes_mm.multimesh = mm
	motes_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(motes_mm)


func _process(delta: float) -> void:
	time_acc += delta
	if grass_mat and player_node:
		grass_mat.set_shader_parameter("player_pos", controlled().global_position)
	if motes_mm:
		var mm := motes_mm.multimesh
		for i in range(MOTE_COUNT):
			var b := mote_bases[i]
			var p := Vector3(
				b.x + sin(time_acc * 0.7 + b.w) * 0.25,
				b.y + sin(time_acc * 1.1 + b.w * 1.3) * 0.18,
				b.z + cos(time_acc * 0.6 + b.w) * 0.25
			)
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, p))



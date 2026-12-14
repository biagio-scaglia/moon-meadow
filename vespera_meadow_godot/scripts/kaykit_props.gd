extends Node3D
# Camposanto delle zucche e dettagli sparsi, con i modelli KayKit Halloween Bits (CC0).
# Tutto usa una sola texture: le mesh ferme vengono fuse per zona.

const Layout = preload("res://scripts/map_layout.gd")
const DIR := "res://assets/kaykit_halloween/"
const CELL: float = 24.0
const SCALE: float = 0.65  # i modelli sono pensati per personaggi più grandi

var terrain_fn: Callable
var material: ShaderMaterial
var body: StaticBody3D
var batches := {}
var cache := {}
var flickers: Array[OmniLight3D] = []
var time: float = 0.0


func build(height: Callable) -> void:
	terrain_fn = height
	material = ShaderMaterial.new()
	material.shader = load("res://shaders/psx_terrain.gdshader")
	material.set_shader_parameter("albedo_tex", load(DIR + "halloweenbits_texture.png"))
	material.set_shader_parameter("tint_color", Color(0.80, 0.82, 0.90))
	body = StaticBody3D.new()
	add_child(body)
	_build_cemetery()
	_build_details()
	_flush()


# Parti (mesh + trasformazione) di un modello, caricate una volta sola
func _parts(model: String) -> Array:
	if not cache.has(model):
		var root: Node = (load(DIR + model + ".gltf") as PackedScene).instantiate()
		var list := []
		var meshes := root.find_children("*", "MeshInstance3D", true, false)
		if root is MeshInstance3D:
			meshes.append(root)
		for m: MeshInstance3D in meshes:
			var xf := Transform3D.IDENTITY
			var node: Node = m
			while node != root:
				xf = (node as Node3D).transform * xf
				node = node.get_parent()
			list.append([m.mesh, xf])
		cache[model] = list
		root.free()
	return cache[model]


# solid: "" nessuna collisione, "box" ingombro intero, "trunk" solo il tronco
func put(model: String, x: float, z: float, yaw_deg: float = 0.0, scale_mul: float = 1.0, solid: String = "", lift: float = 0.0) -> Vector3:
	var pos := Vector3(x, float(terrain_fn.call(x, z)) + lift, z)
	var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)).scaled(Vector3.ONE * SCALE * scale_mul), pos)
	var key := Vector2i(floori(x / CELL), floori(z / CELL))
	if not batches.has(key):
		var st := SurfaceTool.new()
		batches[key] = st
	var box := AABB()
	var first := true
	for part: Array in _parts(model):
		var mesh: Mesh = part[0]
		var local: Transform3D = part[1]
		var out: Transform3D = xf * local
		out.origin -= Vector3((key.x + 0.5) * CELL, 0.0, (key.y + 0.5) * CELL)
		for s in range(mesh.get_surface_count()):
			(batches[key] as SurfaceTool).append_from(mesh, s, out)
		var b := local * mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if solid != "":
		var size := box.size * SCALE * scale_mul
		var center := xf * box.get_center()
		if solid == "trunk":
			size = Vector3(0.5, size.y, 0.5)
			center = pos + Vector3(0.0, size.y * 0.5, 0.0)
		_collider(center, size, yaw_deg)
	return pos


func _collider(center: Vector3, size: Vector3, yaw_deg: float) -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = center
	cs.rotation_degrees.y = yaw_deg
	body.add_child(cs)


func _flush() -> void:
	for key: Vector2i in batches:
		var mi := MeshInstance3D.new()
		mi.mesh = (batches[key] as SurfaceTool).commit()
		mi.material_override = material
		mi.position = Vector3((key.x + 0.5) * CELL, 0.0, (key.y + 0.5) * CELL)
		add_child(mi)
	batches.clear()


func _light(pos: Vector3, color: Color, energy: float, reach: float) -> void:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	light.set_meta("energy", energy)
	light.distance_fade_enabled = true
	light.distance_fade_begin = 30.0
	light.distance_fade_length = 8.0
	add_child(light)
	flickers.append(light)


func _build_cemetery() -> void:
	var r: Rect2 = Layout.CEMETERY
	var c := r.get_center()
	var seg := r.size.x / 5.0
	# Recinto con un solo ingresso a ovest, dove arriva il sentiero
	for i in range(5):
		var t := seg * (i + 0.5)
		put("fence_broken" if i == 3 else "fence", r.position.x + t, r.position.y, 0.0, 1.0, "box")
		put("fence", r.position.x + t, r.end.y, 0.0, 1.0, "box")
		put("fence_broken" if i == 1 else "fence", r.end.x, r.position.y + t, 90.0, 1.0, "box")
		if i != 2:
			put("fence", r.position.x, r.position.y + t, 90.0, 1.0, "box")
	var arch := put("arch", r.position.x, c.y, 90.0)
	for side: float in [-1.15, 1.15]:
		_collider(arch + Vector3(0.0, 1.4, side), Vector3(0.45, 2.8, 0.45), 0.0)
	for side: float in [-1.9, 1.9]:
		var p := put("post_lantern", r.position.x - 0.9, c.y + side, -90.0, 1.0, "trunk")
		_light(p + Vector3(-0.6, 1.7, 0.0), Color(1.0, 0.62, 0.25), 1.3, 5.5)

	# La cripta chiude la prospettiva in fondo al viale
	put("crypt", c.x + 3.7, c.y, -90.0, 0.85, "box")
	# Due file ordinate di tombe ai lati del viale
	var stones := ["grave_A", "grave_B", "grave_A_destroyed"]
	for i in range(3):
		var x := r.position.x + 2.3 + i * 2.5
		put(stones[i], x, c.y - 3.7, 0.0, 0.85, "box")
		put(stones[(i + 1) % 3], x, c.y + 3.7, 180.0, 0.85, "box")
		put("candle_triple" if i % 2 == 0 else "candle_melted", x + 0.9, c.y - 2.4, i * 70.0, 0.7)
		put("candle", x - 0.3, c.y + 2.4, 0.0, 0.7)
	for i in range(5):
		put("gravestone" if i % 2 == 0 else "gravemarker_A", r.position.x + 1.6 + i * 2.3, r.position.y + 0.9, (i % 3 - 1) * 7.0, 0.9, "box")
		put("gravemarker_B" if i % 2 == 0 else "gravestone", r.position.x + 1.6 + i * 2.3, r.end.y - 0.9, 180.0 + (i % 3 - 1) * 7.0, 0.9, "box")

	# Zucche a mucchi negli angoli
	var corners: Array[Vector2] = [r.position + Vector2(1.2, 2.4), Vector2(r.position.x + 1.2, r.end.y - 2.4), r.end - Vector2(1.2, 2.4)]
	for k in range(corners.size()):
		var a := corners[k]
		var jack := put("pumpkin_orange_jackolantern", a.x, a.y, 90.0 if k < 2 else -90.0, 0.8, "box")
		put("pumpkin_yellow", a.x + 0.8, a.y + 0.4, 30.0, 0.9)
		put("pumpkin_orange_small", a.x - 0.2, a.y - 0.8, 110.0)
		_light(jack + Vector3(0.0, 0.7, 0.0), Color(1.0, 0.52, 0.15), 0.8, 3.2)
	put("skull_candle", r.position.x + 1.0, c.y - 1.6, 110.0, 0.6)
	put("ribcage", r.end.x - 1.3, r.position.y + 1.6, 40.0, 0.8, "", 0.25)
	put("bone_A", r.end.x - 2.0, r.position.y + 2.2, 60.0)

	# Cornice esterna: alberi spogli e pini d'autunno
	for t: Array in [["tree_dead_large_decorated", -1.8, -1.2], ["tree_dead_medium", -1.6, 14.4], ["tree_pine_orange_large", 14.8, -1.5],
			["tree_pine_yellow_medium", 15.2, 3.0], ["tree_pine_orange_medium", 14.6, 11.0], ["tree_pine_yellow_large", 14.4, 15.0],
			["tree_pine_orange_small", 6.0, -2.2], ["tree_pine_yellow_small", 7.0, 15.0], ["tree_dead_small", 10.0, -1.6]]:
		put(t[0], r.position.x + t[1], r.position.y + t[2], float(t[1]) * 37.0, 1.0, "trunk")


func _build_details() -> void:
	# Sentiero del camposanto: un cartello-teschio e zucche che invitano a seguirlo
	put("post_skull", 4.0, 9.4, 200.0, 0.8, "trunk")
	put("pumpkin_orange_small", 4.5, 9.9, 0.0)
	put("pumpkin_yellow_small", 9.6, 10.3, 40.0)
	put("pumpkin_orange", 10.3, 10.0, 0.0, 0.8)
	# Belvedere: zucche ai piedi del parapetto
	put("pumpkin_orange_jackolantern", -2.8, 14.6, 180.0, 0.6, "box")
	put("pumpkin_yellow_small", -3.3, 15.3, 0.0)
	put("pumpkin_orange", 2.8, 17.6, 25.0, 0.8, "box")
	# Edicola con candele a metà dell'anello rovine-belvedere
	var shrine := put("shrine_candles", -12.4, 1.7, -64.0, 1.0, "box")
	_light(shrine + Vector3(0.0, 1.2, 0.0), Color(1.0, 0.70, 0.35), 0.9, 3.5)
	put("candle_melted", -12.1, 2.5, 0.0, 0.7)
	put("candle_thin", -12.9, 0.9, 0.0, 0.7)
	# Rovine: candele rituali e alberi morti alle spalle dei monoliti
	for i in range(4):
		var a := i * TAU / 4.0 + 0.5
		put("candle_triple", Layout.RUINS.x + cos(a) * 1.3, Layout.RUINS.y + sin(a) * 1.3, i * 55.0, 0.7)
	put("tree_dead_large", -23.0, -9.5, 20.0, 1.0, "trunk")
	put("tree_dead_medium", -21.5, -16.5, 110.0, 1.0, "trunk")
	# Una panchina per guardare il lago
	put("bench_decorated", 7.7, -8.0, -40.0, 1.15, "box")


func _process(delta: float) -> void:
	time += delta
	for i in range(flickers.size()):
		var light := flickers[i]
		light.light_energy = float(light.get_meta("energy")) * (1.0 + 0.12 * sin(time * 9.0 + i * 2.1) * sin(time * 5.3 + i))

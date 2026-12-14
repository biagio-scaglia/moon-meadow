extends Node3D
# Decorazioni da pacchetti esterni (assets/esterni, fuori dal repo perché senza licenza chiara):
# cespugli d'estate nel prato e ai bordi del bosco, cespugli secchi e scheletri nel camposanto,
# rocce nel bosco. Se la cartella manca, il gioco parte uguale: qui non si aggiunge niente.
# Le collisioni le mette da sola collisions.gd (sweep) dopo che il mondo è costruito.

const Layout = preload("res://scripts/map_layout.gd")
const Util = preload("res://scripts/util.gd")

const DIR := "res://assets/esterni/"
const SUMMER := ["bush_overgrown_summer", "bush_full_overgrown_summer", "bush_tall_full_overgrown_summer",
		"bush_long_full_overgrown_summer", "bush_tall_overgrown_summer", "bush_long_overgrown_summer"]
const DEAD := ["bush_full_overgrown_dead", "bush_overgrown_dead", "bush_tall_dead", "bush_long_overgrown_dead"]

var main: Node3D
var rng := RandomNumberGenerator.new()


func setup(p_main: Node3D) -> void:
	main = p_main
	rng.seed = 7431
	_bushes()
	_dead_corner()
	_rocks()
	_skeletons()


# carica una scena solo se esiste: il pacchetto può non esserci
func _scene(path: String) -> PackedScene:
	return load(path) if ResourceLoader.exists(path) else null


# mette un modello col centro del piede nel punto dato, appoggiato al terreno
func _place(model: Node3D, at: Vector2, yaw: float, scale_k: float, sink: float = 0.05) -> Node3D:
	var holder := Node3D.new()
	add_child(holder)
	holder.add_child(model)
	var box := _bounds(model)
	model.position = Vector3(-box.get_center().x, -box.position.y, -box.get_center().z)
	holder.scale = Vector3.ONE * scale_k
	holder.rotation.y = yaw
	holder.position = Vector3(at.x, main.terrain_height(at.x, at.y) - sink, at.y)
	Util.psxify(model)
	return holder


func _bounds(n: Node) -> AABB:
	var acc := AABB()
	var first := true
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D()
		var p: Node = mi
		while p != n and p is Node3D:
			xf = (p as Node3D).transform * xf
			p = p.get_parent()
		var b: AABB = xf * mi.mesh.get_aabb()
		acc = b if first else acc.merge(b)
		first = false
	return acc


# un punto libero (niente sentieri, lago, luoghi) dentro l'anello dato
func _free_spot(r_min: float, r_max: float, margin: float) -> Variant:
	for t in range(40):
		var a := rng.randf() * TAU
		var r := rng.randf_range(r_min, r_max)
		var p := Vector2(cos(a), sin(a)) * r
		if Layout.is_free(p.x, p.y, margin):
			return p
	return null


func _bushes() -> void:
	var kinds: Array[PackedScene] = []
	for n in SUMMER:
		var s := _scene(DIR + "bushes/bushes_summer/" + n + ".glb")
		if s: kinds.append(s)
	if kinds.is_empty():
		return
	# ciuffi di 1-3 cespugli: nel prato vicino e ai margini del bosco
	for c in range(16):
		var spot: Variant = _free_spot(7.0, 30.0, 1.6)
		if spot == null:
			continue
		for k in range(rng.randi_range(1, 3)):
			var at: Vector2 = spot + Vector2(rng.randf_range(-1.3, 1.3), rng.randf_range(-1.3, 1.3))
			if not Layout.is_free(at.x, at.y, 0.9):
				continue
			_place(kinds[rng.randi() % kinds.size()].instantiate(), at, rng.randf() * TAU, rng.randf_range(1.25, 1.7))
	var roots := _scene(DIR + "bushes/bushes_summer/roots.glb")
	if roots:
		for i in range(6):
			var spot: Variant = _free_spot(9.0, 28.0, 1.0)
			if spot != null:
				_place(roots.instantiate(), spot, rng.randf() * TAU, rng.randf_range(0.9, 1.4), 0.1)


# siepi secche lungo i bordi del camposanto
func _dead_corner() -> void:
	var kinds: Array[PackedScene] = []
	for n in DEAD:
		var s := _scene(DIR + "bushes/bushes_dead/" + n + ".glb")
		if s: kinds.append(s)
	if kinds.is_empty():
		return
	var r := Layout.CEMETERY
	var spots := [Vector2(r.position.x + 1.0, r.position.y + 1.0), Vector2(r.end.x - 1.0, r.position.y + 1.2),
		Vector2(r.end.x - 1.2, r.end.y - 1.0), Vector2(r.position.x + 1.2, r.end.y - 1.3),
		Vector2(r.get_center().x + 3.5, r.end.y - 0.8), Vector2(r.end.x - 0.8, r.get_center().y - 3.0)]
	for at: Vector2 in spots:
		if Layout.path_dist(at.x, at.y) < Layout.PATH_HALF_WIDTH + 1.0:
			continue
		_place(kinds[rng.randi() % kinds.size()].instantiate(), at, rng.randf() * TAU, rng.randf_range(1.1, 1.4))


# il pacchetto ha 5 rocce in un solo file: ognuna diventa un pezzo a sé, con la sua texture
func _rocks() -> void:
	var src := _scene(DIR + "rocks/rocks.fbx")
	if src == null:
		return
	var tex1: Texture2D = load(DIR + "rocks/Rocks.png") if ResourceLoader.exists(DIR + "rocks/Rocks.png") else null
	var tex2: Texture2D = load(DIR + "rocks/Rokcs 2.png") if ResourceLoader.exists(DIR + "rocks/Rokcs 2.png") else null
	var whole := src.instantiate()
	var pieces: Array[MeshInstance3D] = []
	for mi: MeshInstance3D in whole.find_children("*", "MeshInstance3D", true, false):
		var piece := MeshInstance3D.new()
		piece.mesh = mi.mesh
		piece.basis = mi.basis
		var mat := StandardMaterial3D.new()
		var stone2 := str(mi.get_active_material(0).resource_name).contains("2")
		mat.albedo_texture = tex2 if stone2 else tex1
		piece.material_override = null
		piece.set_surface_override_material(0, mat)
		pieces.append(piece)
	whole.free()
	if pieces.is_empty():
		return
	for i in range(12):
		var spot: Variant = _free_spot(12.0, 36.0, 1.8)
		if spot == null:
			continue
		var piece := pieces[i % pieces.size()].duplicate() as MeshInstance3D
		var size := _bounds_one(piece)
		var k := rng.randf_range(0.9, 1.6) / maxf(size.x, size.z)
		_place(piece, spot, rng.randf() * TAU, k, 0.15)
	for piece in pieces:
		piece.free()   # erano solo stampi


func _bounds_one(mi: MeshInstance3D) -> Vector3:
	return (mi.transform * mi.mesh.get_aabb()).size


# resti di qualche viandante: sdraiati sull'erba del camposanto e fra le rovine
func _skeletons() -> void:
	var src := _scene(DIR + "skeleton/skeleton.fbx")
	if src == null:
		return
	var tex: Texture2D = load(DIR + "skeleton/base.png") if ResourceLoader.exists(DIR + "skeleton/base.png") else null
	var spots := [[Layout.CEMETERY.get_center() + Vector2(-3.2, 3.4), 0.6], [Layout.CEMETERY.get_center() + Vector2(3.6, -2.2), 2.4],
		[Layout.RUINS + Vector2(3.6, 2.4), 4.0]]
	for s: Array in spots:
		var model: Node3D = src.instantiate()
		if tex:
			for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
				var mat := StandardMaterial3D.new()
				mat.albedo_texture = tex
				mi.set_surface_override_material(0, mat)
		# sdraiato sulla schiena: ruota di 90 gradi attorno a x prima di appoggiarlo
		var lying := Node3D.new()
		lying.add_child(model)
		model.rotation.x = -PI * 0.5
		_place(lying, s[0], s[1], 0.36, 0.02)

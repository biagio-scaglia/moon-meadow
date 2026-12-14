extends "res://scripts/garden_kit.gd"
# Il bosco: alberi, ceppi, canne, fiori e rocce del pacchetto PSX Forest sparsi fuori dai sentieri,
# disegnati a gruppi (MultiMesh). Le rocce si possono sbriciolare con la magia o la spada.

var _instances := {}
var _prop_body: StaticBody3D = null


func _spawn_fbx_prop(item: Dictionary, pos: Vector3, yaw: float, sc: float, add_col_kind: String) -> void:
	var sy: float = sc * randf_range(0.94, 1.08)
	var scaled_b: Basis = (item["basis"] as Basis).scaled(Vector3(sc, sy, sc))
	var local := Transform3D(scaled_b, Vector3(-float(item["cx"]) * sc, -float(item["min_y"]) * sy, -float(item["cz"]) * sc))
	var holder_xf := Transform3D(Basis(Vector3.UP, yaw), pos)
	var raw_sz: Vector3 = item["raw_size"]
	var world_sz := Vector3(raw_sz.x * sc, raw_sz.y * sy, raw_sz.z * sc)

	if add_col_kind == "rock":
		_spawn_rock(item, holder_xf, local, world_sz)
		return

	var key := [item["mesh"], add_col_kind == "none", Vector2i(floori(pos.x / BATCH_CELL), floori(pos.z / BATCH_CELL))]
	if not _instances.has(key):
		_instances[key] = []
	_instances[key].append(holder_xf * local)

	# Collisioni solo dove il giocatore può arrivare
	if add_col_kind == "none" or Vector2(pos.x, pos.z).length() > Layout.PLAY_RADIUS + 1.0:
		return
	var cs := CollisionShape3D.new()
	if add_col_kind == "tree":
		var cyl := CylinderShape3D.new()
		cyl.radius = clampf(minf(world_sz.x, world_sz.z) * 0.14, 0.24, 0.45)
		cyl.height = 3.0
		cs.shape = cyl
		cs.transform = holder_xf.translated(Vector3(0.0, 1.5, 0.0))
	else:
		var box := BoxShape3D.new()
		box.size = Vector3(maxf(0.45, world_sz.x * 0.86), maxf(0.45, world_sz.y * 0.90), maxf(0.45, world_sz.z * 0.86))
		cs.shape = box
		cs.transform = holder_xf.translated(Vector3(0.0, box.size.y * 0.48, 0.0))
	_prop_body.add_child(cs)


func _spawn_rock(item: Dictionary, holder_xf: Transform3D, local: Transform3D, world_sz: Vector3) -> void:
	var holder := Node3D.new()
	holder.transform = holder_xf
	var mi := MeshInstance3D.new()
	mi.mesh = item["mesh"]
	mi.transform = local
	mi.visibility_range_end = 62.0
	holder.add_child(mi)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(maxf(0.45, world_sz.x * 0.86), maxf(0.45, world_sz.y * 0.90), maxf(0.45, world_sz.z * 0.86))
	cs.shape = box
	cs.position.y = box.size.y * 0.48
	sb.add_child(cs)
	sb.add_to_group("destructible_rock")
	sb.set_meta("rock_holder", holder)
	sb.set_meta("rock_mesh", mi)
	sb.set_meta("rock_size", world_sz)
	holder.add_child(sb)
	add_child(holder)


func _flush_instances() -> void:
	for key: Array in _instances:
		var list: Array = _instances[key]
		var cell: Vector2i = key[2]
		var origin := Vector3((cell.x + 0.5) * BATCH_CELL, 0.0, (cell.y + 0.5) * BATCH_CELL)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = key[0]
		mm.instance_count = list.size()
		for i in range(list.size()):
			var xf: Transform3D = list[i]
			xf.origin -= origin
			mm.set_instance_transform(i, xf)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.position = origin
		if key[1]:  # fiori e canne: niente ombre, spariscono da lontano
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = 44.0
		add_child(mmi)
	_instances.clear()


func _build_psx_forest(terrain_fn: Callable) -> void:
	var fbx_path := "res://assets/psx_forest/PSX_Forest_AssetCollection_byStarkCrafts.fbx"
	if not ResourceLoader.exists(fbx_path):
		return
	var packed := load(fbx_path)
	if not (packed is PackedScene):
		return
	var inst: Node3D = (packed as PackedScene).instantiate() as Node3D
	add_child(inst)
	_prop_body = StaticBody3D.new()
	add_child(_prop_body)
	var templates: Array[MeshInstance3D] = []
	_collect_fbx_meshes(inst, templates)

	var trees: Array[Dictionary] = []
	var trunks: Array[Dictionary] = []
	var rocks: Array[Dictionary] = []
	var reeds: Array[Dictionary] = []
	var flora: Array[Dictionary] = []

	for t in templates:
		var rel_basis := (inst.global_transform.affine_inverse() * t.global_transform).basis
		var taabb := _transformed_aabb(rel_basis, t.mesh.get_aabb())
		if taabb.size.y < 0.05 or (taabb.size.x > 25.0 and taabb.size.y < 1.5):
			continue
		var mesh := t.mesh.duplicate() as Mesh
		for i in range(mesh.get_surface_count()):
			var mat := t.get_active_material(i)
			if mat is BaseMaterial3D:
				var bm := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
				bm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
				mesh.surface_set_material(i, bm)

		var parent_name: String = String(t.get_parent().name) if t.get_parent() else ""
		var n_low: String = (String(t.name) + " " + parent_name).to_lower()
		var max_dim: float = maxf(taabb.size.x, maxf(taabb.size.y, taabb.size.z))
		var entry: Dictionary = {
			"mesh": mesh,
			"basis": rel_basis,
			"min_y": taabb.position.y,
			"cx": taabb.position.x + taabb.size.x * 0.5,
			"cz": taabb.position.z + taabb.size.z * 0.5,
			"raw_size": taabb.size,
		}
		if "trunk" in n_low:
			entry["norm_sc"] = 1.35 / maxf(max_dim, 0.01)
			trunks.append(entry)
		elif "tree" in n_low:
			entry["norm_sc"] = 4.6 / maxf(taabb.size.y, 0.01)
			trees.append(entry)
		elif "rock" in n_low:
			entry["norm_sc"] = 1.35 / maxf(max_dim, 0.01)
			rocks.append(entry)
		elif "reed" in n_low:
			entry["norm_sc"] = 1.05 / maxf(taabb.size.y, 0.01)
			reeds.append(entry)
		else:
			entry["norm_sc"] = 0.45 / maxf(taabb.size.y, 0.01)
			flora.append(entry)

	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var occupied: Array[Vector3] = []  # (x, z, radius)

	# 1. Fascia di bosco fitta: è il confine visibile della mappa
	if not trees.is_empty():
		var placed_belt := 0
		for _attempt in range(2500):
			if placed_belt >= 260:
				break
			var ang := rng.randf_range(0.0, TAU)
			var rad := rng.randf_range(38.0, 58.0)
			var x := cos(ang) * rad
			var z := sin(ang) * rad
			if _is_in_lake(x, z, 2.0) or _too_close(x, z, 1.5, occupied):
				continue
			var y: float = terrain_fn.call(x, z)
			var item: Dictionary = trees[rng.randi() % trees.size()]
			var sc: float = float(item["norm_sc"]) * rng.randf_range(1.15, 1.60)
			_spawn_fbx_prop(item, Vector3(x, y - 0.18, z), rng.randf_range(0.0, TAU), sc, "tree")
			occupied.append(Vector3(x, z, 1.6))
			placed_belt += 1

	# 2. Boschetti in punti scelti, tra un sentiero e l'altro, con tronco e rocce ai piedi
	var groves: Array[Vector2] = [
		Vector2(-10.0, 1.0), Vector2(11.0, -1.0), Vector2(-9.0, -21.0), Vector2(8.0, -28.0),
		Vector2(-27.0, -1.0), Vector2(-20.0, 18.0), Vector2(11.0, 27.0), Vector2(31.0, 0.0),
		Vector2(-28.0, -22.0), Vector2(1.0, 29.0),
	]
	for g in groves:
		if not trees.is_empty():
			var placed_trees := 0
			for _attempt in range(60):
				if placed_trees >= 6:
					break
				var x := g.x + rng.randf_range(-4.5, 4.5)
				var z := g.y + rng.randf_range(-4.5, 4.5)
				if not _is_clear_of_landmarks(x, z, 0.6) or _too_close(x, z, 1.4, occupied):
					continue
				var y: float = terrain_fn.call(x, z)
				var item: Dictionary = trees[rng.randi() % trees.size()]
				var sc: float = float(item["norm_sc"]) * rng.randf_range(0.90, 1.30)
				_spawn_fbx_prop(item, Vector3(x, y - 0.18, z), rng.randf_range(0.0, TAU), sc, "tree")
				occupied.append(Vector3(x, z, 1.4))
				placed_trees += 1

		# Un tronco caduto e tre massi (distruttibili) al margine del boschetto
		var placed_rocks := 0
		var placed_trunk := trunks.is_empty()
		var side := rng.randf_range(0.0, TAU)
		var heart := g + Vector2(cos(side), sin(side)) * 4.5
		for _attempt in range(60):
			if placed_rocks >= 3 and placed_trunk:
				break
			var x := heart.x + rng.randf_range(-2.6, 2.6)
			var z := heart.y + rng.randf_range(-2.6, 2.6)
			if not _is_clear_of_landmarks(x, z, 0.3) or _too_close(x, z, 0.7, occupied):
				continue
			var y: float = terrain_fn.call(x, z)
			if not placed_trunk:
				var trunk: Dictionary = trunks[rng.randi() % trunks.size()]
				_spawn_fbx_prop(trunk, Vector3(x, y - 0.14, z), rng.randf_range(0.0, TAU), float(trunk["norm_sc"]), "solid")
				placed_trunk = true
			elif not rocks.is_empty():
				var rock: Dictionary = rocks[rng.randi() % rocks.size()]
				# Un masso grande e due più piccoli
				var k := 1.25 if placed_rocks == 0 else 0.75
				_spawn_fbx_prop(rock, Vector3(x, y - 0.24, z), rng.randf_range(0.0, TAU), float(rock["norm_sc"]) * k, "rock")
				placed_rocks += 1
			else:
				break
			occupied.append(Vector3(x, z, 0.9))

	# 4. Shoreline reeds specifically hugging the shallow edges of the Moonlit Lake
	if not reeds.is_empty():
		var placed_reeds := 0
		for _attempt in range(280):
			if placed_reeds >= 42:
				break
			var ang := rng.randf_range(0.0, TAU)
			var r := rng.randf_range(7.2, 10.6)
			var x := 18.0 + cos(ang) * r * 1.18
			var z := -16.0 + sin(ang) * r * 0.90
			# Keep clear of the pier entrance
			if x < 13.5 and z > -15.5 and z < -11.5:
				continue
			var y: float = terrain_fn.call(x, z)
			if y > 0.02 and y < 0.42:
				var item: Dictionary = reeds[rng.randi() % reeds.size()]
				var sc: float = float(item["norm_sc"]) * rng.randf_range(0.85, 1.25)
				_spawn_fbx_prop(item, Vector3(x, y - 0.08, z), rng.randf_range(0.0, TAU), sc, "none")
				placed_reeds += 1

	# 5. Lavender, dandelion & forest grass clusters around the meadow (non-blocking)
	if not flora.is_empty():
		var placed_flora := 0
		for _attempt in range(320):
			if placed_flora >= 90:
				break
			var ang := rng.randf_range(0.0, TAU)
			var rad := rng.randf_range(4.2, 32.0)
			var x := cos(ang) * rad
			var z := sin(ang) * rad
			if not Layout.is_free(x, z, 0.3):
				continue
			var y: float = terrain_fn.call(x, z)
			var item: Dictionary = flora[rng.randi() % flora.size()]
			var sc: float = float(item["norm_sc"]) * rng.randf_range(0.85, 1.35)
			_spawn_fbx_prop(item, Vector3(x, y - 0.04, z), rng.randf_range(0.0, TAU), sc, "none")
			placed_flora += 1

	_flush_instances()
	inst.queue_free()

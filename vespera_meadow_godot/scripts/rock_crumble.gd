extends Node3D
# Le rocce colpite da un dardo o dalla spada: tremano, crollano e si spargono in sassi.

const SpellAssets = preload("res://scripts/spell_assets.gd")

var magic: Node3D   # vespera_magic.gd: eroina, mira, suoni
var assets: SpellAssets
var crumbling_rocks: Array[Dictionary] = []

func setup(owner_magic: Node3D, shared: SpellAssets) -> void:
	magic = owner_magic
	assets = shared


func _start_rock_crumble(cnode: Node, hit_pos: Vector3) -> void:
	if cnode.get_meta("crumbling", false):
		return
	cnode.set_meta("crumbling", true)
	for ch in cnode.get_children():
		if ch is CollisionShape3D:
			(ch as CollisionShape3D).set_deferred("disabled", true)

	var holder: Node3D = cnode.get_meta("rock_holder") as Node3D if cnode.has_meta("rock_holder") else (cnode.get_parent() as Node3D)
	if holder == null or not is_instance_valid(holder):
		return
	var rmesh: MeshInstance3D = cnode.get_meta("rock_mesh") as MeshInstance3D if cnode.has_meta("rock_mesh") else null
	var rsize: Vector3 = cnode.get_meta("rock_size") if cnode.has_meta("rock_size") else Vector3(1.0, 0.9, 1.0)

	if rmesh and is_instance_valid(rmesh):
		rmesh.material_override = assets.cached_fracture_mat

	magic._play_tone_sweep(290.0, 120.0, 0.14, 0.34)
	crumbling_rocks.append({
		"holder": holder,
		"mesh": rmesh,
		"base_pos": holder.position,
		"mesh_scale": rmesh.scale if rmesh else Vector3.ONE,
		"rsize": rsize,
		"hit_pos": hit_pos,
		"age": 0.0,
		"broken": false,
		"chunks": [],
		"chunk_root": null,
	})


func _update_crumbling_rocks(delta: float) -> void:
	var world_parent: Node = magic.hero.get_parent()
	for i in range(crumbling_rocks.size() - 1, -1, -1):
		var cr: Dictionary = crumbling_rocks[i]
		var age: float = float(cr["age"]) + delta
		cr["age"] = age
		var holder: Node3D = cr["holder"]
		var rmesh: MeshInstance3D = cr["mesh"]
		var base_pos: Vector3 = cr["base_pos"]
		var broken: bool = bool(cr["broken"])

		# Phase 1 (0.0 -> 0.24s): Violet fracture tremor before collapse
		if age < 0.24:
			if holder and is_instance_valid(holder):
				var shake: float = 0.065 * (0.4 + age / 0.24)
				holder.position = base_pos + Vector3(randf_range(-shake, shake), randf_range(-shake * 0.4, shake * 0.5), randf_range(-shake, shake))
			continue

		# Trigger breakup at 0.24s
		if not broken:
			cr["broken"] = true
			if holder and is_instance_valid(holder):
				holder.position = base_pos
			magic._play_tone_sweep(155.0, 42.0, 0.30, 0.40)
			if world_parent:
				var croot := Node3D.new()
				croot.position = base_pos
				world_parent.add_child(croot)
				cr["chunk_root"] = croot

				var rsize: Vector3 = cr["rsize"]
				var chunks: Array = cr["chunks"]
				for k in range(7):
					var cmi := MeshInstance3D.new()
					cmi.mesh = assets.cached_debris_mesh
					cmi.material_override = assets.cached_debris_mat
					cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					var csc: float = randf_range(0.55, 1.25) * clampf(rsize.y, 0.65, 1.35)
					cmi.scale = Vector3(csc * randf_range(0.8, 1.2), csc * randf_range(0.6, 1.1), csc * randf_range(0.8, 1.2))
					var ang: float = k * TAU / 7.0 + randf_range(-0.35, 0.35)
					var off := Vector3(cos(ang) * rsize.x * 0.22, randf_range(0.20, rsize.y * 0.65), sin(ang) * rsize.z * 0.22)
					cmi.position = off
					cmi.rotation = Vector3(randf_range(0.0, TAU), randf_range(0.0, TAU), randf_range(0.0, TAU))
					croot.add_child(cmi)
					var vel := Vector3(cos(ang) * randf_range(1.6, 3.8), randf_range(2.2, 4.6), sin(ang) * randf_range(1.6, 3.8))
					var spin := Vector3(randf_range(-7.0, 7.0), randf_range(-7.0, 7.0), randf_range(-7.0, 7.0))
					chunks.append({
						"mi": cmi,
						"vel": vel,
						"spin": spin,
						"base_sc": cmi.scale,
					})

				# Rising stone-dust & arcane-ash cloud
				var dust := CPUParticles3D.new()
				dust.mesh = assets.cached_debris_mesh
				dust.material_override = assets.cached_dust_mat
				dust.amount = 14
				dust.lifetime = 0.85
				dust.one_shot = true
				dust.explosiveness = 0.90
				dust.position = Vector3(0.0, 0.35, 0.0)
				dust.direction = Vector3(0.0, 1.0, 0.0)
				dust.spread = 80.0
				dust.initial_velocity_min = 0.8
				dust.initial_velocity_max = 2.4
				dust.gravity = Vector3(0.0, 0.4, 0.0)
				dust.scale_amount_min = 0.9
				dust.scale_amount_max = 2.0
				dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				dust.emitting = true
				croot.add_child(dust)

		# Phase 2 (0.24s -> 0.44s): Original boulder collapses downward into the chunks
		if rmesh and is_instance_valid(rmesh) and rmesh.visible:
			var collapse_t: float = clampf((age - 0.24) / 0.20, 0.0, 1.0)
			var msc: Vector3 = cr["mesh_scale"]
			rmesh.scale = Vector3(msc.x * (1.0 + collapse_t * 0.15), msc.y * maxf(0.05, 1.0 - collapse_t), msc.z * (1.0 + collapse_t * 0.15))
			if collapse_t >= 1.0:
				rmesh.visible = false

		# Simulate tumbling chunks with gravity, ground bounce, and final fade-shrink
		var chunks_list: Array = cr["chunks"]
		var shrink: float = 1.0
		if age > 1.15:
			shrink = clampf(1.0 - (age - 1.15) / 0.40, 0.0, 1.0)
		for ch_item in chunks_list:
			var ch: Dictionary = ch_item
			var cmi: MeshInstance3D = ch["mi"]
			var vel: Vector3 = ch["vel"]
			var spin: Vector3 = ch["spin"]
			vel.y -= 15.5 * delta
			var np: Vector3 = cmi.position + vel * delta
			if np.y <= 0.12:
				np.y = 0.12
				if vel.y < -0.6:
					vel.y = -vel.y * 0.32
					vel.x *= 0.62
					vel.z *= 0.62
					spin *= 0.5
				else:
					vel = Vector3(vel.x * 0.85, 0.0, vel.z * 0.85)
					spin = Vector3.ZERO
			cmi.position = np
			cmi.rotation += spin * delta
			var bsc: Vector3 = ch["base_sc"]
			cmi.scale = bsc * shrink
			ch["vel"] = vel
			ch["spin"] = spin

		# Phase 3 (1.55s): Cleanup
		if age >= 1.55:
			var croot_del: Node3D = cr["chunk_root"]
			if croot_del and is_instance_valid(croot_del):
				croot_del.queue_free()
			if holder and is_instance_valid(holder):
				holder.queue_free()
			crumbling_rocks.remove_at(i)

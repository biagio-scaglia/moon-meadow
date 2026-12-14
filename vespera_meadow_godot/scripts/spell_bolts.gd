extends Node3D
# I dardi di luce di Vespera: volo, impatto ed esplosione viola dove colpiscono.

const SpellAssets = preload("res://scripts/spell_assets.gd")

var magic: Node3D   # vespera_magic.gd: eroina, mira, suoni
var assets: SpellAssets
var spell_bolts: Array[Dictionary] = []
var spell_bursts: Array[Dictionary] = []

func setup(owner_magic: Node3D, shared: SpellAssets) -> void:
	magic = owner_magic
	assets = shared


func _spawn_spell_bolt() -> void:
	var world_parent: Node = magic.hero.get_parent()
	if world_parent == null:
		return
	var aim: Vector3 = magic._get_aim_dir()
	var origin: Vector3 = magic.magic_circle_front.global_position if magic.magic_circle_front else (magic.hero.global_position + Vector3(0.0, 1.18, 0.0) + aim * 1.2)

	var bolt_root := Node3D.new()
	bolt_root.position = origin
	world_parent.add_child(bolt_root)

	var core_mi := MeshInstance3D.new()
	core_mi.mesh = assets.cached_bolt_core_mesh
	core_mi.material_override = assets.cached_bolt_core_mat
	core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bolt_root.add_child(core_mi)

	var halo_mi := MeshInstance3D.new()
	halo_mi.mesh = assets.cached_bolt_halo_mesh
	halo_mi.material_override = assets.cached_bolt_halo_mat
	halo_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bolt_root.add_child(halo_mi)

	var trail := CPUParticles3D.new()
	trail.mesh = assets.cached_spark_mesh
	trail.material_override = assets.cached_spark_mat
	trail.amount = 14
	trail.lifetime = 0.30
	trail.local_coords = false
	trail.direction = Vector3.ZERO
	trail.spread = 180.0
	trail.initial_velocity_min = 0.3
	trail.initial_velocity_max = 1.1
	trail.gravity = Vector3(0.0, 0.8, 0.0)
	trail.scale_amount_min = 0.6
	trail.scale_amount_max = 1.2
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bolt_root.add_child(trail)

	var light := OmniLight3D.new()
	light.light_color = Color(0.74, 0.28, 1.0)
	light.light_energy = 2.0
	light.omni_range = 4.6
	bolt_root.add_child(light)

	spell_bolts.append({
		"node": bolt_root,
		"vel": aim * 24.0,
		"life": 2.2,
	})


func _spawn_spell_burst(pos: Vector3, shattered_rock: bool = false) -> void:
	var world_parent: Node = magic.hero.get_parent()
	if world_parent == null:
		return
	var burst_root := Node3D.new()
	burst_root.position = pos
	world_parent.add_child(burst_root)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.84, 0.46, 1.0, 0.88)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mi := MeshInstance3D.new()
	mi.mesh = assets.cached_burst_sphere
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	burst_root.add_child(mi)

	var sparks := CPUParticles3D.new()
	sparks.mesh = assets.cached_spark_mesh
	sparks.material_override = assets.cached_spark_mat
	sparks.amount = 22 if shattered_rock else 16
	sparks.lifetime = 0.55
	sparks.one_shot = true
	sparks.explosiveness = 0.95
	sparks.spread = 180.0
	sparks.initial_velocity_min = 2.8
	sparks.initial_velocity_max = 6.8 if shattered_rock else 5.0
	sparks.gravity = Vector3(0.0, -5.5, 0.0)
	sparks.scale_amount_min = 0.8
	sparks.scale_amount_max = 1.6
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.emitting = true
	burst_root.add_child(sparks)

	if shattered_rock:
		var debris := CPUParticles3D.new()
		debris.mesh = assets.cached_debris_mesh
		debris.material_override = assets.cached_debris_mat
		debris.amount = 14
		debris.lifetime = 0.85
		debris.one_shot = true
		debris.explosiveness = 0.96
		debris.direction = Vector3(0.0, 1.0, 0.0)
		debris.spread = 75.0
		debris.initial_velocity_min = 3.2
		debris.initial_velocity_max = 6.5
		debris.gravity = Vector3(0.0, -15.0, 0.0)
		debris.angular_velocity_min = -180.0
		debris.angular_velocity_max = 180.0
		debris.scale_amount_min = 0.65
		debris.scale_amount_max = 1.4
		debris.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		debris.emitting = true
		burst_root.add_child(debris)

	var light := OmniLight3D.new()
	light.light_color = Color(0.78, 0.34, 1.0)
	light.light_energy = 3.2 if shattered_rock else 2.6
	light.omni_range = 6.2
	burst_root.add_child(light)

	spell_bursts.append({
		"node": burst_root,
		"sphere": mi,
		"mat": mat,
		"light": light,
		"age": 0.0,
		"dur": 0.90 if shattered_rock else 0.60,
		"flash_dur": 0.38,
	})
	if not shattered_rock:
		magic._play_tone_sweep(460.0, 160.0, 0.18, 0.28)



func _update_projectiles(delta: float) -> void:
	var space_state: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for i in range(spell_bolts.size() - 1, -1, -1):
		var b: Dictionary = spell_bolts[i]
		var node: Node3D = b["node"]
		var vel: Vector3 = b["vel"]
		var life: float = float(b["life"]) - delta
		b["life"] = life

		var p_from: Vector3 = node.global_position
		var p_to: Vector3 = p_from + vel * delta
		var query := PhysicsRayQueryParameters3D.create(p_from, p_to)
		query.collision_mask = 1   # solo il mondo: le creature le colpisce shades.gd
		var heroes: Array[RID] = []
		for hero: Node in get_tree().get_nodes_in_group("heroes"):
			heroes.append((hero as CollisionObject3D).get_rid())
		query.exclude = heroes
		var hit: Dictionary = space_state.intersect_ray(query)

		if not hit.is_empty():
			var hit_pos: Vector3 = hit["position"]
			var hit_col: Object = hit.get("collider")
			var hit_rock: bool = false
			if hit_col != null and hit_col is Node:
				var cnode: Node = hit_col as Node
				if cnode.is_in_group("destructible_rock"):
					hit_rock = true
					magic.rocks._start_rock_crumble(cnode, hit_pos)
			_spawn_spell_burst(hit_pos, hit_rock)
			node.queue_free()
			spell_bolts.remove_at(i)
		elif life <= 0.0:
			_spawn_spell_burst(p_to, false)
			node.queue_free()
			spell_bolts.remove_at(i)
		else:
			node.global_position = p_to
			node.rotation.z += delta * 10.0

	for i in range(spell_bursts.size() - 1, -1, -1):
		var bu: Dictionary = spell_bursts[i]
		var age: float = float(bu["age"]) + delta
		var dur: float = float(bu["dur"])
		var flash_dur: float = float(bu["flash_dur"])
		bu["age"] = age
		var bnode: Node3D = bu["node"]
		if age >= dur:
			bnode.queue_free()
			spell_bursts.remove_at(i)
			continue
		var ft: float = clampf(age / flash_dur, 0.0, 1.0)
		var fade: float = 1.0 - ft
		var smi: MeshInstance3D = bu["sphere"]
		smi.visible = ft < 1.0
		smi.scale = Vector3.ONE * (1.0 + ft * 4.8)
		var mat: StandardMaterial3D = bu["mat"]
		mat.albedo_color.a = fade * 0.85
		var light: OmniLight3D = bu["light"]
		light.light_energy = 3.0 * fade

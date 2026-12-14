extends Node3D
# Effetti della spada: scia dorata della lama, scintille con lampo di luce, onda d'urto a terra.

var trail_mesh: ImmediateMesh
var trail_points: Array[PackedVector3Array] = []
var trail_ages: Array[float] = []
var spark_mesh: BoxMesh
var spark_mat: StandardMaterial3D
var world: Node3D   # dove nascono scintille e onde (restano ferme anche se il cavaliere si muove)


func setup(world_node: Node3D) -> void:
	world = world_node
	_build_effects()


# ---------------------------------------------------------------- effetti
func _build_effects() -> void:
	trail_mesh = ImmediateMesh.new()
	var trail := MeshInstance3D.new()
	trail.mesh = trail_mesh
	trail.top_level = true
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	trail.material_override = mat
	add_child(trail)
	spark_mesh = BoxMesh.new()
	spark_mesh.size = Vector3(0.07, 0.07, 0.07)
	spark_mat = StandardMaterial3D.new()
	spark_mat.albedo_color = Color(1.0, 0.86, 0.5)
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


# Disegna una volta scie e scintille sotto terra, così il primo colpo non va a scatti
func prewarm() -> void:
	var below := Vector3(0.0, -3.0, 0.0)
	burst(below, true)
	shockwave(below)
	trail_points.append(PackedVector3Array([below, below + Vector3(0.0, 0.0, 0.5)]))
	trail_points.append(PackedVector3Array([below + Vector3.RIGHT * 0.3, below + Vector3(0.3, 0.0, 0.5)]))
	trail_ages.append(0.0)
	trail_ages.append(0.0)


# Scia della lama: un nastro dorato tra il forte della lama e la punta, che si spegne in fretta
func update_trail(delta: float, on: bool, blade: Transform3D) -> void:
	for i in range(trail_ages.size()):
		trail_ages[i] += delta
	while not trail_ages.is_empty() and trail_ages[0] > 0.14:
		trail_ages.pop_front()
		trail_points.pop_front()
	if on:
		var pose := blade
		var along := pose.basis * Vector3(0.0, 0.0, 1.0)
		trail_points.append(PackedVector3Array([pose.origin + along * 0.22, pose.origin + along * 0.98]))
		trail_ages.append(0.0)
	trail_mesh.clear_surfaces()
	if trail_points.size() < 2:
		return
	trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in range(trail_points.size()):
		var fade: float = 1.0 - trail_ages[i] / 0.14
		trail_mesh.surface_set_color(Color(1.0, 0.70, 0.28, 0.0))
		trail_mesh.surface_add_vertex(trail_points[i][0])
		trail_mesh.surface_set_color(Color(1.0, 0.92, 0.66, 0.85 * fade))
		trail_mesh.surface_add_vertex(trail_points[i][1])
	trail_mesh.surface_end()


func burst(at: Vector3, big: bool) -> void:
	var root := Node3D.new()
	world.add_child(root)
	root.global_position = at
	var sparks := CPUParticles3D.new()
	sparks.mesh = spark_mesh
	sparks.material_override = spark_mat
	sparks.amount = 24 if big else 14
	sparks.lifetime = 0.45
	sparks.one_shot = true
	sparks.explosiveness = 0.95
	sparks.spread = 180.0
	sparks.initial_velocity_min = 2.5
	sparks.initial_velocity_max = 6.5 if big else 4.5
	sparks.gravity = Vector3(0.0, -7.0, 0.0)
	sparks.scale_amount_min = 0.7
	sparks.scale_amount_max = 1.5
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.emitting = true
	root.add_child(sparks)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.78, 0.36)
	light.light_energy = 3.0
	light.omni_range = 4.5
	root.add_child(light)
	var tween := root.create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.3)
	tween.tween_interval(0.35)
	tween.tween_callback(root.queue_free)


func shockwave(at: Vector3) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.82
	torus.outer_radius = 1.0
	torus.rings = 20
	torus.ring_segments = 4
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.82, 0.42, 0.8)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var ring := MeshInstance3D.new()
	ring.mesh = torus
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(ring)
	ring.global_position = at + Vector3(0.0, 0.08, 0.0)
	ring.scale = Vector3(0.3, 0.3, 0.3)
	var tween := ring.create_tween().set_parallel()
	tween.tween_property(ring, "scale", Vector3(2.8, 0.5, 2.8), 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.35)
	tween.chain().tween_callback(ring.queue_free)

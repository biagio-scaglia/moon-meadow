extends Node3D
# La magia di Vespera: cerchio magico, dardi di luce, esplosioni, rocce che si sbriciolano, suoni.
# Vive come figlia di Vespera (player.gd) e legge da lei posizione, camera e animazioni.

const SpellAssets = preload("res://scripts/spell_assets.gd")

var hero: CharacterBody3D
var assets: SpellAssets
var bolts: Node3D   # spell_bolts.gd: dardi ed esplosioni
var rocks: Node3D   # rock_crumble.gd: rocce che si sbriciolano

var spell_bolts: Array[Dictionary]:
	get: return bolts.spell_bolts

# Magic Circle & Spell state
var magic_circle_front: MeshInstance3D = null
var magic_circle_floor: MeshInstance3D = null
var magic_light: OmniLight3D = null
var magic_mat_front: ShaderMaterial = null
var magic_mat_floor: ShaderMaterial = null
var is_summoning: bool = false
var summon_time: float = 0.0
var circle_fade_time: float = 0.0
var cast_anim_timer: float = 0.0

var spell_audio: AudioStreamPlayer = null
var spell_playback: AudioStreamGeneratorPlayback = null
var spell_phase: float = 0.0


func setup(hero_node: CharacterBody3D) -> void:
	hero = hero_node
	assets = SpellAssets.new()
	bolts = _module("res://scripts/spell_bolts.gd", "Bolts")
	rocks = _module("res://scripts/rock_crumble.gd", "Rocks")
	_setup_magic_visuals()
	_setup_spell_audio()


func _module(path: String, node_name: String) -> Node3D:
	var n: Node3D = load(path).new()
	n.name = node_name
	add_child(n)
	n.setup(self, assets)
	return n


func _setup_magic_visuals() -> void:
	var mc_shader: Shader = load("res://shaders/magic_circle.gdshader")
	if mc_shader == null:
		return

	var quad_front := QuadMesh.new()
	quad_front.size = Vector2(1.55, 1.55)
	magic_mat_front = ShaderMaterial.new()
	magic_mat_front.shader = mc_shader
	magic_mat_front.set_shader_parameter("alpha_scale", 0.0)
	magic_circle_front = MeshInstance3D.new()
	magic_circle_front.mesh = quad_front
	magic_circle_front.material_override = magic_mat_front
	magic_circle_front.visible = false
	add_child(magic_circle_front)

	var quad_floor := QuadMesh.new()
	quad_floor.size = Vector2(1.25, 1.25)
	magic_mat_floor = ShaderMaterial.new()
	magic_mat_floor.shader = mc_shader
	magic_mat_floor.set_shader_parameter("alpha_scale", 0.0)
	magic_mat_floor.set_shader_parameter("primary_col", Vector3(0.72, 0.28, 1.0))
	magic_mat_floor.set_shader_parameter("secondary_col", Vector3(0.42, 0.12, 0.88))
	magic_circle_floor = MeshInstance3D.new()
	magic_circle_floor.mesh = quad_floor
	magic_circle_floor.material_override = magic_mat_floor
	magic_circle_floor.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	magic_circle_floor.position = Vector3(0.0, 0.05, 0.0)
	magic_circle_floor.visible = false
	add_child(magic_circle_floor)

	magic_light = OmniLight3D.new()
	magic_light.light_color = Color(0.74, 0.30, 1.0)
	magic_light.light_energy = 0.0
	magic_light.omni_range = 5.0
	magic_circle_front.add_child(magic_light)


# Disegna una volta gli effetti (nascosti sotto terra, durante l'intro) così gli shader
# si compilano subito e il primo incantesimo non va a scatti
func prewarm_effects() -> void:
	var warm := Node3D.new()
	warm.position = Vector3(0.0, -1.2, 0.0)
	add_child(warm)
	for pair: Array in [[assets.cached_bolt_core_mesh, assets.cached_bolt_core_mat], [assets.cached_bolt_halo_mesh, assets.cached_bolt_halo_mat],
			[assets.cached_burst_sphere, assets.cached_fracture_mat], [assets.cached_debris_mesh, assets.cached_debris_mat]]:
		var mi := MeshInstance3D.new()
		mi.mesh = pair[0]
		mi.material_override = pair[1]
		warm.add_child(mi)
	for pair: Array in [[assets.cached_spark_mesh, assets.cached_spark_mat], [assets.cached_debris_mesh, assets.cached_dust_mat]]:
		var p := CPUParticles3D.new()
		p.mesh = pair[0]
		p.material_override = pair[1]
		p.amount = 2
		warm.add_child(p)
	if magic_circle_front:
		magic_circle_front.visible = true
		magic_circle_floor.visible = true
	await get_tree().create_timer(0.4).timeout
	warm.queue_free()
	if magic_circle_front and not is_summoning:
		magic_circle_front.visible = false
		magic_circle_floor.visible = false


func _setup_spell_audio() -> void:
	spell_audio = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.35
	spell_audio.stream = gen
	spell_audio.volume_db = -6.0
	add_child(spell_audio)
	spell_audio.play()
	spell_playback = spell_audio.get_stream_playback() as AudioStreamGeneratorPlayback


func _play_tone_sweep(f_start: float, f_end: float, dur: float, amp: float) -> void:
	if spell_playback == null:
		return
	var mix_rate: float = 22050.0
	var frames: int = int(mix_rate * dur)
	if spell_playback.get_frames_available() < frames:
		return
	for i in range(frames):
		var t: float = float(i) / float(frames)
		var freq: float = lerpf(f_start, f_end, t)
		var env: float = sin(t * PI) * (1.0 - t * 0.35)
		var s: float = sin(spell_phase) * 0.65 + sin(spell_phase * 2.0) * 0.25 + sin(spell_phase * 3.0) * 0.10
		var sample: float = s * env * amp
		spell_playback.push_frame(Vector2(sample, sample))
		spell_phase = fmod(spell_phase + TAU * freq / mix_rate, TAU)


func _begin_summon() -> void:
	if hero.seated:
		return
	hero.gesture_timer = 0.0
	is_summoning = true
	summon_time = 0.0
	circle_fade_time = 0.0
	_play_tone_sweep(340.0, 680.0, 0.16, 0.26)


func _release_spell() -> void:
	if not is_summoning:
		return
	is_summoning = false
	circle_fade_time = 0.36
	cast_anim_timer = 0.65
	bolts._spawn_spell_bolt()
	_play_tone_sweep(760.0, 320.0, 0.18, 0.34)


func _get_aim_dir() -> Vector3:
	if hero.cam_pivot:
		return (-hero.cam_pivot.global_transform.basis.z).normalized()
	return Vector3(sin(hero.visual_root.rotation.y), 0.0, cos(hero.visual_root.rotation.y)).normalized()




func _update_magic_circle(delta: float) -> void:
	if magic_circle_front == null or magic_circle_floor == null:
		return
	var aim: Vector3 = _get_aim_dir()
	var aim_horiz := Vector3(aim.x, 0.0, aim.z)
	if aim_horiz.length_squared() < 0.001:
		aim_horiz = Vector3(sin(hero.visual_root.rotation.y), 0.0, cos(hero.visual_root.rotation.y))
	aim_horiz = aim_horiz.normalized()

	if is_summoning:
		summon_time += delta
		var sc: float = clampf(summon_time / 0.22, 0.05, 1.0)
		var ease_sc: float = smoothstep(0.0, 1.0, sc) * (1.0 + 0.06 * sin(summon_time * 8.0))
		magic_circle_front.visible = true
		magic_circle_floor.visible = true
		magic_circle_front.position = Vector3(0.0, 1.18, 0.0) + aim * 1.45
		magic_circle_front.look_at(magic_circle_front.global_position + aim, Vector3.UP)
		magic_circle_front.scale = Vector3.ONE * ease_sc
		magic_circle_floor.scale = Vector3.ONE * ease_sc
		var ch: float = clampf(summon_time / 0.6, 0.2, 1.0)
		if magic_mat_front:
			magic_mat_front.set_shader_parameter("charge", ch)
			magic_mat_front.set_shader_parameter("alpha_scale", clampf(sc * 1.2, 0.0, 1.0))
		if magic_mat_floor:
			magic_mat_floor.set_shader_parameter("charge", ch)
			magic_mat_floor.set_shader_parameter("alpha_scale", clampf(sc * 0.75, 0.0, 0.75))
		if magic_light:
			magic_light.light_energy = 2.0 * ch
	elif circle_fade_time > 0.0:
		circle_fade_time = maxf(0.0, circle_fade_time - delta)
		var f: float = circle_fade_time / 0.36
		magic_circle_front.scale = Vector3.ONE * (1.0 + (1.0 - f) * 0.35)
		if magic_mat_front:
			magic_mat_front.set_shader_parameter("alpha_scale", f)
		if magic_mat_floor:
			magic_mat_floor.set_shader_parameter("alpha_scale", f * 0.7)
		if magic_light:
			magic_light.light_energy = 2.0 * f
		if circle_fade_time <= 0.0:
			magic_circle_front.visible = false
			magic_circle_floor.visible = false


# --- inoltri: gli altri script chiamano ancora la magia come prima
func _spawn_spell_burst(pos: Vector3, shattered_rock: bool = false) -> void:
	bolts._spawn_spell_burst(pos, shattered_rock)


func _start_rock_crumble(cnode: Node, hit_pos: Vector3) -> void:
	rocks._start_rock_crumble(cnode, hit_pos)


func _update_projectiles(delta: float) -> void:
	bolts._update_projectiles(delta)
	rocks._update_crumbling_rocks(delta)

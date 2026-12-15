extends CharacterBody3D

@export var walk_speed: float = 2.8
@export var sprint_speed: float = 6.4
@export var jump_velocity: float = 6.8
@export var gravity: float = 17.5
@export var mouse_sensitivity: float = 0.0026

@onready var cam_pivot: Node3D = $CamPivot
@onready var spring_arm: SpringArm3D = $CamPivot/SpringArm3D
@onready var cam: Camera3D = $CamPivot/SpringArm3D/Camera3D
@onready var visual_root: Node3D = $Visual

var anim_player: AnimationPlayer = null
var yaw: float = 0.0
var pitch: float = -0.14
var coyote_timer: float = 0.0
var was_on_floor: bool = true
var turn_bank: float = 0.0
var cutscene_locked: bool = false
var gesture_anim: String = ""
var gesture_timer: float = 0.0
var seated: bool = false
var stand_position: Vector3 = Vector3.ZERO
var jump_was_down: bool = true  # parte "premuto": lo Spazio che salta l'intro non fa saltare
var controlled: bool = true  # falso quando si guida il cavaliere (Tab)
var magic: Node3D   # vespera_magic.gd: cerchio, dardi, rocce
var hand_hold: bool = false       # mano nella mano col cavaliere (couple.gd): si passeggia, niente corsa
var partner_driven: bool = false  # la guida couple.gd: mentre segue lui o durante l'abbraccio

# porte d'accesso di prima (le usano cavaliere e interazioni)
var spell_bolts: Array[Dictionary]:
	get: return magic.spell_bolts
var is_summoning: bool:
	get: return magic.is_summoning

# Velocità a cui il piede non pattina (m/s con speed_scale = 1)
const WALK_ANIM_SPEED: float = 1.6
const RUN_ANIM_SPEED: float = 4.2
const HAND_SPEED: float = 1.6   # il passo di una passeggiata mano nella mano
const LOOPING := ["Idle", "Walk", "Run", "Jump", "Talk", "Wave", "Summon", "SummonWalk",
		"Sit", "Drink", "SitGround", "Crouch", "Bow", "HandIdle", "HandWalk", "Hug"]


func _ready() -> void:
	add_to_group("heroes")
	collision_layer = 2  # come il cavaliere: il mondo sì, l'altro eroe no
	collision_mask = 1 | 4   # mondo e creature (collisions.gd): gli animali sono solidi
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var glb: PackedScene = load("res://assets/vespera_ps1.glb")
	if glb:
		var inst: Node3D = glb.instantiate()
		visual_root.add_child(inst)
		_setup_model(inst)
	# Start facing slightly toward camera / moon vista
	visual_root.rotation.y = 0.25
	magic = load("res://scripts/vespera_magic.gd").new()
	magic.name = "Magic"
	add_child(magic)
	magic.setup(self)


func _setup_model(node: Node) -> void:
	if node is AnimationPlayer:
		anim_player = node
		for clip: String in LOOPING:
			if anim_player.has_animation(clip):
				anim_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		if anim_player.has_animation("Idle"):
			anim_player.play("Idle")
	elif node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var psx_shader: Shader = load("res://shaders/psx_character.gdshader")
		for i in range(mi.get_surface_override_material_count()):
			var mat := mi.get_active_material(i)
			if mat is BaseMaterial3D:
				var bm := mat as BaseMaterial3D
				var sm := ShaderMaterial.new()
				sm.shader = psx_shader
				sm.set_shader_parameter("albedo_tex", bm.albedo_texture)
				var is_cutout := bm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				sm.set_shader_parameter("use_alpha_scissor", is_cutout)
				sm.set_shader_parameter("alpha_scissor", bm.alpha_scissor_threshold if is_cutout else 0.5)
				mi.set_surface_override_material(i, sm)
	for child in node.get_children():
		_setup_model(child)


func set_cutscene_mode(active: bool, anim_name: String = "Idle") -> void:
	cutscene_locked = active
	velocity.x = 0.0
	velocity.z = 0.0
	if active:
		magic.is_summoning = false
		magic.circle_fade_time = 0.0
		if magic.magic_circle_front:
			magic.magic_circle_front.visible = false
		if magic.magic_circle_floor:
			magic.magic_circle_floor.visible = false
		visual_root.rotation = Vector3(0.0, 0.25, 0.0)
	set_cutscene_anim(anim_name)
	if not active and cam and controlled:
		cam.current = true


# Gesto breve durante un'interazione; camminare lo interrompe
func play_gesture(anim_name: String, seconds: float) -> void:
	gesture_anim = anim_name
	gesture_timer = seconds


# Seduta: il personaggio resta fermo sul posto finché non si prova a muoverlo
func sit_at(seat: Vector3, facing: float, anim_name: String) -> void:
	if not seated:
		stand_position = global_position
	seated = true
	global_position = seat
	velocity = Vector3.ZERO
	visual_root.rotation = Vector3(0.0, facing, 0.0)
	visual_root.scale = Vector3.ONE
	play_gesture(anim_name, INF)


func stand_up() -> void:
	if not seated:
		return
	seated = false
	gesture_timer = 0.0
	global_position = stand_position


func _wants_to_move() -> bool:
	for key: Key in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SPACE]:
		if Input.is_key_pressed(key):
			return true
	return Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down").length() > 0.1


func face_point(point: Vector3) -> void:
	var to := point - global_position
	if Vector2(to.x, to.z).length() > 0.1:
		visual_root.rotation.y = atan2(to.x, to.z)


func set_cutscene_anim(anim_name: String) -> void:
	if anim_player and anim_player.has_animation(anim_name):
		if anim_player.current_animation != anim_name:
			anim_player.play(anim_name, 0.22)
		anim_player.speed_scale = 1.0


func _unhandled_input(event: InputEvent) -> void:
	if not controlled:
		return
	if cutscene_locked:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * mouse_sensitivity
		pitch = clamp(pitch - event.relative.y * mouse_sensitivity, -0.78, 0.42)
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			magic._begin_summon()
		elif event.button_index == MOUSE_BUTTON_LEFT and magic.is_summoning:
			magic._release_spell()
	elif event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT and magic.is_summoning:
			magic._release_spell()
	elif event is InputEventKey and not event.echo:
		if event.pressed and event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
		elif event.keycode == KEY_F:
			if event.pressed and not magic.is_summoning and magic.cast_anim_timer <= 0.15:
				magic._begin_summon()
			elif not event.pressed and magic.is_summoning:
				magic._release_spell()


# Quando si guida il cavaliere Vespera resta dov'è: finisce il gesto, oppure resta seduta
func _idle_unattended(delta: float) -> void:
	jump_was_down = true
	if magic.is_summoning:
		magic.is_summoning = false
		magic.circle_fade_time = 0.36
	magic._update_magic_circle(delta)
	if not seated:
		gesture_timer = maxf(0.0, gesture_timer - delta)
		if not is_on_floor():
			velocity.y -= gravity * delta
		velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * 10.0))
		velocity.z = lerpf(velocity.z, 0.0, minf(1.0, delta * 10.0))
		move_and_slide()
	if anim_player:
		var want: String = gesture_anim if seated or gesture_timer > 0.0 else "Idle"
		if anim_player.current_animation != want and anim_player.has_animation(want):
			anim_player.play(want, 0.4)
		anim_player.speed_scale = 1.0


func _physics_process(delta: float) -> void:
	magic._update_projectiles(delta)
	if partner_driven:
		return

	if not controlled and not cutscene_locked:
		_idle_unattended(delta)
		return

	if cutscene_locked:
		jump_was_down = true
		if not is_on_floor():
			velocity.y -= gravity * delta
		move_and_slide()
		return

	cam_pivot.rotation = Vector3(pitch, yaw, 0.0)
	magic._update_magic_circle(delta)

	if seated:
		jump_was_down = true  # lo Spazio che fa alzare non fa saltare
		if _wants_to_move():
			stand_up()
		else:
			if anim_player and anim_player.current_animation != gesture_anim:
				anim_player.play(gesture_anim, 0.45)
				anim_player.speed_scale = 1.0
			return

	if magic.cast_anim_timer > 0.0:
		magic.cast_anim_timer = maxf(0.0, magic.cast_anim_timer - delta)

	if is_on_floor():
		coyote_timer = 0.12
		if not was_on_floor:
			# Subtle soft landing squash
			visual_root.scale = Vector3(1.06, 0.92, 1.06)
	else:
		coyote_timer = max(0.0, coyote_timer - delta)
		velocity.y -= gravity * delta

	was_on_floor = is_on_floor()
	visual_root.scale = visual_root.scale.lerp(Vector3.ONE, min(1.0, delta * 12.0))

	var jump_down := Input.is_key_pressed(KEY_SPACE) or Input.is_action_pressed("ui_accept")
	var jump_pressed := jump_down and not jump_was_down
	jump_was_down = jump_down
	if jump_pressed and not hand_hold:
		if coyote_timer > 0.0:
			velocity.y = jump_velocity
			coyote_timer = 0.0
			visual_root.scale = Vector3(0.94, 1.08, 0.94)

	var in_vec := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_action_pressed("ui_left"):
		in_vec.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_action_pressed("ui_right"):
		in_vec.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_action_pressed("ui_up"):
		in_vec.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_action_pressed("ui_down"):
		in_vec.y += 1.0

	var move_dir := Vector3.ZERO
	if in_vec.length_squared() > 0.001:
		in_vec = in_vec.normalized()
		var cam_basis := Basis(Vector3.UP, yaw)
		move_dir = (cam_basis * Vector3(in_vec.x, 0.0, in_vec.y)).normalized()

	var is_sprinting: bool = Input.is_key_pressed(KEY_SHIFT) and not magic.is_summoning and not hand_hold
	var target_speed := sprint_speed if is_sprinting else (walk_speed * 0.55 if magic.is_summoning else walk_speed)
	if hand_hold:
		target_speed = HAND_SPEED
	var accel := 12.0 if is_on_floor() else 5.0

	velocity.x = lerp(velocity.x, move_dir.x * target_speed, min(1.0, delta * accel))
	velocity.z = lerp(velocity.z, move_dir.z * target_speed, min(1.0, delta * accel))

	move_and_slide()

	# Smoothly turn Vespera (+Z forward in GLB) toward aim when casting or movement direction otherwise
	var horiz_speed := Vector2(velocity.x, velocity.z).length()
	var prev_yaw := visual_root.rotation.y
	if magic.is_summoning or magic.cast_anim_timer > 0.25:
		var aim: Vector3 = magic._get_aim_dir()
		var aim_yaw := atan2(aim.x, aim.z)
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, aim_yaw, min(1.0, delta * 14.0))
	elif move_dir.length_squared() > 0.01:
		var target_angle := atan2(move_dir.x, move_dir.z)
		visual_root.rotation.y = lerp_angle(visual_root.rotation.y, target_angle, min(1.0, delta * 10.0))
	var yaw_delta := wrapf(visual_root.rotation.y - prev_yaw, -PI, PI) / maxf(delta, 0.001)
	turn_bank = lerpf(turn_bank, clampf(-yaw_delta * 0.018, -0.09, 0.09), minf(1.0, delta * 8.0))
	visual_root.rotation.z = turn_bank
	var target_pitch := 0.0 if is_on_floor() else clampf(-velocity.y * 0.025, -0.14, 0.14)
	visual_root.rotation.x = lerp(visual_root.rotation.x, target_pitch, min(1.0, delta * 9.0))

	gesture_timer = 0.0 if horiz_speed > 0.35 or magic.is_summoning else maxf(0.0, gesture_timer - delta)

	# Drive animations: Gesto -> Cast -> Summon -> Jump -> Run -> Walk -> Idle
	if anim_player:
		if gesture_timer > 0.0 and is_on_floor():
			if anim_player.current_animation != gesture_anim:
				anim_player.play(gesture_anim, 0.3)
			anim_player.speed_scale = 1.0
		elif magic.cast_anim_timer > 0.0:
			var c_anim: String = "Cast" if anim_player.has_animation("Cast") else "Wave"
			if anim_player.current_animation != c_anim:
				anim_player.play(c_anim, 0.08)
			anim_player.speed_scale = 1.15
		elif magic.is_summoning:
			var moving: bool = horiz_speed > 0.35
			var s_anim: String = "SummonWalk" if moving else "Summon"
			if anim_player.current_animation != s_anim:
				anim_player.play(s_anim, 0.14)
			anim_player.speed_scale = clampf(horiz_speed / WALK_ANIM_SPEED, 0.6, 1.4) if moving else 1.0
		elif not is_on_floor():
			if anim_player.current_animation != "Jump" and anim_player.has_animation("Jump"):
				anim_player.play("Jump", 0.12)
			anim_player.speed_scale = 1.0
		elif is_sprinting and horiz_speed > 1.2:
			if anim_player.current_animation != "Run" and anim_player.has_animation("Run"):
				anim_player.play("Run", 0.14)
			anim_player.speed_scale = clampf(horiz_speed / RUN_ANIM_SPEED, 0.7, 1.6)
		elif horiz_speed > 0.35:
			var w_anim: String = "HandWalk" if hand_hold else "Walk"
			if anim_player.current_animation != w_anim and anim_player.has_animation(w_anim):
				anim_player.play(w_anim, 0.16)
			anim_player.speed_scale = clampf(horiz_speed / WALK_ANIM_SPEED, 0.6, 1.8)
		else:
			var i_anim: String = "HandIdle" if hand_hold else "Idle"
			if anim_player.current_animation != i_anim and anim_player.has_animation(i_anim):
				anim_player.play(i_anim, 0.20)
			anim_player.speed_scale = 1.0


func prewarm_effects() -> void:
	magic.prewarm_effects()


func _play_tone_sweep(f_start: float, f_end: float, dur: float, amp: float) -> void:
	magic._play_tone_sweep(f_start, f_end, dur, amp)


func _spawn_spell_burst(pos: Vector3, shattered_rock: bool = false) -> void:
	magic._spawn_spell_burst(pos, shattered_rock)


func _start_rock_crumble(cnode: Node, hit_pos: Vector3) -> void:
	magic._start_rock_crumble(cnode, hit_pos)


func _begin_summon() -> void:
	magic._begin_summon()


func _release_spell() -> void:
	magic._release_spell()

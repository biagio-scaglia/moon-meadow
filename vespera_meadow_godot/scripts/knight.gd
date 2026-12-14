extends CharacterBody3D
# Il Cavaliere del Sole, il cavaliere di Vespera: secondo personaggio giocabile (Tab per passare).
# Spada in tre colpi concatenati, parata, salto con colpo in picchiata, giuramento in ginocchio.
# Modello e animazioni escono da generators/build_knight.py; qui c'è solo il controllo.

const WALK_SPEED: float = 2.3
const RUN_SPEED: float = 5.2
const JUMP_VELOCITY: float = 6.4
const GRAVITY: float = 17.5
const MOUSE_SENS: float = 0.0026
# Velocità a cui i piedi non scivolano (le calcola build_knight.py)
const WALK_ANIM_SPEED: float = 1.259
const RUN_ANIM_SPEED: float = 3.396
const Synth = preload("res://scripts/synth.gd")
const LOOPING := ["Idle", "Walk", "Run", "JumpAir", "Guard"]
# I tre colpi: istanti in secondi dall'inizio del colpo. chain = da quando si può concatenare
const COMBO := [
	{"anim": "Attack1", "hit": 0.36, "chain": 0.44, "end": 0.78, "damage": 1, "reach": 1.8, "lunge": 2.6},
	{"anim": "Attack2", "hit": 0.32, "chain": 0.40, "end": 0.72, "damage": 1, "reach": 1.8, "lunge": 2.4},
	{"anim": "Attack3", "hit": 0.52, "chain": 99.0, "end": 0.84, "damage": 2, "reach": 2.1, "lunge": 3.4},
]
const PAUSE := {"recover": 0.6, "land": 0.28, "hurt": 0.42}

var main: Node3D
var controlled: bool = false
var cutscene_locked: bool = false
var visual_root: Node3D
var anim_player: AnimationPlayer
var skeleton: Skeleton3D
var sword_bone: int = -1
var cam_pivot: Node3D
var spring_arm: SpringArm3D
var cam: Camera3D
var yaw: float = 0.0
var pitch: float = -0.16

# move, attack, air, plunge, recover, land, hurt, kneel
var state: String = "move"
var prev_state: String = "move"
var state_time: float = 0.0
var combo_index: int = 0
var combo_queued: bool = false
var swung: bool = false
var struck: bool = false
var guarding: bool = false
var coyote: float = 0.0
var air_time: float = 0.0
var jump_was_down: bool = true
var was_on_floor: bool = true
var fall_speed: float = 0.0
var hitstop: float = 0.0
var shake: float = 0.0
var step_phase: float = -1.0

var sfx: AudioStreamGeneratorPlayback
var steps: AudioStreamGeneratorPlayback
var fx: Node3D   # knight_fx.gd


func _ready() -> void:
	add_to_group("heroes")
	# i due eroi stanno sullo strato 2 e non si urtano: nessuno finisce in piedi sulla testa dell'altro
	collision_layer = 2
	collision_mask = 1 | 4   # mondo e creature (collisions.gd)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.26
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)

	visual_root = Node3D.new()
	add_child(visual_root)
	var model: Node3D = (load("res://assets/cavaliere_ps1.glb") as PackedScene).instantiate()
	visual_root.add_child(model)
	_setup_model(model)

	cam_pivot = Node3D.new()
	cam_pivot.position.y = 1.5
	add_child(cam_pivot)
	spring_arm = SpringArm3D.new()
	spring_arm.spring_length = 3.0
	spring_arm.margin = 0.2
	spring_arm.add_excluded_object(get_rid())
	cam_pivot.add_child(spring_arm)
	cam = Camera3D.new()
	cam.fov = 52.0
	cam.near = 0.05
	cam.far = 260.0
	spring_arm.add_child(cam)

	fx = load("res://scripts/knight_fx.gd").new()
	add_child(fx)
	sfx = Synth.voice(self, -6.0)
	steps = Synth.voice(self, -11.0)


func setup(main_node: Node3D, facing: float) -> void:
	main = main_node
	fx.setup(main)
	visual_root.rotation.y = facing
	_play("Idle", 0.0)


func _setup_model(node: Node) -> void:
	if node is AnimationPlayer:
		anim_player = node
		for clip: String in LOOPING:
			if anim_player.has_animation(clip):
				anim_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	elif node is Skeleton3D:
		skeleton = node
		sword_bone = skeleton.find_bone("Sword")
	elif node is MeshInstance3D:
		# stesso shader di Vespera: vertici agganciati alla griglia e texture senza filtro
		var mi := node as MeshInstance3D
		# stesso shader PSX, ma con le facce posteriori scartate: tabarro, mantello e pennacchio
		# hanno due facce sovrapposte (fuori e fodera) che senza scarto si contendevano il pixel e sfarfallavano
		var psx_shader := Shader.new()
		psx_shader.code = (load("res://shaders/psx_character.gdshader") as Shader).code.replace("cull_disabled", "cull_back")
		for i in range(mi.get_surface_override_material_count()):
			var mat := mi.get_active_material(i)
			if mat is BaseMaterial3D:
				var sm := ShaderMaterial.new()
				sm.shader = psx_shader
				sm.set_shader_parameter("albedo_tex", (mat as BaseMaterial3D).albedo_texture)
				# griglia un po' più fine: la lama è sottile e veloce, a 213x120 tremolava
				sm.set_shader_parameter("psx_res", Vector2(320.0, 180.0))
				mi.set_surface_override_material(i, sm)
	for child in node.get_children():
		_setup_model(child)


# ---------------------------------------------------------------- comandi
func _unhandled_input(event: InputEvent) -> void:
	if not controlled or cutscene_locked:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * MOUSE_SENS
		pitch = clampf(pitch - event.relative.y * MOUSE_SENS, -0.78, 0.42)
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif event.button_index == MOUSE_BUTTON_LEFT:
			attack()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
			KEY_F:
				attack()
			KEY_V:
				kneel()


func attack() -> void:
	match state:
		"move":
			if is_on_floor() or air_time < 0.1:
				_start_combo(0)
			else:
				_start_plunge()
		"air":
			_start_plunge()
		"attack":
			combo_queued = true
		"kneel":
			_enter("move")


# Il giuramento: se Vespera è vicina si gira verso di lei, e lei ricambia l'inchino
func kneel() -> void:
	if state != "move" or not is_on_floor():
		return
	var witch: CharacterBody3D = main.player_node
	var to := witch.global_position - global_position
	var near := Vector2(to.x, to.z).length() < 3.5
	if near:
		_face(to)
	_enter("kneel")
	velocity.x = 0.0
	velocity.z = 0.0
	_play("Kneel", 0.15, true)
	if near and not witch.seated:
		witch.face_point(global_position)
		witch.play_gesture("Bow", 2.4)
		main.get_node("Interactions")._say("Il cavaliere rinnova il suo giuramento. Vespera ricambia l'inchino.")


func set_cutscene_mode(active: bool, anim_name: String = "Idle") -> void:
	cutscene_locked = active
	velocity.x = 0.0
	velocity.z = 0.0
	guarding = false
	_enter("move")
	_play(anim_name, 0.2)
	if not active and controlled:
		cam.current = true


# Le Ombre chiedono: la parata ferma un tocco che arriva da davanti
func blocks(from: Vector3) -> bool:
	if not guarding:
		return false
	var to := from - global_position
	var f := _facing()
	return Vector2(to.x, to.z).normalized().dot(Vector2(f.x, f.z)) > 0.25


func on_block() -> void:
	hitstop = 0.08
	shake = maxf(shake, 0.12)
	velocity -= _facing() * 2.5
	fx.burst(global_position + _facing() * 0.55 + Vector3(0.0, 1.25, 0.0), false)
	Synth.ring(sfx, 0.35, [1240.0, 1870.0, 2950.0], 0.45, 0.08, 9.0)


func take_hit() -> void:
	_enter("hurt")
	_play("Hurt", 0.05, true)
	shake = maxf(shake, 0.18)


# ---------------------------------------------------------------- ciclo
func _physics_process(delta: float) -> void:
	if main == null:
		return
	hitstop = maxf(0.0, hitstop - delta)
	var frozen := hitstop > 0.0
	if not frozen:
		state_time += delta
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
	if controlled and not cutscene_locked:
		cam_pivot.rotation = Vector3(pitch, yaw, 0.0)
		_control(delta)
	else:
		_unattended(delta)
	if not frozen:
		fall_speed = -velocity.y
		move_and_slide()
	var on_floor := is_on_floor()
	if on_floor and not was_on_floor:
		_landed()
	was_on_floor = on_floor
	visual_root.scale = visual_root.scale.lerp(Vector3.ONE, minf(1.0, delta * 12.0))
	var blade := Transform3D()
	if sword_bone >= 0:
		blade = skeleton.global_transform * skeleton.get_bone_global_pose(sword_bone)
	fx.update_trail(delta, _trail_on() and sword_bone >= 0, blade)
	_update_shake(delta)


func _control(delta: float) -> void:
	var input := _input_dir()
	var jump_down := Input.is_key_pressed(KEY_SPACE)
	var jump_pressed := jump_down and not jump_was_down
	jump_was_down = jump_down
	guarding = state == "move" and is_on_floor() and (Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_key_pressed(KEY_Q))
	coyote = 0.12 if is_on_floor() else maxf(0.0, coyote - delta)
	match state:
		"move":
			_state_move(delta, input, jump_pressed)
		"attack":
			_state_attack(delta, input)
		"air":
			_state_air(delta, input)
		"plunge":
			_state_plunge(delta)
		"kneel":
			_brake(delta, 12.0)
			if input != Vector3.ZERO or jump_pressed:
				_enter("move")
		_:
			_brake(delta, 4.0)
			if state_time >= float(PAUSE[state]):
				_enter("move")


# Quando si guida Vespera il cavaliere resta dov'è, fermo o in ginocchio
func _unattended(delta: float) -> void:
	jump_was_down = true
	guarding = false
	_brake(delta, 12.0)
	if state != "kneel" and is_on_floor() and state != "move":
		_enter("move")
	if state == "move":
		_play("Idle", 0.3)
		anim_player.speed_scale = 1.0


func _state_move(delta: float, input: Vector3, jump_pressed: bool) -> void:
	if jump_pressed and coyote > 0.0:
		_jump()
		return
	if is_on_floor():
		air_time = 0.0
	else:
		air_time += delta
		if air_time > 0.2:
			_enter("air")
			_play("JumpAir", 0.2)
			return
	var running := Input.is_key_pressed(KEY_SHIFT)
	var speed: float = 0.0 if guarding else (RUN_SPEED if running else WALK_SPEED)
	var accel: float = 10.0 if is_on_floor() else 4.0
	velocity.x = lerpf(velocity.x, input.x * speed, minf(1.0, delta * accel))
	velocity.z = lerpf(velocity.z, input.z * speed, minf(1.0, delta * accel))
	if guarding:
		_turn_to(_cam_forward(), delta, 12.0)
	elif input != Vector3.ZERO:
		_turn_to(input, delta, 10.0)
	var horiz := Vector2(velocity.x, velocity.z).length()
	var blend: float = 0.2
	if state_time < 0.1 and prev_state in ["kneel", "attack", "recover", "land"]:
		blend = 0.5 if prev_state == "kneel" else 0.35  # dal colpo si torna in guardia senza scatto
	if guarding:
		_play("Guard", 0.12)
		anim_player.speed_scale = 1.0
	elif running and horiz > 1.6:
		_play("Run", 0.15)
		anim_player.speed_scale = clampf(horiz / RUN_ANIM_SPEED, 0.8, 1.8)
	elif horiz > 0.3:
		_play("Walk", blend)
		anim_player.speed_scale = clampf(horiz / WALK_ANIM_SPEED, 0.7, 2.0)
	else:
		_play("Idle", blend)
		anim_player.speed_scale = 1.0
	_footsteps()


func _jump() -> void:
	velocity.y = JUMP_VELOCITY
	coyote = 0.0
	air_time = 0.0
	_enter("air")
	visual_root.scale = Vector3(0.94, 1.08, 0.94)
	# il pezzo di rincorsa è già passato: si parte dalle gambe che si distendono
	_play("JumpStart", 0.05, true)
	anim_player.seek(0.12, true)
	Synth.whoosh(steps, 0.1, 700.0, 1600.0, 0.25)


func _state_air(delta: float, input: Vector3) -> void:
	anim_player.speed_scale = 1.0
	var speed: float = RUN_SPEED if Input.is_key_pressed(KEY_SHIFT) else WALK_SPEED
	velocity.x = lerpf(velocity.x, input.x * speed, minf(1.0, delta * 3.5))
	velocity.z = lerpf(velocity.z, input.z * speed, minf(1.0, delta * 3.5))
	if input != Vector3.ZERO:
		_turn_to(input, delta, 6.0)
	if anim_player.current_animation != "JumpAir" and state_time > 0.12:
		_play("JumpAir", 0.12)


func _start_combo(index: int) -> void:
	_enter("attack")
	combo_index = index
	combo_queued = false
	swung = false
	struck = false
	_face(_attack_dir())
	_play(String(COMBO[index]["anim"]), 0.06 if index == 0 else 0.1, true)


func _state_attack(delta: float, input: Vector3) -> void:
	anim_player.speed_scale = 0.0 if hitstop > 0.0 else 1.0
	var c: Dictionary = COMBO[combo_index]
	var hit: float = c["hit"]
	# un passo avanti mentre la lama scende
	var push: float = float(c["lunge"]) if state_time > hit - 0.16 and state_time < hit + 0.04 else 0.0
	var f := _facing()
	velocity.x = lerpf(velocity.x, f.x * push, minf(1.0, delta * 14.0))
	velocity.z = lerpf(velocity.z, f.z * push, minf(1.0, delta * 14.0))
	if not swung and state_time >= hit - 0.13:
		swung = true
		if int(c["damage"]) > 1:
			Synth.whoosh(sfx, 0.22, 300.0, 2000.0, 0.7)
		else:
			Synth.whoosh(sfx, 0.16, 500.0, 2600.0, 0.55)
	if not struck and state_time >= hit:
		struck = true
		_strike(float(c["reach"]), 150.0, int(c["damage"]))
	if combo_queued and state_time >= float(c["chain"]) and combo_index < COMBO.size() - 1:
		_start_combo(combo_index + 1)
	elif state_time >= float(c["end"]) or (state_time > hit + 0.12 and (input != Vector3.ZERO or Input.is_key_pressed(KEY_SPACE)) and not combo_queued):
		_enter("move")


func _start_plunge() -> void:
	_enter("plunge")
	struck = false
	_face(_attack_dir())
	_play("AirAttack", 0.05, true)
	velocity.y = maxf(velocity.y, 3.0)
	Synth.whoosh(sfx, 0.22, 300.0, 2000.0, 0.7)


func _state_plunge(delta: float) -> void:
	anim_player.speed_scale = 1.0
	if state_time > 0.18:
		velocity.y = -16.0
	var f := _facing()
	velocity.x = lerpf(velocity.x, f.x * 1.5, minf(1.0, delta * 4.0))
	velocity.z = lerpf(velocity.z, f.z * 1.5, minf(1.0, delta * 4.0))


func _landed() -> void:
	visual_root.scale = Vector3(1.08, 0.9, 1.08)
	if state == "plunge":
		_impact()
	elif state == "air":
		Synth.ring(steps, 0.12, [90.0], 0.5, 0.25, 25.0)
		if fall_speed > 7.5:
			_enter("land")
			_play("Land", 0.05, true)
		else:
			_enter("move")


# La picchiata tocca terra: onda d'urto tutt'intorno, che spacca anche le rocce
func _impact() -> void:
	_enter("recover")
	_play("JumpAttack", 0.0, true)
	anim_player.seek(0.86, true)
	velocity = Vector3.ZERO
	shake = 0.35
	fx.shockwave(global_position)
	fx.burst(global_position + _facing() * 0.6 + Vector3(0.0, 0.2, 0.0), true)
	Synth.ring(sfx, 0.4, [60.0, 85.0], 0.8, 0.5, 8.0)
	_strike(2.4, 360.0, 2)


# ---------------------------------------------------------------- colpi
func _strike(reach: float, arc: float, damage: int) -> void:
	var f := _facing()
	var origin := global_position + Vector3(0.0, 1.0, 0.0)
	var hits: Array = []
	var shades: Node = main.get_node_or_null("Shades")
	if shades:
		hits.append_array(shades.strike(origin, f, reach, arc, damage))
	if damage >= 2:
		hits.append_array(_break_rocks(origin, f, reach, arc))
	for at: Vector3 in hits:
		fx.burst(at, damage >= 2)
	if not hits.is_empty():
		hitstop = 0.075 if damage < 2 else 0.11
		shake = maxf(shake, 0.10 if damage < 2 else 0.2)
		Synth.ring(sfx, 0.18, [140.0, 90.0], 0.7, 0.35, 18.0)


# I colpi pesanti (terzo colpo e picchiata) spaccano le rocce, come gli incantesimi di Vespera
func _break_rocks(origin: Vector3, f: Vector3, reach: float, arc: float) -> Array:
	var out: Array = []
	for rock: Node in get_tree().get_nodes_in_group("destructible_rock"):
		if rock.get_meta("crumbling", false):
			continue
		var at: Vector3 = (rock as Node3D).global_position + Vector3(0.0, 0.5, 0.0)
		if not _in_arc(at - origin, f, reach + 0.7, arc):
			continue
		main.player_node._start_rock_crumble(rock, at)
		out.append(at)
	return out


func _in_arc(to: Vector3, f: Vector3, reach: float, arc: float) -> bool:
	var flat := Vector2(to.x, to.z)
	if flat.length() > reach or absf(to.y) > 1.6:
		return false
	if arc >= 360.0 or flat.length() < 0.4:
		return true
	return absf(rad_to_deg(Vector2(f.x, f.z).angle_to(flat))) <= arc * 0.5


# Mira: la direzione dei tasti o della camera, poi l'Ombra più vicina in quella direzione
func _attack_dir() -> Vector3:
	var dir := _input_dir()
	if dir == Vector3.ZERO:
		dir = _cam_forward()
	var shades: Node = main.get_node_or_null("Shades")
	if shades:
		var target: Node3D = shades.nearest(global_position, dir, 4.0, 80.0)
		if target:
			dir = target.global_position - global_position
			dir.y = 0.0
	return dir.normalized()


# ---------------------------------------------------------------- aiuti
func _enter(next: String) -> void:
	prev_state = state
	state = next
	state_time = 0.0


func _play(anim_name: String, blend: float, restart: bool = false) -> void:
	if anim_player == null or not anim_player.has_animation(anim_name):
		return
	if anim_player.current_animation != anim_name or restart:
		anim_player.play(anim_name, blend)
		if restart:
			anim_player.seek(0.0, true)
	if restart:
		anim_player.speed_scale = 1.0


func _input_dir() -> Vector3:
	var v := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_action_pressed("ui_left"):
		v.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_action_pressed("ui_right"):
		v.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_action_pressed("ui_up"):
		v.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_action_pressed("ui_down"):
		v.y += 1.0
	if v == Vector2.ZERO:
		return Vector3.ZERO
	v = v.normalized()
	return (Basis(Vector3.UP, yaw) * Vector3(v.x, 0.0, v.y)).normalized()


func _cam_forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func _facing() -> Vector3:
	return Vector3(sin(visual_root.rotation.y), 0.0, cos(visual_root.rotation.y))


func _face(dir: Vector3) -> void:
	if Vector2(dir.x, dir.z).length() > 0.01:
		visual_root.rotation.y = atan2(dir.x, dir.z)


func _turn_to(dir: Vector3, delta: float, rate: float) -> void:
	visual_root.rotation.y = lerp_angle(visual_root.rotation.y, atan2(dir.x, dir.z), minf(1.0, delta * rate))


func _brake(delta: float, rate: float) -> void:
	velocity.x = lerpf(velocity.x, 0.0, minf(1.0, delta * rate))
	velocity.z = lerpf(velocity.z, 0.0, minf(1.0, delta * rate))


# Passi d'armatura: un tintinnio a ogni piede che tocca terra
func _footsteps() -> void:
	var a := anim_player.current_animation
	if a != "Walk" and a != "Run":
		step_phase = -1.0
		return
	var phase := fmod(anim_player.current_animation_position / anim_player.current_animation_length, 0.5)
	if step_phase >= 0.0 and phase < step_phase:
		Synth.ring(steps, 0.07, [2100.0, 3300.0], 0.12 if a == "Run" else 0.09, 0.05, 50.0)
	step_phase = phase


func _update_shake(delta: float) -> void:
	shake = maxf(0.0, shake - delta)
	var k := shake * 0.3
	cam.h_offset = randf_range(-k, k)
	cam.v_offset = randf_range(-k, k)


func prewarm() -> void:
	fx.prewarm()


func _trail_on() -> bool:
	if state == "attack":
		var hit: float = COMBO[combo_index]["hit"]
		return state_time > hit - 0.15 and state_time < hit + 0.09
	return state == "plunge" and state_time > 0.08

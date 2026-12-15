extends Node
# La coppia: Vespera e il suo cavaliere esplorano la radura insieme.
#   G  prendersi per mano (e lasciarsi): chi guidi tira, l'altro cammina al suo fianco
#   H  abbracciarsi: si voltano l'uno verso l'altra e dondolano piano; muoversi scioglie l'abbraccio
# Le pose escono dai generatori (HandIdle, HandWalk, Hug): le distanze qui sotto sono le stesse
# di build_vespera.py e build_knight.py, così le mani si incontrano davvero.

const HOLD_SEP := 0.62       # mano nella mano: lei sta alla sinistra di lui, a questa distanza
const HUG_SEP := 0.30        # abbraccio: uno davanti all'altra
const REACH := 4.0           # più lontani di così non si raggiungono
const HUG_MIN := 1.2         # prima di questi secondi l'abbraccio non si scioglie da solo
const HUG_SETTLE := 0.6      # il tempo per avvicinarsi e stringersi
const HOLD_BREAK := 2.2      # se chi segue resta indietro (un ostacolo), la mano si lascia

var main: Node3D
var vespera: CharacterBody3D
var knight: CharacterBody3D
var holding: bool = false
var hugging: bool = false
var hug_time: float = 0.0
var hug_center: Vector3
var hug_side: Vector3
var hug_cam: Camera3D = null
var heart_tex: ImageTexture
var heart_timer: float = 0.0


func setup(main_node: Node3D) -> void:
	main = main_node
	vespera = main.player_node as CharacterBody3D
	knight = main.knight
	heart_tex = _make_heart()


func busy() -> bool:
	return holding or hugging


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo) or main.opening_active:
		return
	if event.keycode == KEY_G:
		if holding:
			_let_go("Le mani si lasciano, ma restano vicini.")
		elif not hugging:
			_take_hands()
	elif event.keycode == KEY_H:
		if hugging:
			_end_hug()
		else:
			_start_hug()


# ---------------------------------------------------------------- mano nella mano
func _take_hands() -> void:
	if not _ready_to_meet():
		return
	holding = true
	vespera.hand_hold = true
	knight.hand_hold = true
	_follower().partner_driven = true
	_hearts_at(_hand_point(), 2)
	_chime(660.0, 990.0)
	_say("Vespera prende la mano del suo cavaliere. Si cammina piano, insieme.")


func _let_go(text: String = "") -> void:
	holding = false
	for hero: CharacterBody3D in [vespera, knight]:
		hero.hand_hold = false
		hero.partner_driven = false
	if text != "":
		_say(text)


func _update_hold(delta: float) -> void:
	var leader: CharacterBody3D = main.controlled()
	var follower := _follower()
	# Tab passa il comando all'altro: ora tira lui o lei
	leader.partner_driven = false
	follower.partner_driven = true
	if _leader_busy(leader):
		_let_go()
		return
	var facing: float = leader.visual_root.rotation.y
	var left := Vector3(cos(facing), 0.0, -sin(facing))   # la sinistra di chi guarda verso +Z ruotato
	var anchor: Vector3 = leader.global_position + left * HOLD_SEP * (1.0 if leader == knight else -1.0)
	var gap := anchor - follower.global_position
	if Vector2(gap.x, gap.z).length() > HOLD_BREAK:
		_let_go("Un ostacolo li separa: le mani si lasciano.")
		return
	var pull := Vector2(gap.x, gap.z) * 9.0
	if pull.length() > 6.0:
		pull = pull.normalized() * 6.0
	follower.velocity.x = leader.velocity.x + pull.x
	follower.velocity.z = leader.velocity.z + pull.y
	if not follower.is_on_floor():
		follower.velocity.y -= 17.5 * delta
	follower.move_and_slide()
	follower.visual_root.rotation.y = lerp_angle(follower.visual_root.rotation.y, facing, minf(1.0, delta * 12.0))
	follower.visual_root.scale = Vector3.ONE
	var speed := Vector2(follower.velocity.x, follower.velocity.z).length()
	var ap: AnimationPlayer = follower.anim_player
	if speed > 0.3:
		_play(follower, "HandWalk", 0.2)
		ap.speed_scale = clampf(speed / follower.WALK_ANIM_SPEED, 0.6, 1.8)
		# stesso passo di chi guida: i piedi vanno a tempo
		var lead_ap: AnimationPlayer = leader.anim_player
		if lead_ap.current_animation == "HandWalk" and ap.current_animation_length > 0.0:
			var want := lead_ap.current_animation_position / lead_ap.current_animation_length
			var have := ap.current_animation_position / ap.current_animation_length
			if absf(wrapf(want - have, -0.5, 0.5)) > 0.12:
				ap.seek(want * ap.current_animation_length, true)
	else:
		_play(follower, "HandIdle", 0.3)
		ap.speed_scale = 1.0


func _leader_busy(leader: CharacterBody3D) -> bool:
	if leader.cutscene_locked:
		return true
	if leader == vespera:
		return vespera.seated or vespera.gesture_timer > 0.0 or vespera.magic.is_summoning or vespera.magic.cast_anim_timer > 0.0
	return knight.state != "move" or knight.guarding


# ---------------------------------------------------------------- abbraccio
func _start_hug() -> void:
	if not _ready_to_meet():
		return
	if holding:
		_let_go()
	hugging = true
	hug_time = 0.0
	heart_timer = 0.4
	var dir := knight.global_position - vespera.global_position
	dir.y = 0.0
	if dir.length() < 0.05:
		var f: float = vespera.visual_root.rotation.y
		dir = Vector3(sin(f), 0.0, cos(f))
	dir = dir.normalized()
	var mid := (vespera.global_position + knight.global_position) * 0.5
	hug_center = mid
	hug_side = _clear_side(mid, Vector3(dir.z, 0.0, -dir.x))
	for hero: CharacterBody3D in [vespera, knight]:
		hero.partner_driven = true
		hero.velocity = Vector3.ZERO
		hero.visual_root.rotation = Vector3(0.0, hero.visual_root.rotation.y, 0.0)
		hero.visual_root.scale = Vector3.ONE
	var v_to := mid - dir * HUG_SEP * 0.5
	var k_to := mid + dir * HUG_SEP * 0.5
	var t := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(vespera, "global_position", Vector3(v_to.x, vespera.global_position.y, v_to.z), HUG_SETTLE)
	t.tween_property(knight, "global_position", Vector3(k_to.x, knight.global_position.y, k_to.z), HUG_SETTLE)
	var yaw := atan2(dir.x, dir.z)
	t.tween_method(func(a: float) -> void: vespera.visual_root.rotation.y = a,
		vespera.visual_root.rotation.y, vespera.visual_root.rotation.y + wrapf(yaw - vespera.visual_root.rotation.y, -PI, PI), HUG_SETTLE * 0.7)
	t.tween_method(func(a: float) -> void: knight.visual_root.rotation.y = a,
		knight.visual_root.rotation.y, knight.visual_root.rotation.y + wrapf(yaw + PI - knight.visual_root.rotation.y, -PI, PI), HUG_SETTLE * 0.7)
	_play(vespera, "Hug", 0.55, true)
	_play(knight, "Hug", 0.55, true)
	knight.set_sword_visible(false)
	# una camera di lato che gira piano attorno ai due
	hug_cam = Camera3D.new()
	hug_cam.fov = 46.0
	hug_cam.near = 0.05
	main.add_child(hug_cam)
	_place_hug_cam()
	hug_cam.current = true
	_chime(520.0, 780.0)
	_say("Un abbraccio lungo, sotto la luna." if not main.is_day else "Un abbraccio lungo, nel sole della radura.")


func _update_hug(delta: float) -> void:
	hug_time += delta
	_place_hug_cam()
	heart_timer -= delta
	if heart_timer <= 0.0 and hug_time > HUG_SETTLE:
		heart_timer = randf_range(0.55, 0.95)
		_hearts_at(hug_center + Vector3(randf_range(-0.15, 0.15), 1.55, randf_range(-0.15, 0.15)), 1)
	if hug_time > HUG_MIN and _wants_to_move():
		_end_hug()


# Il lato da cui guardarli senza alberi o rocce in mezzo: si prova a girare attorno ai due
func _clear_side(mid: Vector3, side: Vector3) -> Vector3:
	var space := (main as Node3D).get_world_3d().direct_space_state
	var focus := mid + Vector3(0.0, 1.25, 0.0)
	for step: float in [0.0, PI, 0.6, -0.6, PI + 0.6, PI - 0.6, 1.2, -1.2]:
		var s := side.rotated(Vector3.UP, step)
		var clear := true
		for k: float in [0.35, 0.35 + 0.45]:   # inizio e fine della lenta rotazione della camera
			var eye := focus + s.rotated(Vector3.UP, k) * 3.0 + Vector3(0.0, 0.35, 0.0)
			var q := PhysicsRayQueryParameters3D.create(focus, eye, 1)
			if not space.intersect_ray(q).is_empty():
				clear = false
		if clear:
			return s
	return side


func _place_hug_cam() -> void:
	if hug_cam == null:
		return
	var a := 0.35 + hug_time * 0.06
	var around := hug_side.rotated(Vector3.UP, a)
	var focus := hug_center + Vector3(0.0, 1.25, 0.0)
	hug_cam.global_position = focus + around * 2.7 + Vector3(0.0, 0.35, 0.0)
	hug_cam.look_at(focus, Vector3.UP)


func _end_hug() -> void:
	hugging = false
	for hero: CharacterBody3D in [vespera, knight]:
		hero.partner_driven = false
	knight.set_sword_visible(true)
	_play(vespera, "Idle", 0.5)
	_play(knight, "Idle", 0.5)
	if hug_cam:
		hug_cam.queue_free()
		hug_cam = null
	var lead: CharacterBody3D = main.controlled()
	lead.cam.current = true


func _physics_process(delta: float) -> void:
	if knight == null:
		return
	if hugging:
		_update_hug(delta)
	elif holding:
		_update_hold(delta)


# ---------------------------------------------------------------- aiuti
func _follower() -> CharacterBody3D:
	return vespera if main.controlled() == knight else knight


func _ready_to_meet() -> bool:
	if vespera.cutscene_locked or knight.cutscene_locked:
		return false
	var gap := knight.global_position - vespera.global_position
	if Vector2(gap.x, gap.z).length() > REACH or absf(gap.y) > 1.2:
		_say("Sono troppo lontani: avvicinali (Tab per guidare l'altro).")
		return false
	if not vespera.is_on_floor() or not knight.is_on_floor():
		return false
	vespera.stand_up()
	vespera.gesture_timer = 0.0
	if vespera.magic.is_summoning:
		vespera.magic.is_summoning = false
		vespera.magic.circle_fade_time = 0.36
	if knight.state != "move":
		knight._enter("move")
	return true


func _hand_point() -> Vector3:
	var facing: float = knight.visual_root.rotation.y
	return knight.global_position + Vector3(cos(facing), 0.0, -sin(facing)) * 0.30 + Vector3(0.0, 1.0, 0.0)


func _play(hero: CharacterBody3D, clip: String, blend: float, restart: bool = false) -> void:
	var ap: AnimationPlayer = hero.anim_player
	if ap == null or not ap.has_animation(clip):
		return
	if ap.current_animation != clip or restart:
		ap.play(clip, blend)
		ap.speed_scale = 1.0


func _wants_to_move() -> bool:
	for key: Key in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SPACE]:
		if Input.is_key_pressed(key):
			return true
	return Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down").length() > 0.1


func _say(text: String) -> void:
	main.get_node("Interactions")._say(text)


func _chime(from: float, to: float) -> void:
	vespera._play_tone_sweep(from, to, 0.35, 0.22)


# Cuoricini che salgono e svaniscono
func _hearts_at(at: Vector3, count: int) -> void:
	for i in range(count):
		var s := Sprite3D.new()
		s.texture = heart_tex
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.shaded = false
		s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		s.pixel_size = 0.012
		s.modulate = Color(1.0, 0.62 + randf() * 0.2, 0.78, 0.0)
		s.no_depth_test = false
		main.add_child(s)
		s.global_position = at + Vector3(randf_range(-0.12, 0.12) * i, 0.0, randf_range(-0.12, 0.12) * i)
		var rise := randf_range(0.7, 1.1)
		var t := s.create_tween().set_parallel()
		t.tween_property(s, "modulate:a", 1.0, 0.25)
		t.tween_property(s, "global_position:y", s.global_position.y + rise, 1.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
		t.tween_property(s, "global_position:x", s.global_position.x + randf_range(-0.2, 0.2), 1.6)
		t.tween_property(s, "modulate:a", 0.0, 0.6).set_delay(1.0)
		t.chain().tween_callback(s.queue_free)


func _make_heart() -> ImageTexture:
	var n := 13
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in range(n):
		for x in range(n):
			# cuore implicito: (x² + y² - 1)³ - x² y³ <= 0
			var u := (x + 0.5 - n * 0.5) / (n * 0.42)
			var v := -(y + 0.5 - n * 0.52) / (n * 0.42)
			var f := pow(u * u + v * v - 1.0, 3.0) - u * u * v * v * v
			if f <= 0.0:
				var shade := 1.0 if (u < -0.25 and v > 0.25 and v < 0.75) else 0.0
				img.set_pixel(x, y, Color(1.0, 0.45 + 0.4 * shade, 0.62 + 0.3 * shade))
			elif f <= 0.35:
				img.set_pixel(x, y, Color(0.42, 0.08, 0.22))
	return ImageTexture.create_from_image(img)

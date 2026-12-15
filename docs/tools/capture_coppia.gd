extends SceneTree
# Screenshot della coppia per il README: mano nella mano e abbracci, di notte e di giorno, e il menù.
# Uso: Godot --path vespera_meadow_godot -s docs/tools/capture_coppia.gd -- <cartella>
# (per il README sono stati ridotti a 960x540)

var out := ""
var main: Node3D
var p: CharacterBody3D
var k: CharacterBody3D
var couple: Node


func _init() -> void:
	out = OS.get_cmdline_user_args()[0]
	_run()


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _key(code: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)


# Mette i due vicini, lei rivolta verso facing, lui alla sua destra
func _place(x: float, z: float, facing: float) -> void:
	var right := -Vector3(cos(facing), 0.0, -sin(facing))
	p.global_position = Vector3(x, main.terrain_height(x, z) + 0.05, z)
	p.visual_root.rotation = Vector3(0.0, facing, 0.0)
	var kp := p.global_position + right * 0.76
	k.global_position = Vector3(kp.x, main.terrain_height(kp.x, kp.z) + 0.05, kp.z)
	k.visual_root.rotation = Vector3(0.0, facing, 0.0)
	p.yaw = facing + PI
	k.yaw = p.yaw
	p.velocity = Vector3.ZERO
	k.velocity = Vector3.ZERO


func _walk(seconds: float) -> void:
	_key(KEY_W, true)
	await _frames(int(seconds * 60.0))
	_key(KEY_W, false)


func _run() -> void:
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var vp: SubViewport = scene.get_node("PSXContainer/SubViewport")
	main = vp.get_node("Main")
	p = main.get_node("Player")
	k = main.knight
	couple = main.get_node("Couple")
	main._end_opening_cutscene()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _frames(30)

	# 1. Di notte, mano nella mano verso il santuario (camera di gioco, da dietro)
	_place(0.4, 3.2, PI)
	p.pitch = -0.2
	await _frames(10)
	couple._take_hands()
	await _walk(1.4)
	_key(KEY_W, true)
	await _frames(20)
	await _shot("mano_notte")
	_key(KEY_W, false)

	# 2. La stessa passeggiata vista di tre quarti, davanti a loro
	_place(0.3, 7.0, 0.0)
	await _frames(5)
	_key(KEY_W, true)
	await _frames(40)
	var cam := Camera3D.new()
	cam.fov = 44.0
	main.add_child(cam)
	for i in range(30):
		var focus := (p.global_position + k.global_position) * 0.5 + Vector3(0.0, 1.05, 0.0)
		cam.global_position = focus + Vector3(1.4, 0.25, 2.6)
		cam.look_at(focus, Vector3.UP)
		cam.current = true
		await process_frame
	await _shot("mano_fronte")
	_key(KEY_W, false)
	cam.queue_free()
	couple._let_go()
	await _frames(20)

	# 3. L'abbraccio di notte, con i cuoricini (camera dell'abbraccio)
	_place(0.4, 14.0, PI * 0.5)
	p.cam.current = true
	await _frames(10)
	couple._start_hug()
	await _frames(170)
	await _shot("abbraccio_notte")
	couple._end_hug()
	await _frames(30)

	# 4. Di giorno, mano nella mano lungo la riva del lago
	main._toggle_day_night()
	_place(10.5, -10.0, deg_to_rad(120.0))
	await _frames(10)
	couple._take_hands()
	_key(KEY_W, true)
	await _frames(70)
	var cam2 := Camera3D.new()
	cam2.fov = 50.0
	main.add_child(cam2)
	for i in range(25):
		var f := Vector3(sin(p.visual_root.rotation.y), 0.0, cos(p.visual_root.rotation.y))
		var side := Vector3(f.z, 0.0, -f.x)
		var focus := (p.global_position + k.global_position) * 0.5 + Vector3(0.0, 1.0, 0.0)
		cam2.global_position = focus + f * 3.4 - side * 1.6 + Vector3(0.0, 0.45, 0.0)
		cam2.look_at(focus, Vector3.UP)
		cam2.current = true
		await process_frame
	await _shot("mano_giorno")
	_key(KEY_W, false)
	cam2.queue_free()
	couple._let_go()
	await _frames(20)

	# 5. L'abbraccio di giorno al belvedere
	_place(0.6, 13.6, 0.0)
	p.cam.current = true
	await _frames(10)
	couple._start_hug()
	await _frames(200)
	await _shot("abbraccio_giorno")
	couple._end_hug()
	await _frames(20)

	# 6. Il menù (Esc), sopra la radura di giorno
	_place(0.3, 4.0, PI)
	p.cam.current = true
	await _frames(20)
	var menu: Control = scene.get_node("HUD/Menu")
	menu.show_menu()
	await _frames(40)
	await _shot("menu")
	quit()

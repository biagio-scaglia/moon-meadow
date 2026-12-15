extends SceneTree
# Screenshot del Bosco delle Foglie per il README: l'arco nella radura, il passaggio mano nella mano,
# e i luoghi del bosco al tramonto e di notte.
# Uso: Godot --path vespera_meadow_godot -s docs/tools/capture_autunno.gd -- <cartella>

const Zone = preload("res://scripts/autumn_layout.gd")
const Layout = preload("res://scripts/map_layout.gd")

var out := ""
var main: Node3D
var p: CharacterBody3D
var k: CharacterBody3D
var couple: Node
var autumn: Node
var cam: Camera3D


func _init() -> void:
	out = OS.get_cmdline_user_args()[0]
	_run()


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("shot ", name)


func _key(code: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)


func _place(x: float, z: float, facing: float) -> void:
	var right := -Vector3(cos(facing), 0.0, -sin(facing))
	p.global_position = Vector3(x, main.terrain_height(x, z) + 0.05, z)
	p.visual_root.rotation = Vector3(0.0, facing, 0.0)
	var kp := p.global_position + right * 0.62
	k.global_position = Vector3(kp.x, main.terrain_height(kp.x, kp.z) + 0.05, kp.z)
	k.visual_root.rotation = Vector3(0.0, facing, 0.0)
	p.yaw = facing + PI
	k.yaw = p.yaw
	p.velocity = Vector3.ZERO
	k.velocity = Vector3.ZERO


func _view(from: Vector3, at: Vector3, fov: float = 55.0) -> void:
	cam.fov = fov
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	cam.current = true


func _ground(x: float, z: float, up: float) -> Vector3:
	return Vector3(x, main.terrain_height(x, z) + up, z)


func _wz(local: Vector2, up: float) -> Vector3:
	var w := Zone.to_world(local)
	return _ground(w.x, w.y, up)


func _run() -> void:
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var vp: SubViewport = scene.get_node("PSXContainer/SubViewport")
	main = vp.get_node("Main")
	p = main.get_node("Player")
	k = main.knight
	couple = main.get_node("Couple")
	autumn = main.get_node("Autumn")
	main._end_opening_cutscene()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	cam = Camera3D.new()
	main.add_child(cam)
	await _frames(30)

	# 1. L'arco nella radura, di notte: il velo dorato e le prime foglie
	var g := Layout.WEST_GATE
	_place(g.x + 5.5, g.y + 0.4, -PI * 0.5)
	p.cam.current = true
	await _frames(10)
	_view(_ground(g.x + 6.5, g.y + 3.2, 1.7), _ground(g.x, g.y, 1.4), 52.0)
	await _frames(20)
	await _shot("arco_radura")

	# 2. Da soli l'arco non si apre; mano nella mano sì
	p.cam.current = true
	couple._take_hands()
	await _frames(10)
	_key(KEY_W, true)
	for i in range(900):
		await process_frame
		_key(KEY_W, true)   # se la finestra perde il fuoco Godot rilascia i tasti
		if autumn.in_autumn:
			break
	_key(KEY_W, false)
	print("in_autumn=", autumn.in_autumn, " p=", p.global_position, " k=", k.global_position)
	await _frames(90)
	await _shot("arrivo_bosco")

	# 3. Il bosco di notte (si parte di notte), dall'alto della radura
	couple._let_go()
	_place(400.0, 6.0, PI)
	await _frames(10)
	_view(_wz(Vector2(2.0, 19.0), 4.5), _wz(Vector2(-2.0, -2.0), 1.0), 62.0)
	await _frames(30)
	await _shot("bosco_notte")

	# 4. L'altalena sotto il grande pino
	_view(_wz(Zone.SWING + Vector2(4.2, 4.5), 1.7), _wz(Zone.SWING, 1.1), 55.0)
	await _frames(20)
	await _shot("altalena")

	# 5. L'orto delle zucche
	var pc: Vector2 = Zone.PATCH.get_center()
	_view(_wz(pc + Vector2(-6.5, 6.0), 3.0), _wz(pc, 0.3), 55.0)
	await _frames(20)
	await _shot("orto_zucche")

	# 6. La panchina e un mucchio di foglie
	_place(Zone.to_world(Zone.BENCH).x - 1.6, Zone.BENCH.y, -PI * 0.5)
	_view(_wz(Zone.BENCH + Vector2(-4.5, 2.5), 1.6), _wz(Zone.BENCH, 0.7), 55.0)
	await _frames(20)
	await _shot("panchina")
	_view(_wz(Zone.PILES[0] + Vector2(3.0, 3.0), 1.6), _wz(Zone.PILES[0], 0.3), 55.0)
	await _frames(20)
	await _shot("mucchio")

	# 7. Al tramonto nel bosco
	main._toggle_day_night()
	_place(400.0, 8.0, PI)
	_view(_wz(Vector2(2.0, 19.0), 4.5), _wz(Vector2(-2.0, -2.0), 1.0), 62.0)
	await _frames(30)
	await _shot("bosco_tramonto")
	_view(_wz(pc + Vector2(-6.5, 6.0), 3.0), _wz(pc, 0.3), 55.0)
	await _frames(20)
	await _shot("orto_tramonto")

	# 8. Camera di gioco dietro di loro, nel bosco
	main._toggle_day_night()
	_place(400.0, 14.0, PI)
	p.cam.current = true
	couple._take_hands()
	for i in range(60):
		_key(KEY_W, true)
		await process_frame
	await _shot("passeggiata_bosco")
	_key(KEY_W, false)
	quit()

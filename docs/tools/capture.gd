extends SceneTree
# Cattura i fotogrammi per il README. Uso: vedi docs/tools/make_media.py

var out := ""

func _init() -> void:
	out = OS.get_cmdline_user_args()[0]
	_run()

func _frames(n: int) -> void:
	for i in range(n):
		await process_frame

func _shot(img: Image, name: String, i: int) -> void:
	img.save_png("%s/%s_%03d.png" % [out, name, i])

func _run() -> void:
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var vp: SubViewport = scene.get_node("PSXContainer/SubViewport")
	var main: Node3D = vp.get_node("Main")
	var p: CharacterBody3D = main.get_node("Player")
	main._end_opening_cutscene()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	scene.get_node("HUD").visible = false
	await _frames(20)

	# 1. Saluto davanti al santuario (la camera oscilla e torna al punto di partenza)
	p.set_cutscene_mode(true, "Wave")
	p.global_position = Vector3(0.0, main.terrain_height(0.0, 0.8) + 0.05, 0.8)
	p.visual_root.rotation = Vector3.ZERO
	var cam := Camera3D.new()
	cam.fov = 48.0
	main.add_child(cam)
	cam.current = true
	await _frames(20)
	for i in range(60):
		var a := 0.42 * sin(TAU * i / 60.0)
		var focus := p.global_position + Vector3(0.0, 1.2, 0.0)
		cam.global_position = focus + Vector3(sin(a) * 2.6, 0.25, cos(a) * 2.6)
		cam.look_at(focus, Vector3.UP)
		await process_frame
		_shot(root.get_texture().get_image(), "intro", i)

	# 2. Incantesimo che frantuma una roccia
	cam.queue_free()
	p.set_cutscene_mode(false)
	var rock: Node3D = null
	for r: Node3D in get_nodes_in_group("destructible_rock"):
		if rock == null or r.global_position.length() < rock.global_position.length():
			rock = r
	var target := rock.global_position + Vector3(0.0, 0.35, 0.0)
	var back := -Vector3(target.x, 0.0, target.z).normalized() * 6.0
	var at := target + back
	p.global_position = Vector3(at.x, main.terrain_height(at.x, at.z) + 0.05, at.z)
	p.yaw = atan2(back.x, back.z)
	p.pitch = atan2(target.y - (p.global_position.y + 1.25), 6.0)
	p.visual_root.rotation.y = p.yaw + PI
	# Camera di lato, per vedere insieme Vespera, il colpo e la roccia
	var side := Vector3(-back.z, 0.0, back.x).normalized()
	var watch := Camera3D.new()
	watch.fov = 64.0
	main.add_child(watch)
	var middle := p.global_position.lerp(rock.global_position, 0.4) + Vector3(0.0, 0.8, 0.0)
	watch.global_position = middle - side * 3.8 + back.normalized() * 2.4 + Vector3(0.0, 1.0, 0.0)
	watch.look_at(middle, Vector3.UP)
	watch.current = true
	await _frames(30)
	for i in range(54):
		if i == 6:
			p.magic._begin_summon()
		if i == 24:
			p.magic._release_spell()
		await process_frame
		_shot(root.get_texture().get_image(), "magia", i)

	watch.queue_free()

	# 3. Mappa dall'alto
	var top := Camera3D.new()
	top.projection = Camera3D.PROJECTION_ORTHOGONAL
	top.size = 64.0
	main.add_child(top)
	top.position = Vector3(0, 90, 0)
	top.rotation_degrees = Vector3(-90, 0, 0)
	top.current = true
	main._toggle_day_night()
	main.world_env.fog_enabled = false
	for n: GeometryInstance3D in main.find_children("*", "GeometryInstance3D", true, false):
		n.visibility_range_end = 0.0
	p.visible = false
	vp.get_parent().stretch_shrink = 1
	await _frames(20)
	root.get_texture().get_image().save_png(out + "/mappa_raw.png")
	scene.queue_free()

	# 4. Le animazioni affiancate: ogni clip fa un numero intero di cicli, così la GIF è senza stacchi
	var studio := SubViewport.new()
	studio.size = Vector2i(480, 220)
	studio.own_world_3d = true
	studio.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(studio)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.08, 0.16)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.85, 1.0)
	env.ambient_light_energy = 0.75
	var we := WorldEnvironment.new()
	we.environment = env
	studio.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 30, 0)
	sun.light_energy = 0.8
	studio.add_child(sun)
	var view := Camera3D.new()
	view.projection = Camera3D.PROJECTION_ORTHOGONAL
	view.size = 2.15
	view.position = Vector3(0, 0.88, 8)
	studio.add_child(view)
	var sets := [["Walk", 4], ["Run", 7], ["Wave", 2], ["Summon", 3]]
	var players: Array[AnimationPlayer] = []
	for k in range(sets.size()):
		var inst: Node3D = load("res://assets/vespera_ps1.glb").instantiate()
		inst.position.x = (k - 1.5) * 1.15
		inst.rotation.y = -0.6
		studio.add_child(inst)
		var ap: AnimationPlayer = inst.find_children("*", "AnimationPlayer", true, false)[0]
		ap.play(sets[k][0])
		ap.pause()
		players.append(ap)
	await _frames(10)
	for i in range(66):
		for k in range(sets.size()):
			var length: float = players[k].get_animation(sets[k][0]).length
			players[k].seek(fposmod(float(i * sets[k][1]) / 66.0, 1.0) * length, true)
		await process_frame
		await RenderingServer.frame_post_draw
		_shot(studio.get_texture().get_image(), "anim", i)

	# 5. Lo stesso per il cavaliere: corsa, combo, salto e giuramento
	for ap in players:
		ap.get_parent().queue_free()
	var ksets := [["Run", 6], ["Attack3", 1], ["Jump", 1], ["Kneel", 1]]
	var kplayers: Array[AnimationPlayer] = []
	for k in range(ksets.size()):
		var inst: Node3D = load("res://assets/cavaliere_ps1.glb").instantiate()
		inst.position.x = (k - 1.5) * 1.15
		inst.position.y = -0.12
		inst.scale = Vector3.ONE * 0.92
		inst.rotation.y = -0.6
		studio.add_child(inst)
		var ap: AnimationPlayer = inst.find_children("*", "AnimationPlayer", true, false)[0]
		ap.play(ksets[k][0])
		ap.pause()
		kplayers.append(ap)
	await _frames(10)
	for i in range(66):
		for k in range(ksets.size()):
			var length: float = kplayers[k].get_animation(ksets[k][0]).length
			kplayers[k].seek(fposmod(float(i * ksets[k][1]) / 66.0, 1.0) * length, true)
		await process_frame
		await RenderingServer.frame_post_draw
		_shot(studio.get_texture().get_image(), "cavaliere", i)
	quit()

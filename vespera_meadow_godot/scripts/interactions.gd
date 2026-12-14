extends Node3D
# Oggetti con cui interagire (tasto E) e il piccolo segreto delle zucche canterine.

const Layout = preload("res://scripts/map_layout.gd")
# Ordine giusto delle zucche: nord-ovest, sud-ovest, sud-est (lo dice una lapide)
const PUMPKINS := [Vector2(15.7, 8.9), Vector2(15.7, 17.1), Vector2(26.3, 17.1)]
const NOTES := [392.0, 494.0, 587.0]

const EPITAPHS := [
	"«Qui riposa un bibliotecario. Silenzio, per favore.»",
	"«Tre lanterne di zucca cantano per chi sa l'ordine.»",
	"«Prima quella a nord, accanto all'arco.»",
	"«Poi la sua sorella a sud, dall'altro lato del viale.»",
	"«Ultima quella che veglia alle spalle della cripta.»",
	"«Amò il tè più di ogni incantesimo.»",
]

var main: Node3D
var player: CharacterBody3D
var spots: Array[Dictionary] = []
var current: int = -1
var prompt_label: Label
var text_label: Label
var text_timer: float = 0.0
var melody: int = 0
var solved: bool = false
var candles_lit: bool = true
var shrine_light: OmniLight3D
var flames: Array[MeshInstance3D] = []
var wisps: Array[MeshInstance3D] = []
var view_cam: Camera3D = null
var view_timer: float = 0.0
var time: float = 0.0
var held_cup: Node3D
var skeleton: Skeleton3D
var hand_bone: int = -1


func setup(main_node: Node3D) -> void:
	main = main_node
	player = main.player_node as CharacterBody3D
	_build_hud()
	_build_flames()
	_build_cup()
	_register_spots()


func _build_hud() -> void:
	var hud: Node = get_node_or_null("/root/Root/HUD")
	if hud == null:
		hud = CanvasLayer.new()
		add_child(hud)
	prompt_label = _make_label(18, Color(1.0, 0.9, 0.62), -150.0)
	text_label = _make_label(20, Color(0.94, 0.96, 1.0), -108.0)
	hud.add_child(prompt_label)
	hud.add_child(text_label)


func _make_label(size: int, color: Color, top: float) -> Label:
	var settings := LabelSettings.new()
	settings.font_size = size
	settings.font_color = color
	settings.outline_size = 5
	settings.outline_color = Color(0.02, 0.02, 0.06, 0.95)
	var label := Label.new()
	label.label_settings = settings
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.anchor_right = 1.0
	label.anchor_top = 1.0
	label.anchor_bottom = 1.0
	label.offset_top = top
	label.offset_bottom = top + 36.0
	label.visible = false
	return label


func _add_spot(at: Vector2, radius: float, prompt: String, action: Callable) -> void:
	spots.append({"at": at, "radius": radius, "prompt": prompt, "action": action})


func _register_spots() -> void:
	_add_spot(Layout.SANCTUARY, 1.9, "Bevi il tè", _drink_tea)
	_add_spot(Layout.RUINS, 2.1, "Tocca il cristallo lunare", _touch_crystal)
	_add_spot(Vector2(0.0, 16.7), 1.4, "Siediti a guardare la luna", _watch_moon)
	_add_spot(Vector2(-12.4, 1.7), 1.7, "Candele dell'edicola", _toggle_candles)
	_add_spot(Vector2(7.7, -8.0), 1.6, "Osserva la panchina", _read_grave.bind("Qualcuno ha lasciato un lume e un teschio. «Torno subito», forse."))
	_add_spot(Vector2(22.2, 13.0), 1.5, "Porta della cripta", _crypt_door)
	var c := Layout.CEMETERY
	for i in range(3):
		var x := c.position.x + 2.3 + i * 2.5
		_add_spot(Vector2(x, c.get_center().y - 3.2), 0.95, "Leggi la lapide", _read_grave.bind(EPITAPHS[i]))
		_add_spot(Vector2(x, c.get_center().y + 3.2), 0.95, "Leggi la lapide", _read_grave.bind(EPITAPHS[i + 3]))
	for i in range(PUMPKINS.size()):
		_add_spot(PUMPKINS[i], 1.8, "Bussa sulla zucca", _knock_pumpkin.bind(i))


# Fiammelle dell'edicola, separate dal modello per poterle spegnere
func _build_flames() -> void:
	var mat := _glow(Color(1.0, 0.72, 0.30))
	var base: float = main.terrain_height(-12.4, 1.7)
	for offset: Vector3 in [Vector3(-12.4, 1.22, 1.7), Vector3(-12.1, 0.45, 2.5), Vector3(-12.9, 0.55, 0.9)]:
		var y: float = base if offset.y > 1.0 else main.terrain_height(offset.x, offset.z)
		var flame := _orb(0.05, mat)
		flame.position = Vector3(offset.x, y + offset.y, offset.z)
		flames.append(flame)
	shrine_light = OmniLight3D.new()
	shrine_light.position = Vector3(-12.4, base + 1.4, 1.7)
	shrine_light.light_color = Color(1.0, 0.68, 0.30)
	shrine_light.light_energy = 0.8
	shrine_light.omni_range = 4.0
	add_child(shrine_light)


func _glow(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


func _orb(radius: float, mat: Material) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.6
	sphere.radial_segments = 6
	sphere.rings = 3
	sphere.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = sphere
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


# Tazzina che segue la mano destra mentre si beve
func _build_cup() -> void:
	var found: Array = player.visual_root.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		return
	skeleton = found[0]
	hand_bone = skeleton.find_bone("Hand_R")
	held_cup = Node3D.new()
	add_child(held_cup)
	var china := _glow(Color(0.90, 0.91, 0.97))
	var tea := _glow(Color(0.30, 0.17, 0.10))
	var gold := _glow(Color(0.85, 0.68, 0.36))
	for part: Array in [[0.040, 0.030, 0.060, 0.0, china], [0.042, 0.042, 0.008, 0.028, gold], [0.034, 0.034, 0.004, 0.033, tea]]:
		var mesh := CylinderMesh.new()
		mesh.top_radius = part[0]
		mesh.bottom_radius = part[1]
		mesh.height = part[2]
		mesh.radial_segments = 8
		mesh.rings = 1
		mesh.material = part[4]
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position.y = part[3]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		held_cup.add_child(mi)
	held_cup.visible = false


func _update_cup() -> void:
	if held_cup == null:
		return
	var drinking: bool = player.seated and player.gesture_anim == "Drink" and player.anim_player.current_animation == "Drink"
	held_cup.visible = drinking
	var side := signf(player.global_position.x)
	var garden: Node = main.get_node("Garden")
	for key: float in garden.table_cups:
		(garden.table_cups[key] as Node3D).visible = not (drinking and key == side)
	if not drinking:
		return
	# Il palmo sta poco oltre il polso, lungo la direzione della mano a riposo
	var hand := skeleton.global_transform * skeleton.get_bone_global_pose(hand_bone)
	var palm := hand * (Vector3(-0.669, -0.743, 0.0) * 0.06)
	# La tazza resta dritta e si inclina verso il viso solo quando è in alto
	var lift := smoothstep(0.80, 1.00, palm.y - player.global_position.y)
	var right: Vector3 = player.visual_root.global_transform.basis.x.normalized()
	held_cup.global_transform = Transform3D(Basis(right, -0.7 * lift), palm + Vector3(0.0, 0.02, 0.0))


# ---------------------------------------------------------------- azioni
func _say(text: String, seconds: float = 4.5) -> void:
	text_label.text = text
	text_label.visible = true
	text_timer = seconds
	main._play_voice_blip(text.unicode_at(1))


func _tone(from: float, to: float, length: float) -> void:
	player._play_tone_sweep(from, to, length, 0.3)


# Si siede sulla sedia più vicina, rivolta verso il tavolo
func _drink_tea() -> void:
	var side := 1.0 if player.global_position.x >= 0.0 else -1.0
	var top: float = main.terrain_height(Layout.SANCTUARY.x, Layout.SANCTUARY.y) + 0.24
	player.sit_at(Vector3(side * 0.92, top, Layout.SANCTUARY.y + 0.05), -side * PI / 2.0, "Drink")
	_tone(520.0, 660.0, 0.2)
	main.get_node("Shades").heal()
	_say("Camomilla e menta lunare. Ancora tiepida: qualcuno ti aspettava.")


func _touch_crystal() -> void:
	player.play_gesture("Summon", 1.6)
	_tone(440.0, 1320.0, 0.34)
	main._toggle_day_night()
	_say("Il cristallo vibra: " + ("il sole risponde alla chiamata." if main.is_day else "la luna torna al suo posto."))


func _watch_moon() -> void:
	var floor_y: float = main.terrain_height(0.0, 16.0) + 0.26
	player.sit_at(Vector3(0.0, floor_y, 16.85), PI, "Sit")
	view_cam = Camera3D.new()
	view_cam.fov = 46.0
	view_cam.far = 260.0
	add_child(view_cam)
	var eye: Vector3 = player.global_position + Vector3(0.9, 2.0, 3.2)
	view_cam.look_at_from_position(eye, Vector3(0.0, eye.y + 6.0, -40.0))
	view_cam.current = true
	view_timer = 8.0
	_say("Da quassù la radura sembra trattenere il respiro.", 6.0)


func _end_view() -> void:
	if view_cam == null:
		return
	view_cam.queue_free()
	view_cam = null
	player.cam.current = true


func _toggle_candles() -> void:
	candles_lit = not candles_lit
	shrine_light.visible = candles_lit
	for flame in flames:
		flame.visible = candles_lit
	player.play_gesture("Crouch", 1.8)
	_tone(600.0 if candles_lit else 300.0, 900.0 if candles_lit else 140.0, 0.22)
	_say("Le fiammelle si riaccendono." if candles_lit else "Un soffio, e l'edicola resta al buio.", 3.0)


func _knock_pumpkin(index: int) -> void:
	player.play_gesture("Crouch", 1.1)
	_tone(NOTES[index], NOTES[index] * 1.02, 0.3)
	var at: Vector2 = PUMPKINS[index]
	player._spawn_spell_burst(Vector3(at.x, main.terrain_height(at.x, at.y) + 0.8, at.y), false)
	if solved:
		_say("La zucca canticchia, soddisfatta.", 2.5)
		return
	if index == melody:
		melody += 1
	else:
		melody = 1 if index == 0 else 0
	if melody == PUMPKINS.size():
		_solve()
	elif melody == 0:
		_say("La zucca stona. Il silenzio ricomincia da capo.", 3.0)
	else:
		_say("La zucca canta. (%d di 3)" % melody, 3.0)


func _solve() -> void:
	solved = true
	var mat := _glow(Color(0.60, 0.92, 1.0))
	for i in range(14):
		wisps.append(_orb(0.09, mat))
	_tone(523.0, 1568.0, 0.34)
	_say("La cripta sospira: le anime dei lumi escono a ballare.", 6.0)


func _read_grave(text: String) -> void:
	player.play_gesture("Crouch", 3.0)
	_say(text)


func _crypt_door() -> void:
	player.play_gesture("Bow" if solved else "Talk", 2.2)
	if solved:
		_say("La porta è socchiusa. Dentro, solo un biglietto: «Grazie per la musica.»", 6.0)
	else:
		_tone(180.0, 120.0, 0.25)
		_say("Sigillata. Qualcosa, là fuori, aspetta di essere ascoltato.")


# ---------------------------------------------------------------- ciclo
func _nearest() -> int:
	var here := Vector2(player.global_position.x, player.global_position.z)
	var best := -1
	var best_ratio := 1.0
	for i in range(spots.size()):
		var ratio: float = here.distance_to(spots[i]["at"]) / float(spots[i]["radius"])
		if ratio < best_ratio:
			best = i
			best_ratio = ratio
	return best


func interact() -> void:
	if player.seated:
		_end_view()
		player.stand_up()
		return
	if current < 0 or view_cam != null:
		return
	var at: Vector2 = spots[current]["at"]
	player.face_point(Vector3(at.x, player.global_position.y, at.y))
	(spots[current]["action"] as Callable).call()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo) or main.opening_active or main.knight_active:
		return
	match (event as InputEventKey).keycode:
		KEY_E:
			interact()
		KEY_X:  # siediti per terra / alzati
			if player.seated:
				_end_view()
				player.stand_up()
			elif player.is_on_floor():
				player.sit_at(player.global_position, player.visual_root.rotation.y, "SitGround")
		KEY_C:  # accovacciati / rialzati
			if player.gesture_timer > 0.0 and player.gesture_anim == "Crouch":
				player.gesture_timer = 0.0
			elif not player.seated:
				player.play_gesture("Crouch", INF)
		KEY_V:  # inchino
			if not player.seated:
				player.play_gesture("Bow", 2.0)


func _process(delta: float) -> void:
	time += delta
	_update_cup()
	current = -1 if main.opening_active or player.seated or main.knight_active else _nearest()
	prompt_label.visible = (current >= 0 or player.seated) and view_cam == null and text_timer <= 0.0 and not main.knight_active
	if prompt_label.visible:
		prompt_label.text = "[E]  " + ("Alzati" if player.seated else String(spots[current]["prompt"]))
	if text_timer > 0.0:
		text_timer -= delta
		text_label.visible = text_timer > 0.0
	if view_cam != null:
		view_timer -= delta
		if view_timer <= 0.0 or not player.seated:
			_end_view()
	var c := Layout.CEMETERY.get_center()
	for i in range(wisps.size()):
		var a := time * 0.5 + i * TAU / wisps.size()
		var r := 3.0 + 1.6 * sin(time * 0.7 + i)
		wisps[i].position = Vector3(c.x + cos(a) * r, Layout.CEMETERY_HEIGHT + 1.6 + sin(time * 1.6 + i * 1.3) * 0.7, c.y + sin(a) * r)

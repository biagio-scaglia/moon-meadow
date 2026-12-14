extends Node3D
# Le Ombre Erranti: compaiono di notte e inseguono chi stai guidando, Vespera o il suo cavaliere.
# Si sciolgono con due incantesimi o due colpi di spada (il terzo colpo e la picchiata valgono doppio).
# Il loro tocco toglie una luna; a zero si torna alla radura. Il tè le restituisce tutte.

const Shade = preload("res://scripts/shade.gd")
const Monster = preload("res://scripts/monster.gd")
const Collisions = preload("res://scripts/collisions.gd")
const HOMES := [Vector2(-15.5, -3.0), Vector2(-24.0, 9.0), Vector2(20.5, 13.0)]
# I mostri della notte (monster.gd) e dove vivono: un teschio alato sul camposanto,
# funghetti nel bosco a ovest, il Re Fungo tra le rovine
const MONSTERS := [
	["teschio", Vector2(23.5, 16.5)],
	["funghetto", Vector2(-27.0, 3.0)],
	["funghetto", Vector2(-23.5, 13.5)],
	["re_fungo", Vector2(-21.5, -8.5)],
]
const MAX_MOONS := 3
const RETURN_TIME := 45.0
const TOUCH := 0.85

var main: Node3D
var player: CharacterBody3D   # Vespera: i suoi incantesimi e i suoni
var shades: Array[Node3D] = []
var gone: Array[float] = []   # secondi prima che ogni ombra ricompaia
var moons: int = MAX_MOONS
var immune: float = 0.0
var seen: bool = false
var fainting: bool = false
var hud: Control
var veil: ColorRect


func setup(main_node: Node3D) -> void:
	main = main_node
	player = main.player_node as CharacterBody3D
	for at: Vector2 in HOMES:
		var shade: Node3D = Shade.new()
		add_child(shade)
		shade.setup(at, Callable(main, "terrain_height"))
		shades.append(shade)
		gone.append(0.0)
	for entry: Array in MONSTERS:
		var monster: Node3D = Monster.new()
		monster.configure(entry[0])
		add_child(monster)
		monster.setup(entry[1], Callable(main, "terrain_height"))
		shades.append(monster)
		gone.append(0.0)
	_build_hud()


func heal() -> void:
	moons = MAX_MOONS
	hud.queue_redraw()


func _build_hud() -> void:
	var layer: Node = get_node_or_null("/root/Root/HUD")
	if layer == null:
		layer = CanvasLayer.new()
		add_child(layer)
	veil = ColorRect.new()
	veil.anchor_right = 1.0
	veil.anchor_bottom = 1.0
	veil.color = Color(0.0, 0.0, 0.0, 0.0)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(veil)
	hud = Control.new()
	hud.anchor_left = 1.0
	hud.anchor_right = 1.0
	hud.offset_left = -130.0
	hud.offset_top = 52.0
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.draw.connect(_draw_moons)
	layer.add_child(hud)


func _draw_moons() -> void:
	for i in range(MAX_MOONS):
		var at := Vector2(20.0 + i * 38.0, 14.0)
		hud.draw_circle(at, 15.0, Color(0.04, 0.03, 0.08, 0.9))
		if i < moons:
			# falce: un disco d'oro morso da un disco scuro
			hud.draw_circle(at, 12.0, Color(1.0, 0.84, 0.45))
			hud.draw_circle(at + Vector2(6.0, -3.0), 10.0, Color(0.04, 0.03, 0.08))
		else:
			hud.draw_arc(at, 11.0, 0.0, TAU, 20, Color(0.45, 0.38, 0.62), 2.0)


func _physics_process(delta: float) -> void:
	var active: bool = not main.opening_active and not main.is_day
	hud.visible = not main.opening_active
	immune = maxf(0.0, immune - delta)
	var target: CharacterBody3D = main.controlled()
	for i in range(shades.size()):
		var shade := shades[i]
		if shade.dying > 0.0:
			shade.update_dying(delta)
			shade.visible = active and shade.dying > 0.0
			Collisions.set_solid(shade.solid, false)   # chi muore non blocca più il passo
			continue
		if gone[i] > 0.0:
			gone[i] -= delta
			# ricompare solo quando nessuno è vicino alla sua tana
			if gone[i] <= 0.0 and Vector2(target.global_position.x, target.global_position.z).distance_to(shade.home) < 16.0:
				gone[i] = 3.0
			elif gone[i] <= 0.0:
				shade.reset()
		shade.visible = active and gone[i] <= 0.0
		Collisions.set_solid(shade.solid, shade.visible)
		if not shade.visible or fainting:
			continue
		shade.update(delta, target.global_position, target.cutscene_locked)
		if shade.chasing and not seen:
			seen = true
			if shade.has_method("display_name"):
				_say("%s ti ha notato! Spada o incantesimi lo abbattono." % shade.display_name())
			elif target == player:
				_say("Un'Ombra ti ha vista. Il cerchio magico (F) la disperde; oppure corri.")
			else:
				_say("Un'Ombra! Due colpi di spada la sciolgono; la parata (tasto destro) la respinge.")
		_check_bolts(i)
		var flat := shade.global_position - target.global_position
		if gone[i] <= 0.0 and immune <= 0.0 and Vector2(flat.x, flat.z).length() < TOUCH and absf(flat.y) < 1.4:
			_hurt(shade, target)


# Colpo di spada: colpisce le Ombre nel settore davanti a chi attacca, e dice dove
func strike(origin: Vector3, forward: Vector3, reach: float, arc: float, amount: int) -> Array[Vector3]:
	var hits: Array[Vector3] = []
	for i in range(shades.size()):
		var shade := shades[i]
		if not shade.visible or gone[i] > 0.0 or shade.dying > 0.0:
			continue
		var to: Vector3 = shade.center() - origin
		var flat := Vector2(to.x, to.z)
		if flat.length() > reach + 0.35 or absf(to.y) > 1.6:
			continue
		if arc < 360.0 and flat.length() > 0.4 and absf(rad_to_deg(Vector2(forward.x, forward.z).angle_to(flat))) > arc * 0.5:
			continue
		hits.append(shade.center())
		_damage(i, Vector3(to.x, 0.0, to.z), amount)
	return hits


# L'Ombra visibile più vicina in una direzione (per orientare il colpo)
func nearest(from: Vector3, dir: Vector3, max_dist: float, max_angle: float) -> Node3D:
	var best: Node3D = null
	var best_dist := max_dist
	for i in range(shades.size()):
		var shade := shades[i]
		if not shade.visible or gone[i] > 0.0 or shade.dying > 0.0:
			continue
		var flat := Vector2(shade.global_position.x - from.x, shade.global_position.z - from.z)
		if flat.length() < best_dist and absf(rad_to_deg(Vector2(dir.x, dir.z).angle_to(flat))) < max_angle:
			best = shade
			best_dist = flat.length()
	return best


func _damage(index: int, dir: Vector3, amount: int) -> void:
	var shade := shades[index]
	shade.hit(dir, amount)
	if shade.health <= 0:
		gone[index] = RETURN_TIME
		player._play_tone_sweep(900.0, 110.0, 0.3, 0.34)
		if shade.has_method("display_name"):
			_say("%s cade e svanisce." % shade.display_name())   # resta visibile finché recita la morte
		else:
			shade.visible = false
			_say("L'Ombra si disfa in polvere di stelle.")


# Controlla il tratto percorso da ogni dardo, così colpisce anche un'ombra vicinissima
func _check_bolts(index: int) -> void:
	var shade := shades[index]
	for b in range(player.spell_bolts.size() - 1, -1, -1):
		var bolt: Dictionary = player.spell_bolts[b]
		var node: Node3D = bolt["node"]
		var to := node.global_position
		var from: Vector3 = bolt.get("prev", player.global_position + Vector3(0.0, 1.0, 0.0))
		var flat_from := Vector2(from.x, from.z)
		var flat_to := Vector2(to.x, to.z)
		var c := Vector2(shade.global_position.x, shade.global_position.z)
		var near := Geometry2D.get_closest_point_to_segment(c, flat_from, flat_to)
		var length := flat_from.distance_to(flat_to)
		var along := 0.0 if length < 0.001 else flat_from.distance_to(near) / length
		var height := lerpf(from.y, to.y, along) - shade.global_position.y
		if near.distance_to(c) > 0.6 or height < -0.3 or height > 2.1:
			continue
		var dir: Vector3 = bolt["vel"]
		player._spawn_spell_burst(shade.center(), false)
		node.queue_free()
		player.spell_bolts.remove_at(b)
		_damage(index, dir, 1)
		return
	for bolt: Dictionary in player.spell_bolts:
		bolt["prev"] = (bolt["node"] as Node3D).global_position


func _hurt(shade: Node3D, target: CharacterBody3D) -> void:
	var away := target.global_position - shade.global_position
	away.y = 0.0
	# la parata del cavaliere: l'Ombra rimbalza sulla lama e nessuna luna va persa
	if target.has_method("blocks") and target.blocks(shade.global_position):
		shade.hit(-away, 0)
		shade.rest = 1.0
		immune = 0.5
		target.on_block()
		return
	if shade.has_method("attack"):
		shade.attack()
	if target == player:
		main.get_node("Interactions")._end_view()
		player.stand_up()
	immune = 1.8
	shade.rest = 1.4
	moons -= 1
	hud.queue_redraw()
	target.velocity = away.normalized() * 10.0 + Vector3(0.0, 3.5, 0.0)
	target.visual_root.scale = Vector3(1.12, 0.86, 1.12)
	if target.has_method("take_hit"):
		target.take_hit()
	player._play_tone_sweep(220.0, 70.0, 0.26, 0.42)
	if moons <= 0:
		_faint(target)
		return
	veil.color = Color(0.45, 0.10, 0.55, 0.45)
	create_tween().tween_property(veil, "color:a", 0.0, 0.5)


func _faint(target: CharacterBody3D) -> void:
	fainting = true
	target.set_cutscene_mode(true, "Idle")
	veil.color = Color(0.02, 0.01, 0.05, 0.0)
	var tween := create_tween()
	tween.tween_property(veil, "color:a", 1.0, 0.7)
	tween.tween_callback(func() -> void:
		target.global_position = Vector3(0.0, 0.5, 0.0) if target == player else main.heroes.KNIGHT_SPAWN + Vector3(0.0, 0.6, 0.0)
		for i in range(shades.size()):
			shades[i].reset()
		heal()
	)
	tween.tween_property(veil, "color:a", 0.0, 0.9)
	tween.tween_callback(func() -> void:
		fainting = false
		immune = 2.0
		target.set_cutscene_mode(false)
		_say("Ti risvegli nella radura. La luna ti ha riportata indietro." if target == player else "Il cavaliere si rialza nella radura. La luna lo ha riportato indietro.")
	)


func _say(text: String) -> void:
	main.get_node("Interactions")._say(text)

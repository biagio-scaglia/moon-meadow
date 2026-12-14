extends Node
# I due eroi: Vespera e il suo cavaliere. Tab passa dall'uno all'altra; chi resta indietro rimane dov'è.

const KNIGHT_SPAWN := Vector3(1.25, 0.0, 0.35)  # al fianco di Vespera, rivolto come lei
const KNIGHT_HINT := "WASD: Muoviti  •  Clic Sx / F: Spada (3 colpi di fila)  •  Tasto Dx / Q: Parata  •  Spazio: Salta, poi Clic: Picchiata  •  Shift: Corri  •  V: Giuramento  •  T: Giorno/Notte  •  M: Musica  •  Tab: Vespera"

var main: Node3D
var player_node: CharacterBody3D
var knight: CharacterBody3D = null
var knight_active: bool = false
var vespera_hint: String = ""


func setup(main_node: Node3D) -> void:
	main = main_node
	player_node = main.player_node as CharacterBody3D
	_spawn_knight()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		switch_character()


func _physics_process(_delta: float) -> void:
	_separate_heroes()


func _spawn_knight() -> void:
	knight = load("res://scripts/knight.gd").new()
	knight.name = "Knight"
	# posizione prima di entrare in scena: mai, nemmeno per un frame, dentro Vespera
	knight.position = KNIGHT_SPAWN + Vector3(0.0, main.terrain_height(KNIGHT_SPAWN.x, KNIGHT_SPAWN.z) + 0.15, 0.0)
	main.add_child(knight)
	knight.setup(main, -0.3)
	knight.prewarm()
	if player_node:
		player_node.spring_arm.add_excluded_object(knight.get_rid())
		knight.spring_arm.add_excluded_object(player_node.get_rid())
	if main.hint_label:
		vespera_hint = main.hint_label.text


# Non si urtano, ma nemmeno si attraversano: chi guidi scivola via dall'altro
func _separate_heroes() -> void:
	if knight == null or player_node == null:
		return
	var a := controlled()
	var b: Node3D = player_node if knight_active else knight
	var d := Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z)
	if d.length() >= 0.55 or absf(a.global_position.y - b.global_position.y) > 1.5:
		return
	var n := d.normalized() if d.length() > 0.01 else Vector2(1.0, 0.0)
	a.global_position += Vector3(n.x, 0.0, n.y) * (0.55 - d.length())


# Chi stai guidando adesso: le Ombre, la musica e l'erba seguono lui o lei
func controlled() -> CharacterBody3D:
	return knight if knight_active else player_node as CharacterBody3D


# Tab: passa da Vespera al cavaliere e ritorno; chi resta indietro rimane dov'è
func switch_character() -> void:
	if main.opening_active or knight == null:
		return
	var from := controlled()
	if from.cutscene_locked:
		return
	main.get_node("Interactions")._end_view()
	knight_active = not knight_active
	var to := controlled()
	player_node.controlled = not knight_active
	knight.controlled = knight_active
	to.yaw = from.yaw
	to.pitch = from.pitch
	to.cam.current = true
	main.get_node("Music").player_node = to
	if main.hint_label:
		main.hint_label.text = KNIGHT_HINT if knight_active else vespera_hint

extends Node
# Colonna sonora: un brano per atmosfera, con dissolvenza incrociata in base a dove si è.
# I file si rigenerano con generators/build_ost.py. Tasto M: musica sì/no.

const Layout = preload("res://scripts/map_layout.gd")
const Autumn = preload("res://scripts/autumn_layout.gd")
const VOLUME_DB := {"carillon": -9.0, "valzer_luna_nera": -13.0, "betulla": -8.0}
const FADE_SPEED: float = 0.45  # 1 = dissolvenza in un secondo

var player_node: Node3D = null
var tracks := {}
var levels := {}
var muted: bool = false


func setup(player: Node3D) -> void:
	player_node = player
	for id: String in VOLUME_DB:
		var path := "res://assets/music/%s.wav" % id
		if not ResourceLoader.exists(path):
			continue
		var stream := (load(path) as AudioStreamWAV).duplicate() as AudioStreamWAV
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = int(stream.get_length() * stream.mix_rate)
		var p := AudioStreamPlayer.new()
		p.stream = stream
		p.volume_db = -80.0
		add_child(p)
		tracks[id] = p
		levels[id] = 0.0


func current_theme() -> String:
	if get_parent().opening_active:
		return "carillon"
	if player_node:
		var at := Vector2(player_node.global_position.x, player_node.global_position.z)
		if Autumn.contains(at.x, at.y):   # il bosco d'autunno, per ora, ha il brano sognante del lago
			return "betulla"
		if at.distance_to(Layout.RUINS) < 9.0 or Layout.lake_dist(at.x, at.y) < Layout.LAKE_RADIUS + 5.0:
			return "betulla"
		if Layout.cemetery_dist(at.x, at.y) < 3.0:
			return "carillon"
	return "valzer_luna_nera"


func _process(delta: float) -> void:
	var theme := current_theme()
	for id: String in tracks:
		var p: AudioStreamPlayer = tracks[id]
		var target := 1.0 if id == theme and not muted else 0.0
		levels[id] = move_toward(levels[id], target, delta * FADE_SPEED)
		if levels[id] > 0.0:
			if not p.playing:
				p.play()
			p.volume_db = VOLUME_DB[id] + linear_to_db(levels[id])
		elif p.playing:
			p.stop()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M:
		muted = not muted

extends Node
# La scena d'apertura in stile PS1: titolo sulla luna, tagli netti di inquadratura, finestra di
# dialogo blu col nome di chi parla, il cavaliere che giura in ginocchio, dissolvenza in nero.
# Spazio o Invio la saltano. Prima parte di main.gd.

const MOON_DIR := Vector3(0.0, 0.24, -0.97)   # come in sky.gd
const END_TIME := 22.6

# font a tema (licenza OFL, vedi assets/fonts): titolo inciso, nomi in capitali romane, testo da libro di fiabe
const FONT_TITLE := preload("res://assets/fonts/CinzelDecorative-Bold.ttf")
const FONT_NAME := preload("res://assets/fonts/Cinzel-Variable.ttf")
const FONT_TEXT := preload("res://assets/fonts/Alegreya-Variable.ttf")

# inquadrature: da t0 a t1, tagli netti fra l'una e l'altra
const SHOTS := [
	{"t0": 0.0, "t1": 5.0, "kind": "title"},
	{"t0": 5.0, "t1": 9.8, "kind": "two"},
	{"t0": 9.8, "t1": 14.6, "kind": "over_vespera"},
	{"t0": 14.6, "t1": 19.2, "kind": "low_knight"},
	{"t0": 19.2, "t1": END_TIME, "kind": "crane"},
]

# battute: chi parla, quando, e cosa fanno i due
const LINES := [
	{"t": 5.5, "end": 9.6, "who": "Vespera", "voice": 365.0,
		"text": "Anche stanotte la luna veglia sulla radura."},
	{"t": 10.5, "end": 14.4, "who": "Cavaliere del Sole", "voice": 185.0,
		"text": "La mia spada è vostra, Lady Vespera. Fino all'alba, e oltre."},
	{"t": 15.6, "end": 19.0, "who": "Vespera", "voice": 365.0,
		"text": "Allora alzati, mio cavaliere. Camminiamo insieme."},
]

var main: Node3D
var player_node: Node3D
var knight: Node3D = null
var opening_active: bool = true
var opening_time: float = 0.0
var cutscene_cam: Camera3D = null
var bar_top: ColorRect = null
var bar_bottom: ColorRect = null
var fade: ColorRect = null
var title_box: VBoxContainer = null
var dialog: Panel = null
var name_tag: Panel = null
var name_label: Label = null
var text_label: Label = null
var arrow: Polygon2D = null
var skip_label: Label = null
var letterbox_t: float = 1.0
var fade_out_t: float = -1.0                   # dopo la fine: dal nero al gioco
var voice_player: AudioStreamPlayer = null
var voice_playback: AudioStreamGeneratorPlayback = null
var voice_phase: float = 0.0
var line_idx: int = -1
var sub_full_text: String = ""
var sub_chars_shown: int = 0
var sub_char_accum: float = 0.0
var voice_freq: float = 365.0
var cues_done: Dictionary = {}


func setup(main_node: Node3D) -> void:
	main = main_node
	player_node = main.player_node
	_setup_voice_audio()
	_setup_opening_cutscene()


func _unhandled_input(event: InputEvent) -> void:
	if opening_active and event is InputEventKey and event.pressed and not event.echo \
			and (event.keycode == KEY_SPACE or event.keycode == KEY_ENTER):
		finish()


func _process(delta: float) -> void:
	var target_lb := 1.0 if opening_active else 0.0
	letterbox_t = lerpf(letterbox_t, target_lb, minf(1.0, delta * 5.0))
	if bar_top and bar_bottom:
		var h := 56.0 * letterbox_t
		bar_top.offset_top = -56.0 + h
		bar_top.offset_bottom = h
		bar_bottom.offset_top = -h
		bar_bottom.offset_bottom = 56.0 - h
	if opening_active:
		_process_opening_cutscene(delta)
	elif fade_out_t >= 0.0 and fade:
		fade_out_t += delta
		fade.color.a = clampf(1.0 - fade_out_t / 0.8, 0.0, 1.0)
		if fade.color.a <= 0.0:
			fade.visible = false
			fade_out_t = -1.0


# --------------------------------------------------------------------------- voce
func _setup_voice_audio() -> void:
	voice_player = AudioStreamPlayer.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.25
	voice_player.stream = gen
	voice_player.volume_db = -7.0
	add_child(voice_player)
	voice_player.play()
	voice_playback = voice_player.get_stream_playback() as AudioStreamGeneratorPlayback


# Un "bip" per lettera come nei giochi PS1; la voce bassa (il cavaliere) è più quadrata
func _play_voice_blip(ch_code: int, base: float = 365.0) -> void:
	if voice_playback == null:
		return
	var mix_rate := 22050.0
	var dur := 0.028 if base > 300.0 else 0.034
	var frames := int(mix_rate * dur)
	if voice_playback.get_frames_available() < frames:
		return
	var freq := base + float((ch_code * 17) % 7) * base * 0.038
	var square := 0.0 if base > 300.0 else 0.35
	for i in range(frames):
		var t := float(i) / float(frames)
		var env := sin(t * PI)
		var s := sin(voice_phase) * 0.72 + sin(voice_phase * 2.0) * 0.22 + sin(voice_phase * 3.0) * 0.06
		s = lerpf(s, signf(sin(voice_phase)) * 0.6, square)
		var sample := s * env * 0.34
		voice_playback.push_frame(Vector2(sample, sample))
		voice_phase = fmod(voice_phase + TAU * freq / mix_rate, TAU)


# --------------------------------------------------------------------------- interfaccia
func _weighted(font: Font, weight: int) -> FontVariation:
	var fv := FontVariation.new()
	fv.base_font = font
	fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return fv


func _label(size: int, color: Color, outline: int = 0, font: Font = null) -> Label:
	var ls := LabelSettings.new()
	ls.font = font
	ls.font_size = size
	ls.font_color = color
	if outline > 0:
		ls.outline_size = outline
		ls.outline_color = Color(0.02, 0.02, 0.06, 0.95)
	ls.shadow_size = 1
	ls.shadow_color = Color(0.0, 0.0, 0.0, 0.85)
	ls.shadow_offset = Vector2(2, 2)
	var l := Label.new()
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _window_style(bg: Color) -> StyleBoxFlat:
	# la classica finestra blu dei giochi di ruolo PS1: bordo chiaro doppio, angoli appena tondi
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = Color(0.88, 0.90, 1.0, 1.0)
	st.set_border_width_all(3)
	st.set_corner_radius_all(5)
	st.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	st.shadow_size = 4
	st.shadow_offset = Vector2(3, 3)
	st.set_content_margin_all(14)
	return st


func _bar(top: bool) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(0.0, 0.0, 0.0, 1.0)
	r.anchor_right = 1.0
	r.anchor_top = 0.0 if top else 1.0
	r.anchor_bottom = r.anchor_top
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _setup_opening_cutscene() -> void:
	cutscene_cam = Camera3D.new()
	cutscene_cam.fov = 46.0
	cutscene_cam.near = 0.05
	cutscene_cam.far = 260.0
	main.add_child(cutscene_cam)
	cutscene_cam.current = true

	var hud: Node = main.hud
	if main.hint_label:
		main.hint_label.visible = false

	bar_top = _bar(true)
	bar_top.offset_bottom = 56.0
	hud.add_child(bar_top)
	bar_bottom = _bar(false)
	bar_bottom.offset_top = -56.0
	hud.add_child(bar_bottom)

	# finestra di dialogo
	dialog = Panel.new()
	dialog.add_theme_stylebox_override("panel", _window_style(Color(0.05, 0.07, 0.30, 0.90)))
	dialog.anchor_left = 0.16
	dialog.anchor_right = 0.84
	dialog.anchor_top = 1.0
	dialog.anchor_bottom = 1.0
	dialog.offset_top = -178.0
	dialog.offset_bottom = -72.0
	dialog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dialog.visible = false
	hud.add_child(dialog)

	text_label = _label(23, Color(0.97, 0.97, 1.0), 0, _weighted(FONT_TEXT, 500))
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.anchor_right = 1.0
	text_label.anchor_bottom = 1.0
	text_label.offset_left = 22.0
	text_label.offset_top = 20.0
	text_label.offset_right = -36.0
	text_label.offset_bottom = -12.0
	dialog.add_child(text_label)

	# triangolino che lampeggia quando la frase è finita
	arrow = Polygon2D.new()
	arrow.polygon = PackedVector2Array([Vector2(-7, -4), Vector2(7, -4), Vector2(0, 5)])
	arrow.color = Color(1.0, 0.86, 0.45)
	arrow.visible = false
	dialog.add_child(arrow)

	name_tag = Panel.new()
	name_tag.add_theme_stylebox_override("panel", _window_style(Color(0.16, 0.10, 0.34, 0.95)))
	name_tag.offset_left = 18.0
	name_tag.offset_top = -22.0
	name_tag.offset_right = 230.0
	name_tag.offset_bottom = 14.0
	dialog.add_child(name_tag)
	name_label = _label(17, Color(1.0, 0.86, 0.45), 0, _weighted(FONT_NAME, 700))
	name_label.anchor_right = 1.0
	name_label.anchor_bottom = 1.0
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_tag.add_child(name_label)

	skip_label = _label(15, Color(0.82, 0.85, 0.90, 0.7), 0, FONT_TEXT)
	skip_label.text = "[Spazio] Salta"
	skip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	skip_label.anchor_right = 1.0
	skip_label.anchor_top = 1.0
	skip_label.anchor_bottom = 1.0
	skip_label.offset_right = -22.0
	skip_label.offset_top = -38.0
	skip_label.offset_bottom = -14.0
	hud.add_child(skip_label)

	# nero di apertura e di chiusura, sopra a tutto tranne il titolo
	fade = ColorRect.new()
	fade.color = Color(0.0, 0.0, 0.0, 1.0)
	fade.anchor_right = 1.0
	fade.anchor_bottom = 1.0
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(fade)

	# titolo sulla luna
	title_box = VBoxContainer.new()
	title_box.anchor_right = 1.0
	title_box.anchor_bottom = 1.0
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_box.modulate.a = 0.0
	hud.add_child(title_box)
	var title := _label(76, Color(0.93, 0.90, 1.0), 6, FONT_TITLE)
	title.text = "Vespera"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_box.add_child(title)
	var subtitle := _label(22, Color(1.0, 0.86, 0.45), 3, _weighted(FONT_NAME, 600))
	subtitle.text = "~  La Radura Lunare  ~"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_box.add_child(subtitle)

	if player_node and player_node.has_method("set_cutscene_mode"):
		player_node.set_cutscene_mode(true, "Idle")


# --------------------------------------------------------------------------- regia
func _cue(key: String, at: float) -> bool:
	# vero una sola volta, quando il tempo passa "at"
	if opening_time >= at and not cues_done.has(key):
		cues_done[key] = true
		return true
	return false


func _knight() -> Node3D:
	if knight == null and main.heroes != null:
		knight = main.heroes.knight
	return knight


func _start_line(idx: int) -> void:
	line_idx = idx
	var l: Dictionary = LINES[idx]
	sub_full_text = l["text"]
	voice_freq = l["voice"]
	sub_chars_shown = 0
	sub_char_accum = 0.0
	name_label.text = l["who"]
	text_label.text = ""
	dialog.visible = true


func finish() -> void:
	if not opening_active:
		return
	opening_active = false
	if cutscene_cam:
		cutscene_cam.current = false
	for c: Control in [dialog, skip_label, title_box]:
		if c:
			c.visible = false
	if main.hint_label:
		main.hint_label.visible = true
	if player_node and player_node.has_method("set_cutscene_mode"):
		player_node.set_cutscene_mode(false)
	var k := _knight()
	if k and k.has_method("set_cutscene_mode"):
		k.set_cutscene_mode(false)     # si rialza se era ancora in ginocchio
	# dal nero (o da dove si è saltato) al gioco
	if fade:
		fade.visible = true
		fade.color.a = maxf(fade.color.a, 0.85)
		fade_out_t = 0.0


func _process_opening_cutscene(delta: float) -> void:
	opening_time += delta
	if opening_time >= END_TIME:
		finish()
		return
	var p_pos: Vector3 = player_node.global_position if player_node else Vector3.ZERO
	var k := _knight()
	var k_pos: Vector3 = k.global_position if k else p_pos + Vector3(1.25, 0.0, 0.35)

	# i due si guardano; poi recitano
	if k and _cue("pose", 0.0):
		k.set_cutscene_mode(true, "Idle")
		k._face(p_pos - k_pos)
		player_node.face_point(k_pos)
	if _cue("v_talk1", 5.5):
		player_node.set_cutscene_anim("Talk")
	if _cue("v_idle1", 9.4):
		player_node.set_cutscene_anim("Idle")
	if k and _cue("k_kneel", 10.1):
		k._enter("kneel")
		k._play("Kneel", 0.2, true)
	if _cue("v_bow", 14.6):
		player_node.set_cutscene_anim("Bow")
	if _cue("v_talk2", 15.8):
		player_node.set_cutscene_anim("Talk")
	if k and _cue("k_rise", 17.6):
		k._enter("move")               # "alzati": torna in piedi
	if _cue("v_idle2", 19.0):
		player_node.set_cutscene_anim("Idle")

	# nero: apertura e chiusura
	var fa := 1.0 - clampf(opening_time / 1.4, 0.0, 1.0)
	fa = maxf(fa, clampf((opening_time - (END_TIME - 1.1)) / 1.0, 0.0, 1.0))
	fade.color.a = fa

	# titolo
	title_box.modulate.a = clampf((opening_time - 1.0) / 1.0, 0.0, 1.0) * (1.0 - clampf((opening_time - 3.9) / 0.8, 0.0, 1.0))

	# battute
	var want := -1
	for i in range(LINES.size()):
		if opening_time >= LINES[i]["t"] and opening_time < LINES[i]["end"]:
			want = i
	if want != line_idx:
		if want >= 0:
			_start_line(want)
		else:
			line_idx = -1
			dialog.visible = false
	if line_idx >= 0:
		if sub_chars_shown < sub_full_text.length():
			sub_char_accum += delta * 30.0
			while sub_char_accum >= 1.0 and sub_chars_shown < sub_full_text.length():
				sub_char_accum -= 1.0
				sub_chars_shown += 1
				var ch := sub_full_text[sub_chars_shown - 1]
				if ch != " " and ch != "." and ch != ",":
					_play_voice_blip(ch.unicode_at(0), voice_freq)
			text_label.text = sub_full_text.substr(0, sub_chars_shown)
		arrow.position = Vector2(dialog.size.x - 26.0, dialog.size.y - 20.0)
		arrow.visible = sub_chars_shown >= sub_full_text.length() and fmod(opening_time, 0.6) < 0.38

	_camera(p_pos, k_pos)


func _camera(p_pos: Vector3, k_pos: Vector3) -> void:
	var shot: Dictionary = SHOTS[0]
	for s: Dictionary in SHOTS:
		if opening_time >= s["t0"]:
			shot = s
	var t := smoothstep(0.0, 1.0, (opening_time - float(shot["t0"])) / (float(shot["t1"]) - float(shot["t0"])))
	var mid := (p_pos + k_pos) * 0.5
	var d := Vector3(k_pos.x - p_pos.x, 0.0, k_pos.z - p_pos.z).normalized()
	var n := Vector3(-d.z, 0.0, d.x)
	if n.dot(-MOON_DIR) < 0.0:
		n = -n                          # sempre dal lato opposto alla luna: la luna fa da sfondo
	var cam_pos: Vector3
	var look: Vector3
	match shot["kind"]:
		"title":
			# dalla luna si scende sulla radura
			cam_pos = mid + n * 5.6 + d * 0.6 + Vector3(0.0, 1.5 - 0.2 * t, 0.0)
			var t2 := smoothstep(0.0, 1.0, clampf((opening_time - 2.2) / 2.8, 0.0, 1.0))
			look = (cam_pos + MOON_DIR * 40.0).lerp(mid + Vector3(0.0, 1.1, 0.0), t2)
		"two":
			cam_pos = mid + n * lerpf(3.5, 2.9, t) + Vector3(0.0, 1.2, 0.0)
			look = mid + Vector3(0.0, 1.25, 0.0)
		"over_vespera":
			cam_pos = p_pos - d * 1.25 + n * 0.95 + Vector3(0.0, 1.75, 0.0)
			look = k_pos + Vector3(0.0, lerpf(1.25, 0.85, t), 0.0)
		"low_knight":
			cam_pos = k_pos + d * 1.35 + n * lerpf(1.35, 1.15, t) + Vector3(0.0, 0.95, 0.0)
			look = p_pos + Vector3(0.0, 1.42, 0.0)
		_:
			# gru: si alza e si allontana, la luna torna in alto
			cam_pos = mid + n * lerpf(3.2, 6.8, t) + Vector3(0.0, lerpf(1.4, 4.2, t), 0.0)
			look = mid + Vector3(0.0, lerpf(1.1, 0.6, t), 0.0)
	cutscene_cam.global_position = cam_pos
	cutscene_cam.look_at(look, Vector3.UP)

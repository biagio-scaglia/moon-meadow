extends Control
# Il menù: Esc lo apre e lo chiude, e intanto il gioco si ferma.
# A sinistra le cose da fare insieme (anche col mouse), a destra i comandi di chi stai guidando.
# In un angolo resta solo un'etichetta piccola, "Esc · Menù": niente più righe di tasti sullo schermo.

const CREAM := Color(1.0, 0.93, 0.80)
const PINK := Color(1.0, 0.62, 0.78)
const ROSE := Color(1.0, 0.80, 0.88)
const PLUM := Color(0.17, 0.11, 0.28, 0.96)
const PLUM_LIGHT := Color(0.29, 0.20, 0.44)
const INK := Color(0.33, 0.13, 0.27)

const VESPERA_KEYS := [
	["W A S D", "Esplora"], ["Shift", "Corri"], ["Spazio", "Salta"], ["E", "Tocca le cose vicine"],
	["X", "Siediti sull'erba"], ["C", "Chinati"], ["V", "Inchino"], ["F", "Cerchio magico"], ["Mouse", "Guarda intorno"],
]
const KNIGHT_KEYS := [
	["W A S D", "Esplora"], ["Shift", "Corri"], ["Spazio", "Salta"], ["V", "Giuramento in ginocchio"],
	["F", "Spada (spacca le rocce)"], ["Q", "In guardia"], ["Mouse", "Guarda intorno"],
]

var main: Node3D
var badge: PanelContainer   # l'etichetta nell'angolo: main.hint_label la mostra o la nasconde
var panel: PanelContainer
var keys_title: Label
var keys_grid: GridContainer
var hand_button: Button
var music_button: Button
var guide_button: Button
var open: bool = false
var pop: float = 1.0      # piccolo rimbalzo all'apertura
var center: CenterContainer
var time: float = 0.0
var floaters: Array[Vector4] = []   # cuori che salgono sullo sfondo: x, y, grandezza, velocità


func setup(main_node: Node3D) -> void:
	main = main_node
	name = "Menu"
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	for i in range(26):
		floaters.append(Vector4(randf(), randf(), randf_range(7.0, 20.0), randf_range(0.02, 0.06)))
	_build_badge()
	_build_panel()


# ---------------------------------------------------------------- costruzione
func _build_badge() -> void:
	badge = PanelContainer.new()
	badge.name = "Hint"
	badge.position = Vector2(18.0, 14.0)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_stylebox_override("panel", _box(Color(0.17, 0.11, 0.28, 0.72), 16, Color(PINK, 0.8), 2, Vector4(10, 4, 14, 4)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	badge.add_child(row)
	row.add_child(_heart_icon(16.0, PINK))
	row.add_child(_key_chip("Esc", 14))
	row.add_child(_label("Menù", 16, CREAM))
	get_parent_or_hud().add_child(badge)


func get_parent_or_hud() -> Node:
	return get_parent() if get_parent() else main.hud


func _build_panel() -> void:
	panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(860.0, 0.0)
	panel.add_theme_stylebox_override("panel", _box(PLUM, 30, PINK, 3, Vector4(38, 30, 38, 26), 18))
	# il centratore tiene il pannello in mezzo a qualunque finestra
	center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	panel.add_child(col)

	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", 14)
	title_row.add_child(_heart_icon(26.0, PINK))
	title_row.add_child(_label("Vespera e il suo Cavaliere", 38, CREAM))
	title_row.add_child(_heart_icon(26.0, PINK))
	col.add_child(title_row)
	var sub := _label("Una passeggiata nella radura, mano nella mano.", 19, ROSE)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	col.add_child(_hearts_divider())

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 34)
	col.add_child(body)

	# a sinistra: le cose da fare
	var actions := VBoxContainer.new()
	actions.custom_minimum_size.x = 330.0
	actions.add_theme_constant_override("separation", 10)
	body.add_child(actions)
	actions.add_child(_label("Insieme", 22, PINK))
	hand_button = _button("Mano nella mano", "G", _on_hand)
	actions.add_child(hand_button)
	actions.add_child(_button("Un abbraccio", "H", _on_hug))
	actions.add_child(_label("La radura", 22, PINK))
	actions.add_child(_button("Giorno o notte", "T", _on_day))
	music_button = _button("Musica", "M", _on_music)
	actions.add_child(music_button)
	guide_button = _button("Guida il cavaliere", "Tab", _on_switch)
	actions.add_child(guide_button)
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 4.0
	actions.add_child(spacer)
	actions.add_child(_button("Torna a esplorare", "Esc", close, true))

	# a destra: i comandi di chi stai guidando
	var keys := VBoxContainer.new()
	keys.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	keys.add_theme_constant_override("separation", 10)
	body.add_child(keys)
	keys_title = _label("", 22, PINK)
	keys.add_child(keys_title)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _box(Color(PLUM_LIGHT, 0.55), 20, Color(ROSE, 0.25), 1, Vector4(20, 16, 20, 16)))
	keys.add_child(card)
	keys_grid = GridContainer.new()
	keys_grid.columns = 2
	keys_grid.add_theme_constant_override("h_separation", 16)
	keys_grid.add_theme_constant_override("v_separation", 9)
	card.add_child(keys_grid)

	var foot := _label("Il gioco aspetta finché il menù è aperto.", 15, Color(ROSE, 0.7))
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(foot)


func _box(bg: Color, radius: int, border: Color, border_w: int, pad: Vector4, shadow: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.content_margin_left = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_right = pad.z
	sb.content_margin_bottom = pad.w
	sb.anti_aliasing = true
	if shadow > 0:
		sb.shadow_color = Color(0.05, 0.0, 0.08, 0.55)
		sb.shadow_size = shadow
		sb.shadow_offset = Vector2(0.0, 6.0)
	return sb


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _key_chip(text: String, size: int = 16) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_theme_stylebox_override("panel", _box(Color(1.0, 0.95, 0.97), 9, PINK, 2, Vector4(9, 1, 9, 2)))
	var l := _label(text, size, INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip.add_child(l)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return chip


func _button(text: String, key: String, action: Callable, soft: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0.0, 46.0)
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", 20)
	var base := Color(PLUM_LIGHT, 0.6) if soft else PLUM_LIGHT
	b.add_theme_stylebox_override("normal", _box(base, 23, Color(PINK, 0.55), 2, Vector4(22, 4, 70, 4)))
	b.add_theme_stylebox_override("hover", _box(PINK, 23, CREAM, 2, Vector4(22, 4, 70, 4)))
	b.add_theme_stylebox_override("pressed", _box(Color(0.95, 0.5, 0.68), 23, CREAM, 2, Vector4(22, 4, 70, 4)))
	b.add_theme_stylebox_override("focus", _box(Color(0, 0, 0, 0), 23, CREAM, 3, Vector4(22, 4, 70, 4)))
	b.add_theme_color_override("font_color", CREAM)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_pressed_color", INK)
	b.add_theme_color_override("font_focus_color", CREAM)
	b.pressed.connect(action)
	var chip := _key_chip(key, 15)
	chip.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	chip.position = Vector2(-62.0, -13.0)
	b.add_child(chip)
	b.mouse_entered.connect(func() -> void: b.grab_focus())
	return b


# Un cuore disegnato (i font non hanno sempre il simbolo)
func _heart_icon(size: float, color: Color) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(size, size)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void: _draw_heart(c, Vector2(size, size) * 0.5, size * 0.5, color))
	return c


func _hearts_divider() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0.0, 26.0)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		var mid := c.size * 0.5
		c.draw_line(Vector2(40.0, mid.y), Vector2(mid.x - 26.0, mid.y), Color(PINK, 0.45), 2.0, true)
		c.draw_line(Vector2(mid.x + 26.0, mid.y), Vector2(c.size.x - 40.0, mid.y), Color(PINK, 0.45), 2.0, true)
		_draw_heart(c, mid + Vector2(-13.0, 0.0), 6.0, Color(ROSE, 0.7))
		_draw_heart(c, mid, 8.0, PINK)
		_draw_heart(c, mid + Vector2(13.0, 0.0), 6.0, Color(ROSE, 0.7))
	)
	return c


static func _draw_heart(ci: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(28):
		var t := TAU * i / 28.0
		var x := 16.0 * pow(sin(t), 3.0)
		var y := 13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)
		pts.append(center + Vector2(x, -y - 2.0) * (radius / 16.0))
	ci.draw_colored_polygon(pts, color)


# ---------------------------------------------------------------- apri / chiudi
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_ESCAPE and not main.opening_active:
		if open:
			close()
		else:
			show_menu()
		get_viewport().set_input_as_handled()
	elif open:
		# le scorciatoie funzionano anche a menù aperto
		match event.keycode:
			KEY_G: _on_hand()
			KEY_H: _on_hug()
			KEY_T: _on_day()
			KEY_M: _on_music()
			KEY_TAB: _on_switch()
			_: return
		get_viewport().set_input_as_handled()


func show_menu() -> void:
	open = true
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh()
	badge.visible = false
	pop = 0.86
	_fit()
	panel.modulate.a = 0.0
	modulate.a = 0.0
	var t := create_tween().set_parallel()
	t.tween_property(self, "modulate:a", 1.0, 0.18)
	t.tween_property(panel, "modulate:a", 1.0, 0.2)
	t.tween_property(self, "pop", 1.0, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	hand_button.grab_focus()


func close() -> void:
	if not open:
		return
	open = false
	badge.visible = not main.opening_active
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var t := create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.14)
	t.tween_callback(func() -> void: visible = open)


func _refresh() -> void:
	var couple: Node = main.get_node_or_null("Couple")
	hand_button.text = "Lasciatevi la mano" if couple and couple.holding else "Mano nella mano"
	var music: Node = main.get_node_or_null("Music")
	music_button.text = "Musica: spenta" if music and music.muted else "Musica: accesa"
	var knight_on: bool = main.knight_active
	guide_button.text = "Guida Vespera" if knight_on else "Guida il cavaliere"
	keys_title.text = "Comandi del cavaliere" if knight_on else "Comandi di Vespera"
	for c in keys_grid.get_children():
		c.queue_free()
	for pair: Array in (KNIGHT_KEYS if knight_on else VESPERA_KEYS):
		keys_grid.add_child(_key_chip(pair[0], 15))
		keys_grid.add_child(_label(pair[1], 18, CREAM))


# ---------------------------------------------------------------- azioni
func _couple_do(method: String) -> void:
	close()
	var couple: Node = main.get_node_or_null("Couple")
	if couple:
		couple.call(method)


func _on_hand() -> void:
	var couple: Node = main.get_node_or_null("Couple")
	if couple and couple.holding:
		_couple_do("_let_go")
	else:
		_couple_do("_take_hands")


func _on_hug() -> void:
	_couple_do("_start_hug")


func _on_day() -> void:
	main._toggle_day_night()


func _on_music() -> void:
	var music: Node = main.get_node_or_null("Music")
	if music:
		music.muted = not music.muted
	_refresh()


func _on_switch() -> void:
	main.switch_character()
	_refresh()


# Copre tutta la finestra e, se è piccola, rimpicciolisce il pannello perché ci stia intero
func _fit() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	var need := panel.get_combined_minimum_size() + Vector2(48.0, 48.0)
	var k := minf(1.0, minf(size.x / need.x, size.y / need.y))
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2.ONE * k * pop


# ---------------------------------------------------------------- sfondo
func _process(delta: float) -> void:
	if not visible:
		return
	_fit()
	time += delta
	for i in range(floaters.size()):
		var f := floaters[i]
		f.y -= f.w * delta
		if f.y < -0.08:
			f = Vector4(randf(), 1.08, randf_range(7.0, 20.0), randf_range(0.02, 0.06))
		floaters[i] = f
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.10, 0.04, 0.16, 0.58))
	for f: Vector4 in floaters:
		var at := Vector2(f.x * size.x + sin(time * 0.9 + f.x * 20.0) * 14.0, f.y * size.y)
		_draw_heart(self, at, f.z, Color(PINK, 0.10 + f.z * 0.012))


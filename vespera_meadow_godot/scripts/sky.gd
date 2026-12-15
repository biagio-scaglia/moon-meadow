extends Node3D
const Util = preload("res://scripts/util.gd")
# Cielo, luna, luci e passaggio giorno/notte (T). Prima parte di main.gd.

var sky_mat: PanoramaSkyMaterial = null
var night_sky_tex: Texture2D = null
var day_sky_tex: Texture2D = null
var moon_light: DirectionalLight3D = null
var moon_group: Node3D = null
var world_env: Environment = null
var is_day: bool = false


func build() -> void:
	_build_environment_and_lights()
	_build_moon()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_T:
		toggle_day_night()


# Il cielo notturno PSX ha già una luna dipinta: con la nostra (quella della luce e della cutscene)
# se ne vedevano due. La si cerca (la macchia più luminosa del cielo) e la si copre col cielo
# che sta dall'altra parte del panorama, alla stessa altezza, sfumando il bordo.
func _without_painted_moon(tex: Texture2D) -> Texture2D:
	if tex == null:
		return null
	var img := tex.get_image()
	if img == null or img.is_empty():
		return tex
	if img.is_compressed():
		img.decompress()
	var w := img.get_width()
	var h := img.get_height()
	var best := 0.0
	var at := Vector2i.ZERO
	for y in range(0, h / 2, 3):
		for x in range(0, w, 3):
			var c := img.get_pixel(x, y)
			if c.r + c.g + c.b > best:
				best = c.r + c.g + c.b
				at = Vector2i(x, y)
	if best < 3.0:   # niente di abbastanza luminoso: nessuna luna dipinta
		return tex
	var lo := at
	var hi := at
	for y in range(maxi(0, at.y - 160), mini(h, at.y + 160)):
		for x in range(maxi(0, at.x - 220), mini(w, at.x + 220)):
			var c := img.get_pixel(x, y)
			if c.r + c.g + c.b > best * 0.06:
				lo = lo.min(Vector2i(x, y))
				hi = hi.max(Vector2i(x, y))
	var center := Vector2(lo + hi) * 0.5
	var radii := Vector2(hi - lo) * 0.5 + Vector2(30.0, 30.0)
	for y in range(int(center.y - radii.y - 12.0), int(center.y + radii.y + 12.0)):
		for x in range(int(center.x - radii.x - 12.0), int(center.x + radii.x + 12.0)):
			if y < 0 or y >= h:
				continue
			var xx := posmod(x, w)
			var d := (Vector2(x, y) - center) / radii
			var k := 1.0 - smoothstep(0.85, 1.12, d.length())
			if k <= 0.0:
				continue
			var other := img.get_pixel(posmod(xx + w / 2, w), y)
			img.set_pixel(xx, y, img.get_pixel(xx, y).lerp(other, k))
	return ImageTexture.create_from_image(img)


func _build_environment_and_lights() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	night_sky_tex = _without_painted_moon(Util.load_texture("res://assets/psx_sky/PSX_NIGHTSKY.hdr"))
	day_sky_tex = Util.load_texture("res://assets/psx_sky/DAYSKY.hdr")
	if night_sky_tex != null:
		sky_mat = PanoramaSkyMaterial.new()
		sky_mat.panorama = night_sky_tex
		sky_mat.filter = false
		sky_mat.energy_multiplier = 0.90
		sky.sky_material = sky_mat
	else:
		var fallback_sky := ShaderMaterial.new()
		fallback_sky.shader = load("res://shaders/sky_moonlight.gdshader")
		fallback_sky.set_shader_parameter("moon_dir", Vector3(0.0, 0.24, -0.97))
		sky.sky_material = fallback_sky
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.72, 0.68)
	env.ambient_light_energy = 0.55

	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.09, 0.20, 0.22)
	env.fog_density = 0.016
	env.fog_sky_affect = 0.35

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	world_env = env

	# Cool moonlight from behind/above (with crisp PS1 1024px shadows)
	RenderingServer.directional_shadow_atlas_set_size(1024, false)
	moon_light = DirectionalLight3D.new()
	moon_light.light_color = Color(0.84, 0.91, 1.0)
	moon_light.light_energy = 1.45
	moon_light.shadow_enabled = true
	moon_light.directional_shadow_max_distance = 24.0
	moon_light.rotation_degrees = Vector3(-24.0, 180.0, 0.0)
	add_child(moon_light)

	# Soft portrait key fill from front-3/4 so Vespera reads clearly
	var fill_light := DirectionalLight3D.new()
	fill_light.light_color = Color(1.0, 0.95, 0.91)
	fill_light.light_energy = 0.85
	fill_light.rotation_degrees = Vector3(-36.0, 26.0, 0.0)
	add_child(fill_light)


func _make_moon_texture() -> ImageTexture:
	var s := 256
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in range(s):
		for x in range(s):
			var nx := (x - s * 0.5) / (s * 0.47)
			var ny := (y - s * 0.5) / (s * 0.47)
			var r := sqrt(nx * nx + ny * ny)
			if r > 1.02:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var alpha := clampf((1.01 - r) * 32.0, 0.0, 1.0)
			var mare := sin(nx * 3.1 + ny * 1.4) * 0.45 + cos(nx * 5.2 - ny * 4.1) * 0.30 + sin((nx + 0.2) * 8.5 + ny * 6.5) * 0.18
			var c1 := Vector2(nx + 0.22, ny + 0.14).length()
			var c2 := Vector2(nx - 0.28, ny - 0.18).length()
			var c3 := Vector2(nx - 0.08, ny + 0.34).length()
			var crater := (
				(-0.22 * (1.0 - c1 / 0.24) if c1 < 0.24 else 0.0)
				+ (-0.18 * (1.0 - c2 / 0.19) if c2 < 0.19 else 0.0)
				+ (-0.15 * (1.0 - c3 / 0.15) if c3 < 0.15 else 0.0)
			)
			var limb := sqrt(maxf(0.0, 1.0 - minf(1.0, r * r)))
			var lum := clampf(0.88 + mare * 0.10 + crater * 0.38 - (1.0 - limb) * 0.12, 0.64, 1.0)
			img.set_pixel(x, y, Color(0.93 * lum, 0.96 * lum, 1.0 * lum, alpha))
	return ImageTexture.create_from_image(img)


func _make_glow_texture() -> ImageTexture:
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in range(s):
		for x in range(s):
			var d := Vector2((x - s * 0.5) / (s * 0.5), (y - s * 0.5) / (s * 0.5)).length()
			var a := clampf(pow(maxf(0.0, 1.0 - d), 2.3) * 0.72, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.82, 0.92, 1.0, a))
	return ImageTexture.create_from_image(img)


func _build_moon() -> void:
	moon_group = Node3D.new()
	moon_group.position = Vector3(0.0, 24.0, -96.0)
	add_child(moon_group)

	var halo := MeshInstance3D.new()
	var halo_quad := QuadMesh.new()
	halo_quad.size = Vector2(72.0, 72.0)
	halo.mesh = halo_quad
	var halo_mat := StandardMaterial3D.new()
	halo_mat.albedo_texture = _make_glow_texture()
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.disable_fog = true
	halo.material_override = halo_mat
	halo.position.z = -0.5
	moon_group.add_child(halo)

	var disc := MeshInstance3D.new()
	var disc_quad := QuadMesh.new()
	disc_quad.size = Vector2(27.0, 27.0)
	disc.mesh = disc_quad
	var disc_mat := StandardMaterial3D.new()
	disc_mat.albedo_texture = _make_moon_texture()
	disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	disc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc_mat.disable_fog = true
	disc.material_override = disc_mat
	moon_group.add_child(disc)


func toggle_day_night() -> void:
	if sky_mat == null or day_sky_tex == null or night_sky_tex == null:
		return
	is_day = not is_day
	sky_mat.panorama = day_sky_tex if is_day else night_sky_tex
	sky_mat.energy_multiplier = 1.0 if is_day else 0.90
	if moon_group:
		moon_group.visible = not is_day
	if moon_light:
		moon_light.light_color = Color(1.0, 0.96, 0.88) if is_day else Color(0.84, 0.91, 1.0)
		moon_light.light_energy = 1.75 if is_day else 1.45
	if world_env:
		world_env.ambient_light_color = Color(0.75, 0.82, 0.88) if is_day else Color(0.55, 0.72, 0.68)
		world_env.ambient_light_energy = 0.72 if is_day else 0.55
		world_env.fog_light_color = Color(0.52, 0.66, 0.78) if is_day else Color(0.09, 0.20, 0.22)
		world_env.fog_density = 0.008 if is_day else 0.016

extends Node3D
# L'Ombra Errante: uno spettro incappucciato. Qui solo aspetto e movimento;
# colpi, lune e ricomparsa stanno in shades.gd.

const Layout = preload("res://scripts/map_layout.gd")
const Collisions = preload("res://scripts/collisions.gd")

const SIGHT := 9.0          # quanto lontano ti vede
const LOSE := 14.0          # oltre questa distanza rinuncia
const CHASE_SPEED := 2.3    # meno del passo di Vespera (2.8): si può sempre scappare
const DRIFT_SPEED := 0.7
const HEALTH := 2
# Dove le ombre non entrano: santuario, punto di partenza e belvedere
const SAFE := [[Layout.SANCTUARY, 8.0], [Vector2.ZERO, 6.0], [Layout.LOOKOUT, 5.0]]

# valori di questa creatura: i mostri (monster.gd) li cambiano
var sight: float = SIGHT
var chase_speed: float = CHASE_SPEED
var max_health: int = HEALTH
var dying: float = 0.0       # i mostri recitano la morte prima di sparire
var body_size := Vector3(0.7, 1.7, 0.7)   # il corpo solido (collisions.gd)
var body_lift: float = 0.0
var solid: AnimatableBody3D = null

var home := Vector2.ZERO
var health: int = HEALTH
var chasing: bool = false
var rest: float = 0.0       # pausa dopo aver colpito o essere stata colpita
var push := Vector2.ZERO
var time: float = 0.0
var flash: float = 0.0
var body: Node3D
var hem: MeshInstance3D
var hands: Array[Node3D] = []
var cloth: StandardMaterial3D
var ground_fn: Callable


func setup(at: Vector2, terrain_fn: Callable) -> void:
	home = at
	ground_fn = terrain_fn
	time = at.x * 3.7
	_build()
	solid = Collisions.add_body(self, body_size, body_lift)
	reset()


func reset() -> void:
	health = max_health
	dying = 0.0
	chasing = false
	rest = 0.0
	push = Vector2.ZERO
	position = Vector3(home.x, ground_fn.call(home.x, home.y), home.y)


func center() -> Vector3:
	return global_position + Vector3(0.0, 1.0, 0.0)


func hit(from_dir: Vector3, amount: int = 1) -> void:
	health -= amount
	flash = 0.25
	rest = 0.7
	chasing = true
	push = Vector2(from_dir.x, from_dir.z).normalized() * 7.0


func update(delta: float, target: Vector3, target_hidden: bool) -> void:
	time += delta
	rest = maxf(0.0, rest - delta)
	flash = maxf(0.0, flash - delta)

	var here := Vector2(position.x, position.z)
	var prey := Vector2(target.x, target.z)
	var dist := here.distance_to(prey)
	var safe := target_hidden or _is_safe(prey)
	if chasing:
		chasing = not safe and dist < LOSE
	elif not safe and dist < sight:
		chasing = true

	var goal := prey
	var speed := chase_speed
	if not chasing:
		goal = home + Vector2(cos(time * 0.35), sin(time * 0.47)) * 2.4
		speed = DRIFT_SPEED if here.distance_to(home) < 4.0 else chase_speed
	var step := Vector2.ZERO
	if rest <= 0.0 and here.distance_to(goal) > 0.15:
		step = (goal - here).normalized() * speed
	# si muove scivolando lungo alberi, rocce e muri invece di attraversarli
	here = Collisions.slide(self, here, here + (step + push) * delta, minf(body_size.x, body_size.z) * 0.45,
			body_lift + 0.5, [solid.get_rid()])
	push = push.lerp(Vector2.ZERO, minf(1.0, delta * 6.0))
	for zone: Array in SAFE:
		var c: Vector2 = zone[0]
		var r: float = zone[1]
		if here.distance_to(c) < r:
			here = c + (here - c).normalized() * r

	position = Vector3(here.x, ground_fn.call(here.x, here.y), here.y)
	var look := (prey - here) if chasing else step
	if look.length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(look.x, look.y), minf(1.0, delta * 5.0))
	_animate(delta, step)


# L'aspetto in movimento: l'Ombra fluttua, si inclina mentre insegue e apre le mani
func _animate(delta: float, _step: Vector2) -> void:
	cloth.emission_energy_multiplier = 1.0 + flash * 22.0
	body.position.y = 0.22 + sin(time * 2.1) * 0.09
	body.rotation.x = lerpf(body.rotation.x, 0.22 if chasing else 0.04, minf(1.0, delta * 4.0))
	hem.scale = Vector3(1.0 + sin(time * 3.3) * 0.06, 1.0, 1.0 + cos(time * 2.9) * 0.06)
	for i in range(hands.size()):
		var side := -1.0 if i == 0 else 1.0
		var reach := 0.34 if chasing else 0.10
		var aim := Vector3(side * 0.40, 0.86 + sin(time * 2.6 + i * 2.0) * 0.07, reach)
		hands[i].position = hands[i].position.lerp(aim, minf(1.0, delta * 6.0))


func _is_safe(p: Vector2) -> bool:
	for zone: Array in SAFE:
		if p.distance_to(zone[0]) < float(zone[1]):
			return true
	return false


func _build() -> void:
	body = Node3D.new()
	add_child(body)

	cloth = StandardMaterial3D.new()
	cloth.vertex_color_use_as_albedo = true
	cloth.roughness = 1.0
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloth.emission_enabled = true
	cloth.emission = Color(0.075, 0.035, 0.13)

	# Mantello: un cono con l'orlo a brandelli
	var dark := Color(0.07, 0.05, 0.11)
	var mid := Color(0.17, 0.11, 0.27)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 14
	for i in range(segs):
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var top0 := Vector3(sin(a0) * 0.17, 1.30, cos(a0) * 0.15)
		var top1 := Vector3(sin(a1) * 0.17, 1.30, cos(a1) * 0.15)
		var y0 := 0.22 if i % 2 == 0 else -0.04
		var y1 := 0.22 if (i + 1) % 2 == 0 else -0.04
		var low0 := Vector3(sin(a0) * 0.43, y0, cos(a0) * 0.40)
		var low1 := Vector3(sin(a1) * 0.43, y1, cos(a1) * 0.40)
		for v: Array in [[top0, mid], [low0, dark], [low1, dark], [top0, mid], [low1, dark], [top1, mid]]:
			st.set_color(v[1])
			st.add_vertex(v[0])
	st.generate_normals()
	hem = _part(body, st.commit(), Vector3.ZERO, cloth)

	# Cappuccio a punta, con il vuoto al posto del viso
	_part(body, _ball(0.24, mid), Vector3(0.0, 1.46, -0.03), cloth)
	var tip := _part(body, _cone(0.17, 0.36, dark), Vector3(0.0, 1.66, -0.14), cloth)
	tip.rotation.x = -0.75
	var hole := StandardMaterial3D.new()
	hole.albedo_color = Color(0.0, 0.0, 0.01)
	hole.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var face := _part(body, _ball(0.17, Color.BLACK), Vector3(0.0, 1.43, 0.10), hole)
	face.scale = Vector3(1.0, 1.1, 0.75)

	var eye := StandardMaterial3D.new()
	eye.albedo_color = Color(1.0, 0.66, 0.20)
	eye.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for side: float in [-1.0, 1.0]:
		var e := _part(body, _ball(0.033, Color.WHITE), Vector3(side * 0.065, 1.45, 0.235), eye)
		e.scale = Vector3(1.3, 0.75, 1.0)
		e.rotation.z = side * 0.35

	for side: float in [-1.0, 1.0]:
		var hand := Node3D.new()
		hand.position = Vector3(side * 0.40, 0.86, 0.10)
		body.add_child(hand)
		for f in range(3):
			var claw := _part(hand, _cone(0.035, 0.22, mid), Vector3((f - 1) * 0.05, -0.04, 0.05), cloth)
			claw.rotation = Vector3(PI * 0.72, 0.0, (f - 1) * -0.25)
		_part(hand, _ball(0.075, dark), Vector3.ZERO, cloth)
		hands.append(hand)


func _part(parent: Node3D, mesh: Mesh, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _ball(radius: float, color: Color) -> Mesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 8
	m.rings = 4
	return _colored(m, color)


func _cone(radius: float, height: float, color: Color) -> Mesh:
	var m := CylinderMesh.new()
	m.top_radius = 0.0
	m.bottom_radius = radius
	m.height = height
	m.radial_segments = 6
	m.rings = 1
	return _colored(m, color)


func _colored(source: PrimitiveMesh, color: Color) -> ArrayMesh:
	var arrays := source.get_mesh_arrays()
	var colors := PackedColorArray()
	colors.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	colors.fill(color)
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

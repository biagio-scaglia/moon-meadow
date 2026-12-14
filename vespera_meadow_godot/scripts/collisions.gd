extends RefCounted
# Le collisioni di tutto il gioco, decise in un posto solo.
#
# Livelli:  1 = mondo (terreno, confini, lago, oggetti)   2 = eroi   3 = creature (Ombre, mostri, animali)
#
# - add_body(): ogni creatura ha un corpo solido, così gli eroi non la attraversano;
# - slide():    ogni creatura si muove scivolando lungo muri, alberi e rocce invece di passarci dentro;
# - sweep():    a mondo costruito, dà una collisione a ogni oggetto alto che ne è rimasto senza.
#   Così anche ciò che verrà aggiunto in futuro è solido "a priori", senza ricordarselo ogni volta.
#   Per escludere qualcosa (erba, decorazioni sottili): add_to_group("no_collision").

const WORLD := 1
const HEROES := 2
const CREATURES := 4
const CREATURE_MASK := WORLD | HEROES | CREATURES   # contro cosa sbatte una creatura


# Corpo solido di una creatura: una scatola che segue il nodo (e ruota con lui)
static func add_body(owner: Node3D, size: Vector3, lift: float = 0.0) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.name = "Solid"
	body.sync_to_physics = false
	body.collision_layer = CREATURES
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position.y = lift + size.y * 0.5
	body.add_child(cs)
	owner.add_child(body)
	owner.add_to_group("creature")
	return body


static func set_solid(body: CollisionObject3D, on: bool) -> void:
	if body:
		body.collision_layer = CREATURES if on else 0


# Sposta una creatura da "from" verso "to" sul piano (x, z), fermandosi contro ciò che è solido e
# scivolandoci lungo. La sfera viaggia sopra il terreno (lift), così le salite non la bloccano.
static func slide(owner: Node3D, from: Vector2, to: Vector2, radius: float, lift: float,
		exclude: Array[RID], mask: int = CREATURE_MASK) -> Vector2:
	var motion := to - from
	if motion.length_squared() < 1e-8 or not owner.is_inside_tree():
		return to
	var space := owner.get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = radius
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = mask
	q.exclude = exclude
	var y := owner.global_position.y + lift
	var pos := from
	for attempt in range(2):          # prima dritto, poi lungo l'ostacolo
		q.transform = Transform3D(Basis(), Vector3(pos.x, y, pos.y))
		q.motion = Vector3(motion.x, 0.0, motion.y)
		var r := space.cast_motion(q)
		var safe: float = r[0]
		var unsafe: float = r[1]
		if safe <= 0.0 and unsafe <= 0.0:
			return pos + motion       # già dentro qualcosa (nato lì): lascialo uscire
		pos += motion * safe
		if safe >= 1.0:
			break
		# la normale dell'ostacolo, poi tiene solo la parte del moto che gli scorre accanto
		q.transform = Transform3D(Basis(), Vector3(pos.x + motion.x * (unsafe - safe), y, pos.y + motion.y * (unsafe - safe)))
		q.motion = Vector3.ZERO
		var info := space.get_rest_info(q)
		if info.is_empty():
			break
		var n3: Vector3 = info["normal"]
		var n := Vector2(n3.x, n3.z)
		if n.length_squared() < 1e-6:
			break
		n = n.normalized()
		var rest := motion * (1.0 - safe)
		motion = rest - n * rest.dot(n)
	return pos


# Dà una scatola di collisione a ogni oggetto del mondo che ne è senza.
# Salta: ciò che è basso (sentieri, acqua, erba), ciò che sta in alto (chiome, luna), ciò che è enorme
# (terreno, blocchi uniti), creature ed eroi, e ciò che è già solido.
const Layout = preload("res://scripts/map_layout.gd")
const MAX_FOOTPRINT := 4.0   # oltre è quasi sempre un gruppo di oggetti uniti, non un ostacolo solo


static func sweep(root: Node3D, ground_fn: Callable) -> int:
	var space := root.get_world_3d().direct_space_state
	var holder := Node3D.new()
	holder.name = "AutoColliders"
	root.add_child(holder)
	var added := 0
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree() or _excluded(mi):
			continue
		var box := mi.global_transform * mi.get_aabb()
		var c := box.get_center()
		var ground: float = ground_fn.call(c.x, c.z)
		var bottom := maxf(box.position.y, ground)
		var top := box.end.y
		if top - bottom < 0.4 or box.position.y > ground + 1.0:
			continue
		if minf(box.size.x, box.size.z) < 0.12 or maxf(box.size.x, box.size.z) > MAX_FOOTPRINT:
			continue
		# mai una scatola automatica sopra un sentiero: lì si deve poter sempre passare
		if Layout.path_dist(c.x, c.z) < Layout.PATH_HALF_WIDTH + minf(box.size.x, box.size.z) * 0.4:
			continue
		var h := minf(top - bottom, 3.0)
		# già solido? una scatola più piccola al centro del piede tocca qualcosa del mondo
		var probe := PhysicsShapeQueryParameters3D.new()
		var pshape := BoxShape3D.new()
		pshape.size = Vector3(box.size.x * 0.6, h * 0.6, box.size.z * 0.6)
		probe.shape = pshape
		probe.collision_mask = WORLD
		probe.transform = Transform3D(Basis(), Vector3(c.x, bottom + h * 0.5, c.z))
		var touching := space.intersect_shape(probe, 4)
		var covered := false
		for t: Dictionary in touching:
			if t["collider"] is StaticBody3D and not _is_ground(t["collider"]):
				covered = true
				break
		if covered:
			continue
		var sb := StaticBody3D.new()
		sb.collision_layer = WORLD
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(box.size.x * 0.8, h, box.size.z * 0.8)
		cs.shape = shape
		sb.position = Vector3(c.x, bottom + h * 0.5, c.z)
		sb.set_meta("source", str(mi.get_path()))
		sb.add_child(cs)
		holder.add_child(sb)
		added += 1
	return added


static func _excluded(n: Node) -> bool:
	var p := n
	while p != null:
		if p.is_in_group("no_collision") or p.is_in_group("creature") or p is CollisionObject3D:
			return true
		p = p.get_parent()
	return false


# Il corpo del terreno (enorme) non conta come "già solido"
static func _is_ground(body: Object) -> bool:
	return body is StaticBody3D and (body as StaticBody3D).is_in_group("terrain")

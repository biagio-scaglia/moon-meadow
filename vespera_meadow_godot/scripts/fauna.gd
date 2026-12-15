extends Node3D
# Gli animali della radura (Quaternius, CC0): pascolano, girano attorno alla loro tana e scappano
# se Vespera o il cavaliere si avvicinano. I lupi escono solo di notte. I modelli non hanno
# scheletro: all'avvio ognuno viene tagliato all'altezza dell'anca in corpo e quattro zampe,
# e il codice fa oscillare le zampe (passo diagonale, galoppo) e china il corpo a brucare.

const Layout = preload("res://scripts/map_layout.gd")
const Util = preload("res://scripts/util.gd")
const Collisions = preload("res://scripts/collisions.gd")
const Autumn = preload("res://scripts/autumn_layout.gd")

const SPECIES := {
	"cervo": {"mesh": "res://assets/animals/Deer.obj", "scale": 0.36, "hip": 1.50, "walk": 1.0, "run": 5.6,
		"flee": 6.0, "roam": 5.0, "day": true, "night": true},
	"cervo_reale": {"mesh": "res://assets/animals/Stag.obj", "scale": 0.36, "hip": 1.60, "walk": 0.9, "run": 5.2,
		"flee": 7.5, "roam": 5.0, "day": true, "night": true},
	"volpe": {"mesh": "res://assets/animals/Fox.obj", "scale": 0.17, "hip": 0.80, "walk": 1.3, "run": 6.2,
		"flee": 5.0, "roam": 7.0, "day": true, "night": true},
	"cavallo": {"mesh": "res://assets/animals/Horse_White.obj", "scale": 0.36, "hip": 1.90, "walk": 0.7, "run": 0.0,
		"flee": 0.0, "roam": 1.8, "day": true, "night": true},     # il destriero del cavaliere: non scappa
	"lupo": {"mesh": "res://assets/animals/Wolf.obj", "scale": 0.30, "hip": 0.80, "walk": 1.2, "run": 5.8,
		"flee": 6.5, "roam": 7.0, "day": false, "night": true},
}
# chi e dove: cervi a est del santuario, un cervo reale verso il belvedere, volpi nel bosco,
# il cavallo bianco accanto allo spawn, due lupi nella foresta a sud-ovest
const HERD := [
	["cervo", Vector2(10.0, -1.0)], ["cervo", Vector2(11.5, 1.8)], ["cervo_reale", Vector2(-9.0, 21.0)],
	["volpe", Vector2(-12.0, 6.0)], ["volpe", Vector2(7.0, -15.0)], ["cavallo", Vector2(3.8, 3.6)],
	["lupo", Vector2(-30.0, -18.0)], ["lupo", Vector2(-27.0, -21.0)],
]

# zampe: anteriore sx, anteriore dx, posteriore sx, posteriore dx (il muso guarda +Z, la sinistra è +X).
# Passo diagonale: anteriore sx e posteriore dx si muovono insieme.
const LEG_PHASE := [0.0, PI, PI, 0.0]
# Galoppo (in fuga): le anteriori insieme, poi le posteriori, appena sfasate
const GALLOP_PHASE := [0.0, 0.35, PI, PI + 0.35]

var main: Node3D
var animals: Array[Dictionary] = []
var _cut_cache: Dictionary = {}   # un solo taglio per specie, condiviso da tutti gli esemplari


func setup(main_node: Node3D) -> void:
	main = main_node
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for entry: Array in HERD:
		_spawn(entry[0], entry[1], rng)


func _spawn(kind: String, home: Vector2, rng: RandomNumberGenerator) -> void:
	var sp: Dictionary = SPECIES[kind]
	var root := Node3D.new()
	root.name = kind.capitalize()
	add_child(root)
	var body := Node3D.new()
	root.add_child(body)
	var model := Node3D.new()
	model.scale = Vector3.ONE * float(sp["scale"])
	body.add_child(model)
	var parts: Dictionary = _cut(sp)
	var trunk := MeshInstance3D.new()
	trunk.mesh = parts["body"]
	model.add_child(trunk)
	var legs: Array[Node3D] = []
	for leg: Dictionary in parts["legs"]:
		var hip := Node3D.new()          # il perno dell'anca: ruotandolo la zampa oscilla
		hip.position = leg["pivot"]
		model.add_child(hip)
		var lm := MeshInstance3D.new()
		lm.mesh = leg["mesh"]
		hip.add_child(lm)
		legs.append(hip)
	Util.psxify(model)
	# corpo solido lungo quanto l'animale (ruota con lui): gli eroi non lo attraversano
	var size: Vector3 = (parts["body"] as Mesh).get_aabb().size * float(sp["scale"])
	var solid := Collisions.add_body(root, Vector3(size.x * 0.8, float(sp["hip"]) * float(sp["scale"]) * 1.6, size.z * 0.7))
	root.position = _ground(home)
	root.rotation.y = rng.randf() * TAU
	animals.append({"node": root, "body": body, "sp": sp, "home": home, "goal": home,
		"state": "graze", "timer": rng.randf_range(1.0, 4.0), "t": rng.randf() * 10.0, "speed": 0.0,
		"legs": legs, "solid": solid, "radius": clampf(size.x * 0.4, 0.15, 0.35)})


# Taglia il modello all'altezza dell'anca: i triangoli sotto il taglio vanno alla zampa del loro
# quadrante (davanti/dietro, sinistra/destra), il resto al corpo. Ogni zampa ha il perno in cima.
func _cut(sp: Dictionary) -> Dictionary:
	var path: String = sp["mesh"]
	if _cut_cache.has(path):
		return _cut_cache[path]
	var src: Mesh = load(path)
	var hip_y: float = sp["hip"]
	var tools: Array = []            # [parte][superficie] -> SurfaceTool; parte 0 = corpo, 1..4 = zampe
	var sums: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var counts: Array[int] = [0, 0, 0, 0]
	var tris: Array = []             # [parte, superficie, [vertici], [normali], [uv]]
	for si in range(src.get_surface_count()):
		var arr := src.surface_get_arrays(si)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] else PackedVector3Array()
		var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] else PackedVector2Array()
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] else PackedInt32Array()
		var n := idx.size() if idx.size() > 0 else verts.size()
		for t in range(0, n, 3):
			var ids := [idx[t], idx[t + 1], idx[t + 2]] if idx.size() > 0 else [t, t + 1, t + 2]
			var c := (verts[ids[0]] + verts[ids[1]] + verts[ids[2]]) / 3.0
			var part := 0
			if c.y < hip_y:
				part = 1 + (0 if c.z > 0.0 else 2) + (0 if c.x > 0.0 else 1)
				for k in ids:
					sums[part - 1] += verts[k]
					counts[part - 1] += 1
			tris.append([part, si, ids.map(func(k): return verts[k]),
				ids.map(func(k): return norms[k] if norms.size() > 0 else Vector3.UP),
				ids.map(func(k): return uvs[k] if uvs.size() > 0 else Vector2.ZERO)])
	var pivots: Array[Vector3] = []
	for i in range(4):
		var m := sums[i] / float(maxi(1, counts[i]))
		pivots.append(Vector3(m.x, hip_y, m.z))
	for part in range(5):
		var row: Array = []
		for si in range(src.get_surface_count()):
			row.append(null)
		tools.append(row)
	for tri: Array in tris:
		var part: int = tri[0]
		var si: int = tri[1]
		if tools[part][si] == null:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_material(src.surface_get_material(si))
			tools[part][si] = st
		var off := Vector3.ZERO if part == 0 else pivots[part - 1]
		for k in range(3):
			tools[part][si].set_normal(tri[3][k])
			tools[part][si].set_uv(tri[4][k])
			tools[part][si].add_vertex(tri[2][k] - off)
	var meshes: Array[ArrayMesh] = []
	for part in range(5):
		var am := ArrayMesh.new()
		for st in tools[part]:
			if st != null:
				(st as SurfaceTool).commit(am)
		meshes.append(am)
	var legs: Array[Dictionary] = []
	for i in range(4):
		legs.append({"mesh": meshes[i + 1], "pivot": pivots[i]})
	var out := {"body": meshes[0], "legs": legs}
	_cut_cache[path] = out
	return out


func _ground(p: Vector2) -> Vector3:
	return Vector3(p.x, main.terrain_height(p.x, p.y), p.y)


# Dove un animale può stare: fuori dal lago, dai luoghi costruiti e dentro il confine
func _ok(p: Vector2) -> bool:
	if Autumn.contains(p.x, p.y):   # chi vive nel Bosco delle Foglie resta dentro il suo confine
		return Autumn.to_local(p.x, p.y).length() < Autumn.PLAY_RADIUS - 2.5 and Autumn.is_free(p.x, p.y, 0.2)
	if Layout.in_lake(p.x, p.y, 0.8) or p.length() > Layout.PLAY_RADIUS - 3.0:
		return false
	if p.distance_to(Layout.SANCTUARY) < 4.6 or p.distance_to(Layout.RUINS) < 4.2 or p.distance_to(Layout.LOOKOUT) < 3.6:
		return false
	return Layout.cemetery_dist(p.x, p.y) > 0.6


func _heroes() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if main.player_node:
		out.append(main.player_node.global_position)
	if main.knight:
		out.append(main.knight.global_position)
	return out


func _physics_process(delta: float) -> void:
	if main == null:
		return
	var night: bool = not main.is_day
	var heroes := _heroes()
	for a: Dictionary in animals:
		var sp: Dictionary = a["sp"]
		var root: Node3D = a["node"]
		root.visible = bool(sp["night"]) if night else bool(sp["day"])
		Collisions.set_solid(a["solid"], root.visible)
		if not root.visible:
			continue
		_think(a, sp, root, heroes, delta)
		_move(a, root, delta)
		_pose(a, delta)


func _think(a: Dictionary, sp: Dictionary, root: Node3D, heroes: Array[Vector3], delta: float) -> void:
	var here := Vector2(root.position.x, root.position.z)
	a["timer"] = float(a["timer"]) - delta
	# chi è vicino fa scappare (tranne il cavallo)
	var flee: float = sp["flee"]
	if flee > 0.0 and not main.opening_active:
		for h in heroes:
			var away := here - Vector2(h.x, h.z)
			if away.length() < flee:
				var goal := here + away.normalized() * 9.0
				if not _ok(goal):
					goal = here + away.normalized().rotated(1.2) * 9.0
				a["goal"] = goal
				a["state"] = "flee"
				a["timer"] = 2.2
				return
	match a["state"]:
		"graze":
			if float(a["timer"]) <= 0.0:
				# un nuovo posto attorno alla tana
				var home: Vector2 = a["home"]
				for i in range(6):
					var g := home + Vector2.from_angle(randf() * TAU) * randf_range(1.0, float(sp["roam"]))
					if _ok(g):
						a["goal"] = g
						a["state"] = "walk"
						break
				a["timer"] = randf_range(2.0, 5.0)
		"walk":
			if here.distance_to(a["goal"]) < 0.3:
				a["state"] = "graze"
				a["timer"] = randf_range(3.0, 7.0)
		"flee":
			if float(a["timer"]) <= 0.0:
				a["state"] = "walk"
				a["goal"] = a["home"]


func _move(a: Dictionary, root: Node3D, delta: float) -> void:
	var sp: Dictionary = a["sp"]
	var here := Vector2(root.position.x, root.position.z)
	var target_speed := 0.0
	match a["state"]:
		"walk":
			target_speed = float(sp["walk"])
		"flee":
			target_speed = float(sp["run"])
	a["speed"] = lerpf(float(a["speed"]), target_speed, minf(1.0, delta * 3.0))
	var speed: float = a["speed"]
	var to: Vector2 = Vector2(a["goal"]) - here
	if speed < 0.05 or to.length() < 0.05:
		return
	var dir := to.normalized()
	var wanted := here + dir * speed * delta
	if not _ok(wanted):
		a["state"] = "graze"
		a["timer"] = randf_range(0.5, 1.5)
		a["speed"] = 0.0
		return
	# scivola lungo alberi, rocce ed eroi; se è proprio bloccato cambia meta
	var solid: AnimatableBody3D = a["solid"]
	var next := Collisions.slide(root, here, wanted, float(a["radius"]), 0.45, [solid.get_rid()])
	if next.distance_to(here) < speed * delta * 0.25:
		a["state"] = "graze"
		a["timer"] = randf_range(0.3, 1.0)
		a["speed"] = 0.0
		return
	root.position = _ground(next)
	root.rotation.y = lerp_angle(root.rotation.y, atan2(dir.x, dir.y), minf(1.0, delta * 6.0))


# Il passo: il corpo sobbalza e dondola; brucando si china in avanti
func _pose(a: Dictionary, delta: float) -> void:
	var body: Node3D = a["body"]
	var speed: float = a["speed"]
	a["t"] = float(a["t"]) + delta * (2.0 + speed * 2.4)
	var t: float = a["t"]
	var grazing: bool = a["state"] == "graze"
	var bob := absf(sin(t)) * (0.03 + 0.025 * speed)
	body.position.y = bob
	var pitch := 0.16 + sin(t * 0.25) * 0.04 if grazing else -0.04 * minf(1.0, speed / 3.0) + sin(t * 2.0) * 0.02 * minf(1.0, speed)
	body.rotation.x = lerpf(body.rotation.x, pitch, minf(1.0, delta * 4.0))
	body.rotation.z = sin(t) * 0.035 * minf(1.0, speed)
	# zampe: oscillano dall'anca, più ampie in corsa; ferme (appena piegate) mentre bruca
	var swing := 0.0 if speed < 0.05 else clampf(0.28 + speed * 0.09, 0.0, 0.75)
	var legs: Array[Node3D] = a["legs"]
	for i in range(legs.size()):
		var phase: float = GALLOP_PHASE[i] if speed > 3.0 else LEG_PHASE[i]
		var target := sin(t + phase) * swing
		legs[i].rotation.x = lerpf(legs[i].rotation.x, target, minf(1.0, delta * 14.0))

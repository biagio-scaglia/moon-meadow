extends RefCounted
# Unica fonte di verità della mappa: sentieri, luoghi e confini.
# Terreno, erba, fiori, alberi e rocce la leggono tutti, così nulla cresce dove si cammina.

const LAKE_CENTER := Vector2(18.0, -16.0)
const LAKE_RADIUS: float = 8.5

const SANCTUARY := Vector2(0.0, -5.8)
const RUINS := Vector2(-18.0, -12.0)
const LOOKOUT := Vector2(0.0, 16.0)
const CEMETERY := Rect2(14.5, 6.5, 13.0, 13.0)
const CEMETERY_HEIGHT: float = 1.6

const WEST_GATE := Vector2(-33.0, -6.0)   # l'arco verso il Bosco delle Foglie (autumn.gd)

const PLAY_RADIUS: float = 42.0   # confine invisibile, nascosto dentro il bosco
const PATH_HALF_WIDTH: float = 0.75

# Lo spawn (0, 0) è lo snodo: da lì si raggiunge tutto
const PATHS := [
	# spawn -> santuario
	[Vector2(0.0, 1.2), Vector2(0.0, -3.0)],
	# santuario -> pontile sul lago
	[Vector2(3.4, -4.4), Vector2(4.9, -7.4), Vector2(6.5, -10.2), Vector2(8.6, -12.6), Vector2(10.0, -13.4)],
	# santuario -> rovine
	[Vector2(-2.6, -5.0), Vector2(-6.2, -6.2), Vector2(-9.8, -8.0), Vector2(-13.0, -10.0), Vector2(-15.6, -11.4)],
	# spawn -> belvedere
	[Vector2(0.0, 1.2), Vector2(0.4, 4.5), Vector2(-0.4, 8.5), Vector2(0.0, 12.0), Vector2(0.0, 14.4)],
	# anello rovine -> belvedere
	[Vector2(-17.0, -8.8), Vector2(-16.5, -2.0), Vector2(-13.0, 5.0), Vector2(-7.5, 10.0), Vector2(-0.3, 12.0)],
	# sentiero del belvedere -> camposanto
	[Vector2(0.4, 4.5), Vector2(5.0, 8.4), Vector2(10.0, 11.8), Vector2(14.5, 13.0), Vector2(21.0, 13.0)],
	# anello rovine -> arco d'autunno a ovest
	[Vector2(-16.8, -6.0), Vector2(-21.5, -5.2), Vector2(-26.5, -6.4), Vector2(-32.0, -6.0)],
]


static func lake_dist(x: float, z: float) -> float:
	var dx := (x - LAKE_CENTER.x) / 1.18
	var dz := (z - LAKE_CENTER.y) / 0.90
	var wobble := sin(x * 0.34 + z * 0.27) * 0.65 + cos(x * 0.19 - z * 0.41) * 0.45
	return sqrt(dx * dx + dz * dz) + wobble


static func in_lake(x: float, z: float, margin: float) -> bool:
	return lake_dist(x, z) < LAKE_RADIUS + margin


static func path_dist(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var best := INF
	for path: Array in PATHS:
		for i in range(path.size() - 1):
			var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, path[i], path[i + 1])
			best = minf(best, p.distance_squared_to(q))
	return sqrt(best)


static func cemetery_dist(x: float, z: float) -> float:
	var p := Vector2(x, z)
	return p.distance_to(p.clamp(CEMETERY.position, CEMETERY.end))


# Vero se il punto non invade i luoghi, il lago o i sentieri
static func is_free(x: float, z: float, margin: float) -> bool:
	var p := Vector2(x, z)
	if p.distance_to(SANCTUARY) < 4.0 + margin:
		return false
	if p.distance_to(RUINS) < 3.6 + margin:
		return false
	if p.distance_to(LOOKOUT) < 3.0 + margin:
		return false
	if cemetery_dist(x, z) < margin + 0.3:
		return false
	if p.distance_to(WEST_GATE) < 3.2 + margin:
		return false
	if in_lake(x, z, 0.9 + margin):
		return false
	return path_dist(x, z) > PATH_HALF_WIDTH + margin

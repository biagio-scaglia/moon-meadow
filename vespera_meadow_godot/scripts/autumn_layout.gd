extends RefCounted
# Il Bosco delle Foglie: la seconda zona. Sta lontano dalla radura (ORIGIN), così le due non si
# vedono mai insieme; ci si arriva dall'arco a ovest della radura, mano nella mano.
# Come map_layout.gd per la radura: sentieri, luoghi e confine stanno qui, il resto li legge.
# Le coordinate dei luoghi sono locali (rispetto a ORIGIN); le funzioni prendono quelle del mondo.

const ORIGIN := Vector2(400.0, 0.0)
const SIZE: float = 84.0              # lato del terreno
const PLAY_RADIUS: float = 27.0       # confine invisibile, dentro i pini
const PATH_HALF_WIDTH: float = 0.8

const GATE := Vector2(0.0, 23.0)      # l'arco per tornare alla radura
const ARRIVAL := Vector2(0.0, 20.2)   # dove si arriva, guardando verso il bosco (nord)
const GLADE := Vector2(0.0, 2.0)      # la radura delle foglie, al centro
const BIG_TREE := Vector2(-11.5, -14.0)
const SWING := Vector2(-8.6, -10.6)   # l'altalena, sotto il grande pino
const PATCH := Rect2(6.0, -10.0, 8.0, 7.0)   # l'orto delle zucche
const BENCH := Vector2(12.6, 5.0)     # la panchina che guarda il tramonto
const PILES := [Vector2(-9.0, 4.5), Vector2(-4.6, 10.8), Vector2(5.6, 11.4)]   # mucchi di foglie

const PATHS := [
	# arco -> radura delle foglie
	[Vector2(0.0, 22.4), Vector2(0.7, 16.0), Vector2(-0.5, 10.0), Vector2(0.0, 4.4)],
	# radura -> altalena
	[Vector2(-1.4, 0.6), Vector2(-3.4, -3.2), Vector2(-6.0, -7.0), Vector2(-7.6, -9.2)],
	# radura -> orto delle zucche
	[Vector2(1.6, 0.8), Vector2(4.2, -1.8), Vector2(6.4, -4.2)],
	# radura -> panchina
	[Vector2(2.0, 3.0), Vector2(6.4, 4.4), Vector2(11.2, 5.0)],
	# anello verso i mucchi di foglie
	[Vector2(-0.4, 8.0), Vector2(-4.4, 8.6), Vector2(-8.0, 6.0)],
]


static func contains(x: float, _z: float) -> bool:
	return x > ORIGIN.x - 100.0


static func to_local(x: float, z: float) -> Vector2:
	return Vector2(x, z) - ORIGIN


static func to_world(p: Vector2) -> Vector2:
	return p + ORIGIN


static func height(x: float, z: float) -> float:
	var p := to_local(x, z)
	var d := p.length()
	var roll := sin(p.x * 0.16 + 0.7) * cos(p.y * 0.13) * 0.9 + sin((p.x + p.y) * 0.07) * 1.2
	var rim := pow(clampf(d / 30.0, 0.0, 1.6), 2.4) * 6.0   # colline tutt'intorno, oltre i pini
	var h := roll * smoothstep(3.0, 12.0, d) + rim
	# la radura delle foglie è piana, l'altalena sta su una collinetta, l'arco su un ripiano
	h = lerpf(h, 0.0, smoothstep(8.0, 4.0, p.distance_to(GLADE)))
	h = lerpf(h, 1.6, smoothstep(7.0, 2.5, p.distance_to(SWING.lerp(BIG_TREE, 0.4))))
	h = lerpf(h, roll * 0.3, smoothstep(6.0, 2.0, p.distance_to(PATCH.get_center())))
	h = lerpf(h, 0.4, smoothstep(5.0, 2.0, p.distance_to(GATE)))
	return h


static func path_dist(x: float, z: float) -> float:
	var p := to_local(x, z)
	var best := INF
	for path: Array in PATHS:
		for i in range(path.size() - 1):
			var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, path[i], path[i + 1])
			best = minf(best, p.distance_squared_to(q))
	return sqrt(best)


# Vero se il punto (del mondo) non invade luoghi e sentieri
static func is_free(x: float, z: float, margin: float) -> bool:
	var p := to_local(x, z)
	if p.length() > PLAY_RADIUS + 8.0:
		return true   # fuori dal confine: bosco fitto, nessun luogo
	if p.distance_to(GATE) < 3.0 + margin or p.distance_to(GLADE) < 3.0 + margin:
		return false
	if p.distance_to(SWING) < 2.6 + margin or p.distance_to(BIG_TREE) < 1.6 + margin:
		return false
	if p.distance_to(BENCH) < 1.6 + margin:
		return false
	if PATCH.grow(margin).has_point(p):
		return false
	for pile: Vector2 in PILES:
		if p.distance_to(pile) < 1.6 + margin:
			return false
	return path_dist(x, z) > PATH_HALF_WIDTH + margin

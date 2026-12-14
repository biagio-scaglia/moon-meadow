extends "res://scripts/shade.gd"
# I mostri della notte (Quaternius, CC0): si muovono come le Ombre (shade.gd), ma con un modello
# animato. Camminano, attaccano quando toccano, barcollano se colpiti e recitano la morte.

const Util = preload("res://scripts/util.gd")

# per ogni tipo: modello, scala, quota (i volanti stanno in aria), vita, velocità, vista e animazioni
const KINDS := {
	"teschio": {"path": "res://assets/monsters/Ghost_Skull.gltf", "scale": 0.34, "hover": 1.0,
		"health": 2, "speed": 2.5, "sight": 10.0, "name": "Teschio Alato", "size": Vector3(0.8, 0.8, 0.8),
		"idle": "Flying_Idle", "move": "Fast_Flying", "attack": "Headbutt", "hit": "HitReact", "death": "Death",
		"glow": Color(0.20, 0.35, 0.55)},
	"funghetto": {"path": "res://assets/monsters/Mushnub.gltf", "scale": 0.28, "hover": 0.0,
		"health": 1, "speed": 2.0, "sight": 7.0, "name": "Funghetto", "size": Vector3(0.6, 0.9, 0.6),
		"idle": "Idle", "move": "Walk", "attack": "Bite_Front", "hit": "HitRecieve", "death": "Death",
		"glow": Color(0.05, 0.12, 0.05)},
	"re_fungo": {"path": "res://assets/monsters/MushroomKing.gltf", "scale": 0.60, "hover": 0.0,
		"health": 5, "speed": 1.7, "sight": 8.0, "name": "Re Fungo", "size": Vector3(1.0, 2.1, 1.0),
		"idle": "Idle", "move": "Walk", "attack": "Punch", "hit": "HitReact", "death": "Death",
		"glow": Color(0.12, 0.04, 0.10)},
}
const DEATH_TIME := 1.1

var kind: String = "funghetto"
var cfg: Dictionary = {}
var anim: AnimationPlayer = null
var mats: Array[ShaderMaterial] = []
var acting: float = 0.0          # un attacco o un colpo subito in corso: non interrompere


func configure(kind_name: String) -> void:
	kind = kind_name
	cfg = KINDS[kind]
	max_health = cfg["health"]
	chase_speed = cfg["speed"]
	sight = cfg["sight"]
	body_size = cfg["size"]
	body_lift = float(cfg["hover"]) * 0.8


func display_name() -> String:
	return cfg.get("name", "Mostro")


func center() -> Vector3:
	return global_position + Vector3(0.0, 0.5 + float(cfg["hover"]) + float(cfg["scale"]) * 1.2, 0.0)


func _build() -> void:
	body = Node3D.new()
	add_child(body)
	var model: Node3D = (load(cfg["path"]) as PackedScene).instantiate()
	model.scale = Vector3.ONE * float(cfg["scale"])
	body.add_child(model)
	mats = Util.psxify(model)
	var found := model.find_children("*", "AnimationPlayer", true, false)
	if found.size() > 0:
		anim = found[0]
		for clip: String in [cfg["idle"], cfg["move"]]:
			if anim.has_animation(clip):
				anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		anim.play(cfg["idle"])


func reset() -> void:
	super.reset()
	acting = 0.0
	if body:
		body.scale = Vector3.ONE
	if anim:
		anim.play(cfg["idle"], 0.2)


func hit(from_dir: Vector3, amount: int = 1) -> void:
	super.hit(from_dir, amount)
	if health <= 0:
		die()
	elif amount > 0:
		_act(cfg["hit"], 0.45)


func attack() -> void:
	_act(cfg["attack"], 0.7)


func die() -> void:
	dying = DEATH_TIME
	chasing = false
	if anim and anim.has_animation(cfg["death"]):
		anim.play(cfg["death"], 0.1)


# Durante la morte: si accascia, poi si rimpicciolisce e sparisce
func update_dying(delta: float) -> void:
	dying = maxf(0.0, dying - delta)
	flash = maxf(0.0, flash - delta)
	_tint()
	if dying < 0.35:
		body.scale = Vector3.ONE * maxf(0.01, dying / 0.35)


func _act(clip: String, length: float) -> void:
	if anim and anim.has_animation(clip):
		anim.play(clip, 0.08)
		acting = length


func _animate(delta: float, step: Vector2) -> void:
	acting = maxf(0.0, acting - delta)
	_tint()
	# i volanti ondeggiano a mezz'aria, gli altri restano a terra
	var hover := float(cfg["hover"])
	body.position.y = hover + (sin(time * 2.4) * 0.12 if hover > 0.0 else 0.0)
	if anim == null or acting > 0.0:
		return
	var clip: String = cfg["move"] if step.length() > 0.1 else cfg["idle"]
	if anim.current_animation != clip:
		anim.play(clip, 0.2)
	anim.speed_scale = 1.25 if chasing else 1.0


# Lampo chiaro quando viene colpito, un filo di luce propria di notte
func _tint() -> void:
	var g: Color = cfg["glow"]
	var v := Vector3(g.r, g.g, g.b) + Vector3.ONE * flash * 3.2
	for m in mats:
		m.set_shader_parameter("glow", v)

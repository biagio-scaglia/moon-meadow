extends RefCounted
# Mesh e materiali condivisi dagli effetti della magia: creati una volta sola,
# così ogni incantesimo non alloca nulla (va bene anche sui PC lenti).

var cached_bolt_core_mesh: SphereMesh = null
var cached_bolt_core_mat: StandardMaterial3D = null
var cached_bolt_halo_mesh: SphereMesh = null
var cached_bolt_halo_mat: StandardMaterial3D = null
var cached_spark_mesh: BoxMesh = null
var cached_spark_mat: StandardMaterial3D = null
var cached_debris_mesh: BoxMesh = null
var cached_debris_mat: StandardMaterial3D = null
var cached_fracture_mat: StandardMaterial3D = null
var cached_dust_mat: StandardMaterial3D = null
var cached_burst_sphere: SphereMesh = null


func _init() -> void:
	cached_bolt_core_mesh = SphereMesh.new()
	cached_bolt_core_mesh.radius = 0.15
	cached_bolt_core_mesh.height = 0.30
	cached_bolt_core_mesh.radial_segments = 8
	cached_bolt_core_mesh.rings = 4
	cached_bolt_core_mat = StandardMaterial3D.new()
	cached_bolt_core_mat.albedo_color = Color(0.95, 0.78, 1.0)
	cached_bolt_core_mat.emission_enabled = true
	cached_bolt_core_mat.emission = Color(0.74, 0.24, 1.0)
	cached_bolt_core_mat.emission_energy_multiplier = 3.2
	cached_bolt_core_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	cached_bolt_halo_mesh = SphereMesh.new()
	cached_bolt_halo_mesh.radius = 0.28
	cached_bolt_halo_mesh.height = 0.56
	cached_bolt_halo_mesh.radial_segments = 8
	cached_bolt_halo_mesh.rings = 4
	cached_bolt_halo_mat = StandardMaterial3D.new()
	cached_bolt_halo_mat.albedo_color = Color(0.58, 0.14, 0.96, 0.45)
	cached_bolt_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cached_bolt_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	cached_bolt_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	cached_spark_mesh = BoxMesh.new()
	cached_spark_mesh.size = Vector3(0.08, 0.08, 0.08)
	cached_spark_mat = StandardMaterial3D.new()
	cached_spark_mat.albedo_color = Color(0.86, 0.50, 1.0)
	cached_spark_mat.emission_enabled = true
	cached_spark_mat.emission = Color(0.72, 0.22, 1.0)
	cached_spark_mat.emission_energy_multiplier = 2.6
	cached_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	cached_debris_mesh = BoxMesh.new()
	cached_debris_mesh.size = Vector3(0.28, 0.22, 0.26)
	cached_debris_mat = StandardMaterial3D.new()
	cached_debris_mat.albedo_color = Color(0.56, 0.58, 0.60)
	var st_path: String = "res://assets/textures/tiny_texture_pack_2/Stone/Stone_05-128x128.png"
	if ResourceLoader.exists(st_path):
		var st_tex: Texture2D = load(st_path) as Texture2D
		if st_tex:
			cached_debris_mat.albedo_texture = st_tex
			cached_debris_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST

	cached_fracture_mat = StandardMaterial3D.new()
	cached_fracture_mat.albedo_color = Color(0.42, 0.34, 0.54)
	cached_fracture_mat.emission_enabled = true
	cached_fracture_mat.emission = Color(0.66, 0.22, 1.0)
	cached_fracture_mat.emission_energy_multiplier = 1.6

	cached_dust_mat = StandardMaterial3D.new()
	cached_dust_mat.albedo_color = Color(0.68, 0.60, 0.78, 0.58)
	cached_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cached_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	cached_burst_sphere = SphereMesh.new()
	cached_burst_sphere.radius = 0.26
	cached_burst_sphere.height = 0.52
	cached_burst_sphere.radial_segments = 8
	cached_burst_sphere.rings = 4

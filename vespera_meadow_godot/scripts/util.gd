extends RefCounted
# Piccoli aiuti condivisi tra i moduli.


static func load_texture(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var tex := load(res_path)
		if tex is Texture2D:
			return tex
	var abs_path := ProjectSettings.globalize_path(res_path)
	var img := Image.load_from_file(abs_path)
	if img != null and not img.is_empty():
		return ImageTexture.create_from_image(img)
	return null


# Mette lo shader PSX (vertici agganciati alla griglia, niente filtro) su tutti i materiali
# di un modello esterno. Restituisce i materiali creati, per farli lampeggiare quando colpiti.
static func psxify(node: Node, mats: Array[ShaderMaterial] = []) -> Array[ShaderMaterial]:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var mesh: Mesh = mi.mesh
		for i in range(mesh.get_surface_count() if mesh else 0):
			var src := mi.get_active_material(i)
			var sm := ShaderMaterial.new()
			sm.shader = preload("res://shaders/psx_prop.gdshader")
			if src is BaseMaterial3D:
				var bm := src as BaseMaterial3D
				if bm.albedo_texture:
					sm.set_shader_parameter("albedo_tex", bm.albedo_texture)
				sm.set_shader_parameter("albedo_color", bm.albedo_color)
				if bm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					sm.set_shader_parameter("alpha_cut", 0.5)   # foglie ritagliate: niente vetro, bordi netti come su PS1
			mi.set_surface_override_material(i, sm)
			mats.append(sm)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for c in node.get_children():
		psxify(c, mats)
	return mats

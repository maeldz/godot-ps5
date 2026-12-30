# SPDX-License-Identifier: MIT
class_name Art
## Materials and meshes for the toy look: glossy plastic, rounded boxes, primitives merged into one mesh.

const INK := Color("#1d2433")
const GODOT_BLUE := Color("#478cbf")

static var _mats := {}
## Blob shadows show only when the sun casts none (the fast quality setting).
static var blobs_on := false


## Glossy toy plastic (cached by colour + flags): a sharp highlight, a soft rim, the sky in its sheen.
## outline is kept for callers but the plastic look has none.
static func toon(c: Color, _outline := false, emission := 0.0) -> StandardMaterial3D:
	return plastic(c, 0.3, emission)


static func plastic(c: Color, roughness := 0.3, emission := 0.0, metallic := 0.0) -> StandardMaterial3D:
	var key := "%s|%s|%s|%s" % [c.to_html(), roughness, emission, metallic]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = roughness
	m.metallic = metallic
	m.metallic_specular = 0.6 if roughness < 0.6 else 0.12
	m.rim_enabled = roughness < 0.6 # matte surfaces (floors) seen edge-on would glow white
	m.rim = 0.15
	m.rim_tint = 0.5
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emission
	_mats[key] = m
	return m


## Polished metal (gears).
static func metal(c: Color, roughness := 0.3) -> StandardMaterial3D:
	return plastic(c, roughness, 0.3, 0.45)


## A TPS-demo surface (tps/textures: anti_slip, painted_gun_metal, rivet_panels, tech_panels, steel) in a toy
## colour: the tint is the paint, the maps give the relief, wear, roughness and metal. Mapped in world space
## (triplanar), so any primitive takes it without UVs; scale = repeats per metre.
static func pbr(name: String, tint: Color, scale := 1.0, metallic := 1.0) -> StandardMaterial3D:
	var key := "pbr|%s|%s|%s|%s" % [name, tint.to_html(), scale, metallic]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	var orm: Texture2D = load("res://tps/textures/%s_orm.png" % name)
	m.normal_enabled = true
	m.normal_texture = load("res://tps/textures/%s_normal.png" % name)
	m.roughness = 1.0
	m.roughness_texture = orm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.metallic = metallic
	m.metallic_texture = orm
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.metallic_specular = 0.5
	m.ao_enabled = true
	m.ao_texture = orm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats[key] = m
	return m


static func ink(width := 0.025) -> StandardMaterial3D:
	var key := "ink|%s" % width
	if _mats.has(key):
		return _mats[key]
	var o := StandardMaterial3D.new()
	o.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	o.albedo_color = INK
	o.cull_mode = BaseMaterial3D.CULL_FRONT
	o.grow = true
	o.grow_amount = width
	_mats[key] = o
	return o


static func unshaded(c: Color, transparent := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	if transparent or c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


## A box with rounded edges, like a moulded toy part (meshes are cached by size).
static func box(size: Vector3, radius := -1.0) -> Mesh:
	var r := radius if radius >= 0.0 else minf(0.12, minf(size.x, minf(size.y, size.z)) * 0.22)
	if r < 0.008:
		var b := BoxMesh.new()
		b.size = size
		return b
	var key := "rbox|%s|%s" % [size, r]
	if _mats.has(key):
		return _mats[key]
	var m := _rounded_box(size, r)
	_mats[key] = m
	return m


static func _rounded_box(size: Vector3, r: float) -> ArrayMesh:
	const ARC := 3   # steps across each rounded edge
	var h := size * 0.5
	var inner := h - Vector3.ONE * r
	# grid coordinates along an axis of half-length e: an arc at each end, flat in between
	var coords := func(e: float) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		for k in ARC + 1:
			out.append(-e + r - r * cos(k / float(ARC) * PI / 2))
		for k in range(ARC, -1, -1):
			out.append(e - r + r * cos(k / float(ARC) * PI / 2))
		return out
	var cx: PackedFloat32Array = coords.call(h.x)
	var cy: PackedFloat32Array = coords.call(h.y)
	var cz: PackedFloat32Array = coords.call(h.z)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# each face: normal axis, the two in-plane axes (u, v) and their coordinate lists
	var faces := [
		[Vector3.RIGHT, Vector3.BACK, Vector3.UP, cz, cy], [Vector3.LEFT, Vector3.FORWARD, Vector3.UP, cz, cy],
		[Vector3.UP, Vector3.RIGHT, Vector3.BACK, cx, cz], [Vector3.DOWN, Vector3.RIGHT, Vector3.FORWARD, cx, cz],
		[Vector3.BACK, Vector3.LEFT, Vector3.UP, cx, cy], [Vector3.FORWARD, Vector3.RIGHT, Vector3.UP, cx, cy],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var cu: PackedFloat32Array = f[3]
		var cv: PackedFloat32Array = f[4]
		var grid := []
		for j in cv.size():
			var row := []
			for i in cu.size():
				var p := n * n.abs().dot(h) + u * cu[i] + v * cv[j]
				var q := p.clamp(-inner, inner)
				var d := p - q
				var nn := d.normalized() if d.length() > 0.00001 else n
				row.append([q + nn * r, nn])
			grid.append(row)
		for j in cv.size() - 1:
			for i in cu.size() - 1:
				var a: Array = grid[j][i]
				var b: Array = grid[j][i + 1]
				var c: Array = grid[j + 1][i + 1]
				var d2: Array = grid[j + 1][i]
				for vtx in [a, b, c, a, c, d2]:
					st.set_normal(vtx[1])
					st.add_vertex(vtx[0])
	return st.commit()


static func sphere(radius: float, rings := 12) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = rings * 2
	m.rings = rings
	return m


static func capsule(radius: float, height: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = height
	m.radial_segments = 16
	m.rings = 6
	return m


static func cylinder(top: float, bottom: float, height: float, sides := 24) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = height
	m.radial_segments = sides
	m.rings = 1
	return m


static func mesh(m: Mesh, mat: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = at
	return mi


## Several primitives merged into one mesh (one draw call): parts = [[mesh, Transform3D], ...].
static func merge(parts: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in parts:
		var pm: Mesh = p[0]
		st.append_from(pm, 0, p[1])
	return st.commit()


## The collectible gear: a rim with eight teeth and a hole-less hub.
static func gear_mesh() -> ArrayMesh:
	if _mats.has("gear_mesh"):
		return _mats["gear_mesh"]
	var parts := [[cylinder(0.42, 0.42, 0.16, 20), Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO)]]
	for i in 8:
		var a := TAU * i / 8.0
		var b := Basis(Vector3.FORWARD, a)
		parts.append([box(Vector3(0.18, 0.2, 0.16)), Transform3D(b, b * Vector3(0, 0.48, 0))])
	parts.append([cylinder(0.16, 0.16, 0.24, 12), Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO)])
	var m := merge(parts)
	_mats["gear_mesh"] = m
	return m


## A soft dark disc that sits under things (shadows are off on the PS5 GL stack).
static func blob(radius: float) -> MeshInstance3D:
	if not _mats.has("blob_mat"):
		var g := Gradient.new()
		g.set_color(0, Color(0, 0, 0, 0.45))
		g.set_color(1, Color(0, 0, 0, 0))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(0.5, 0.0)
		t.width = 64
		t.height = 64
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = t
		m.render_priority = -1
		_mats["blob_mat"] = m
	var q := QuadMesh.new()
	q.size = Vector2(radius * 2, radius * 2)
	q.orientation = PlaneMesh.FACE_Y
	var mi := mesh(q, _mats["blob_mat"])
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_to_group("blob")
	mi.visible = blobs_on
	return mi


static func label(text: String, size := 96, color := Color.WHITE) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.outline_size = size / 5
	l.modulate = color
	l.outline_modulate = INK
	l.pixel_size = 0.005
	l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	return l


## Burst of little cubes or puffs (CPU particles: fine on the Compatibility renderer).
static func burst(parent: Node, at: Vector3, color: Color, amount := 16, speed := 4.0, size := 0.12) -> void:
	var p := CPUParticles3D.new()
	p.mesh = box(Vector3.ONE * size)
	p.material_override = toon(color)
	p.amount = amount
	p.one_shot = true
	p.explosiveness = 1.0
	p.lifetime = 0.7
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -14, 0)
	p.angular_velocity_min = -360
	p.angular_velocity_max = 360
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	p.finished.connect(p.queue_free)

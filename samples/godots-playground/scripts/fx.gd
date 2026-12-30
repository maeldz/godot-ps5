# SPDX-License-Identifier: MIT
class_name Fx
## One-shot effects built on the TPS demo's textures (tps/fx): sparks, dust puffs, a blast ring and a flare.
## CPU particles and tweened quads only, so they run the same on the Compatibility renderer.

static var _cache := {}


static func _mat(tex: String, additive: bool, billboard: int) -> StandardMaterial3D:
	var key := "%s|%s|%s" % [tex, additive, billboard]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = load("res://tps/fx/%s.png" % tex)
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = billboard
	m.billboard_keep_scale = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	_cache[key] = m
	return m


static func _fade(c: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, c)
	g.set_color(1, Color(c, 0.0))
	return g


static func _emit(parent: Node, p: CPUParticles3D, at: Vector3) -> void:
	p.one_shot = true
	p.explosiveness = 1.0
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	p.finished.connect(p.queue_free)


## Hot streaks flying off a hit, along dir.
static func sparks(parent: Node, at: Vector3, dir: Vector3, color := Color("#ffc46b"), amount := 14) -> void:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.32)
	p.mesh = q
	p.material_override = _mat("spark", true, BaseMaterial3D.BILLBOARD_DISABLED)
	p.amount = amount
	p.lifetime = 0.45
	p.direction = dir.normalized() if dir.length() > 0.01 else Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = 4.0
	p.initial_velocity_max = 9.0
	p.gravity = Vector3(0, -16, 0)
	p.particle_flag_align_y = true
	p.color = Color(color, 1.0)
	p.color_ramp = _fade(Color.WHITE)
	_emit(parent, p, at)


## Soft puffs: landings, breaking crates, pops.
static func dust(parent: Node, at: Vector3, color: Color, amount := 8, size := 0.7, up := 1.2) -> void:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size
	p.mesh = q
	p.material_override = _mat("smoke_puff", false, BaseMaterial3D.BILLBOARD_PARTICLES)
	p.amount = amount
	p.lifetime = 0.8
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = up * 0.5
	p.initial_velocity_max = up * 1.5
	p.gravity = Vector3(0, 0.6, 0)
	p.damping_min = 2.0
	p.damping_max = 3.0
	p.angle_min = -180
	p.angle_max = 180
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.1
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.5))
	grow.add_point(Vector2(1, 1.6))
	p.scale_amount_curve = grow
	p.color_ramp = _fade(Color(color.lightened(0.25), 0.75))
	_emit(parent, p, at)


## A flat shock ring that spreads over the ground.
static func ring(parent: Node, at: Vector3, color: Color, radius := 2.2, time := 0.35) -> void:
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 2.0
	q.orientation = PlaneMesh.FACE_Y
	_quad(parent, q, _mat("blast_ring", true, BaseMaterial3D.BILLBOARD_DISABLED), at + Vector3(0, 0.05, 0), color, 0.15, radius, time)


## A bright star flash that faces the camera.
static func flare(parent: Node, at: Vector3, color: Color, size := 1.4, time := 0.3) -> void:
	var q := QuadMesh.new()
	_quad(parent, q, _mat("flare", true, BaseMaterial3D.BILLBOARD_ENABLED), at, color, size * 0.3, size, time)


static func _quad(parent: Node, q: QuadMesh, base: StandardMaterial3D, at: Vector3, color: Color, from: float, to: float, time: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = base
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = at
	mi.scale = Vector3.ONE * from
	mi.rotation.y = randf() * TAU
	var tw := mi.create_tween().set_parallel()
	tw.tween_property(mi, "scale", Vector3.ONE * to, time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	var start := Color(color, 1.0)
	tw.tween_method(func(a: float): _tint(mi, Color(start, a)), 1.0, 0.0, time).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


static func _tint(mi: MeshInstance3D, c: Color) -> void:
	# QuadMesh has no vertex colours, so fade through a material copy made on the first call
	var m: StandardMaterial3D = mi.material_override
	if not mi.has_meta("own"):
		m = m.duplicate()
		mi.material_override = m
		mi.set_meta("own", true)
	m.albedo_color = c

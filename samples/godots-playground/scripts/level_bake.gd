# SPDX-License-Identifier: MIT
class_name LevelBake
## Baked lighting for the island. The world is built in code; the static part of it (ground, rocks, pillars,
## trees, the deck...) is copied into res://level/island.tscn with lightmap UVs and a LightmapGI, and the
## editor bakes it (tools/bake.sh). At run time the world drops its own static meshes and loads that scene.
##
## The sun keeps its "dynamic" bake mode: its direct light and shadows stay real-time (the robot moves), the
## lightmap holds the sky light and the bounce, which is where the soft, grounded look comes from.

const SCENE := "res://level/island.tscn"
const TEXEL := 0.17 # metres per lightmap texel


## Static geometry: everything not inside a moving thing (robot, stations, crates, gears) or marked "dynamic".
static func is_static(n: Node, world: Node) -> bool:
	var p := n
	while p and p != world:
		if p is Robot or p is Station or p is Crate or p is Gear or p.has_meta("dynamic"):
			return false
		p = p.get_parent()
	return p == world


static func statics(world: Node) -> Array[GeometryInstance3D]:
	var out: Array[GeometryInstance3D] = []
	for n in world.find_children("*", "GeometryInstance3D", true, false):
		if (n is MeshInstance3D or (n is MultiMeshInstance3D and n.has_meta("bake"))) and n.visible and is_static(n, world):
			out.append(n)
	return out


## Swap the world's static meshes for the baked scene. False when there is no bake yet.
static func apply(world: Node3D) -> bool:
	if not ResourceLoader.exists(SCENE):
		return false
	for g in statics(world):
		g.free()
	var level: Node3D = (load(SCENE) as PackedScene).instantiate()
	for n in level.get_children():
		if n is DirectionalLight3D: # the bake's sun; the world has its own
			n.free()
	world.add_child(level)
	return true


## Write the bake scene from a built world (run the game with -- --export-level).
static func export(world: Node3D, sun: DirectionalLight3D, sky: Sky, sky_energy: float) -> void:
	var root := Node3D.new()
	root.name = "Island"
	var unwrapped := {}
	var count := 0
	for g in statics(world):
		var items: Array = [] # [mesh, global transform]
		if g is MultiMeshInstance3D:
			# the instance transforms, kept by the world (a headless run's multimesh keeps none)
			for t: Transform3D in g.get_meta("bake"):
				items.append([g.multimesh.mesh, g.global_transform * t])
		else:
			items.append([g.mesh, g.global_transform])
		for it in items:
			var xf: Transform3D = it[1]
			var key := "%d|%s" % [(it[0] as Mesh).get_instance_id(), xf.basis.get_scale().snapped(Vector3.ONE * 0.01)]
			if not unwrapped.has(key):
				unwrapped[key] = _unwrap(it[0], xf)
			var mi := MeshInstance3D.new()
			mi.name = "M%d" % count
			count += 1
			mi.mesh = unwrapped[key]
			mi.material_override = g.material_override
			mi.cast_shadow = g.cast_shadow
			mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
			mi.transform = xf
			root.add_child(mi)
			mi.owner = root
	var s := DirectionalLight3D.new()
	s.name = "Sun"
	s.transform = sun.global_transform
	s.light_color = sun.light_color
	s.light_energy = sun.light_energy
	s.light_bake_mode = Light3D.BAKE_DYNAMIC
	s.shadow_enabled = true
	root.add_child(s)
	s.owner = root
	var lm := LightmapGI.new()
	lm.name = "LightmapGI"
	lm.quality = LightmapGI.BAKE_QUALITY_MEDIUM
	lm.bounces = 3
	lm.directional = false
	lm.use_denoiser = true
	lm.environment_mode = LightmapGI.ENVIRONMENT_MODE_CUSTOM_SKY
	lm.environment_custom_sky = sky
	lm.environment_custom_energy = sky_energy
	lm.max_texture_size = 4096
	root.add_child(lm)
	lm.owner = root
	var ps := PackedScene.new()
	ps.pack(root)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SCENE.get_base_dir()))
	var err := ResourceSaver.save(ps, SCENE)
	print("[LevelBake] wrote %s: %d meshes (%d unwrapped) err %d" % [SCENE, count, unwrapped.size(), err])
	root.free()


static func _unwrap(src: Mesh, xf: Transform3D) -> ArrayMesh:
	var am := ArrayMesh.new()
	for i in src.get_surface_count():
		var arrays := src.surface_get_arrays(i)
		arrays[Mesh.ARRAY_TEX_UV2] = null
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var err := am.lightmap_unwrap(Transform3D(xf.basis, Vector3.ZERO), TEXEL)
	if err != OK:
		push_warning("[LevelBake] unwrap failed (%d)" % err)
	return am

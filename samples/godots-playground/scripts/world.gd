# SPDX-License-Identifier: MIT
extends Node3D
## Godot's Playground: a small island with one station for each thing the DualSense does, and gears to
## find. Everything is built here in code from primitives; sounds and music come from tools/make_audio.gd.

const SAVE := "user://playground.cfg"
const SPAWN := Vector3(0, 0.2, 4)

const ZONES := {
	"plaza": ["The Plaza", Color("#478cbf")],
	"hill": ["Spring Hill", Color("#7bd389")],
	"road": ["Rumble Road", Color("#ff9f43")],
	"beach": ["Sunny Beach", Color("#ffd166")],
	"workshop": ["The Workshop", Color("#9b7bff")],
}

## Gears lying around: id -> position.
const GEARS := {
	"plaza_1": Vector3(-5, 1, 7), "plaza_2": Vector3(5, 1, -13),
	"hill_top_1": Vector3(-2.5, 11, -26), "hill_top_2": Vector3(2.5, 11, -26), "hill_top_3": Vector3(0, 11, -29.5),
	"hill_pillar": Vector3(7, 5.6, -24.5), "hill_sky": Vector3(0, 12.5, -17),
	"road_sand": Vector3(15.7, 1, 0), "road_wood": Vector3(19.1, 1, 0), "road_metal": Vector3(22.5, 1, 0),
	"road_ice": Vector3(25.9, 1, 0), "road_logs": Vector3(29.3, 1.2, 0),
	"beach_1": Vector3(-15, 1, 31), "beach_2": Vector3(16, 1, 29), "beach_3": Vector3(4, 1, 35),
	"workshop_1": Vector3(-29, 1, -6),
}
## Crates: position -> the gear inside ("" = empty).
const CRATES := [
	[Vector3(7, 0, -3), "crate_plaza"], [Vector3(-10, 0, 35), "crate_beach"], [Vector3(-16, 0.08, -7), ""],
	[Vector3(31, 0, 3.5), "crate_road"], [Vector3(-6, 0, -18), ""], [Vector3(-25, 0.08, 7), ""],
	[Vector3(-11, 0, 36.5), ""], [Vector3(8, 0, -4.5), ""],
]
const STATION_GEARS := ["steps", "maze", "balloon", "draw"]

var robot: Robot
var cam: Cam
var hud: Hud
var playing := false

var _stations: Array[Station] = []
var _active: Station
var _prompt_cache: Array = []
var _collected: Array = []
var _cfg := ConfigFile.new()
var _zone := ""
var _statue_eyes: Array[Node3D] = []
var _clouds: Node3D
var _sign: Station
var _crates: Array[Crate] = []
var _total := 0
var quality := 1
var _env: Environment
var _ground_shader: Shader
var _sun: DirectionalLight3D


func _ready() -> void:
	_cfg.load(SAVE)
	_collected = _cfg.get_value("progress", "gears", [])
	_total = GEARS.size() + STATION_GEARS.size()
	for c in CRATES:
		if c[1] != "":
			_total += 1
	_environment()
	_island()
	_plaza()
	_hill()
	_road()
	_beach()
	_workshop()
	_decor()
	if OS.get_cmdline_user_args().has("--export-level"):
		LevelBake.export(self, _sun, _env.sky, _env.ambient_light_energy)
		set_process(false)
		get_tree().quit()
		return
	if not OS.get_cmdline_user_args().has("--no-bake"):
		LevelBake.apply(self)
	robot = Robot.new()
	robot.position = SPAWN
	robot.frozen = true
	add_child(robot)
	robot.punched.connect(_on_punch)
	cam = Cam.new()
	add_child(cam)
	cam.target = robot
	cam.current = true
	hud = Hud.new()
	add_child(hud)
	hud.gears(_collected.size(), _total)
	hud.pause_toggled.connect(_toggle_pause)
	for g in GEARS:
		_spawn_gear(g, GEARS[g])
	for c in CRATES:
		var cr := Crate.new()
		cr.position = c[0]
		cr.rotation.y = randf() * TAU
		cr.gear_id = c[1]
		add_child(cr)
		cr.broken.connect(_on_crate)
		_crates.append(cr)
	for s in _stations:
		if s.has_method("mark_done") and _station_gear(s) in _collected:
			s.mark_done()
	Sfx.music("music_main")
	Pad.light(ZONES.plaza[1])
	if OS.get_cmdline_user_args().has("--play"):
		_start()


func _station_gear(s: Station) -> String:
	return s.get_meta("gear", "")


# ---------------------------------------------------------------- world


func _environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("#3d8ee0")
	sm.sky_horizon_color = Color("#bfe4fa")
	sm.sky_curve = 0.12
	sm.ground_horizon_color = Color("#bfe4fa")
	sm.ground_bottom_color = Color("#2a74b0")
	sm.sun_angle_max = 12.0
	sm.sun_curve = 0.08
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.42
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.1
	env.adjustment_contrast = 1.06
	env.fog_enabled = true
	env.fog_light_color = Color("#bfe4fa")
	env.fog_density = 0.003
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_env = env
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-52, -35, 0)
	_sun.light_energy = 0.95
	_sun.light_color = Color("#fff2dc")
	_sun.shadow_bias = 0.04
	_sun.shadow_normal_bias = 1.2
	_sun.shadow_blur = 1.5
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 32.0
	_sun.directional_shadow_fade_start = 0.75
	add_child(_sun)
	RenderingServer.directional_shadow_atlas_set_size(2048, true)
	set_quality(_cfg.get_value("settings", "quality", 1))


## 0: fast (blob shadows only), 1: real sun shadows near the robot, 2: sharper and farther shadows.
func set_quality(q: int) -> void:
	quality = clampi(q, 0, 2)
	_sun.shadow_enabled = quality > 0
	_sun.directional_shadow_max_distance = 32.0 if quality < 2 else 55.0
	RenderingServer.directional_shadow_atlas_set_size(2048 if quality < 2 else 4096, true)
	_env.glow_enabled = quality > 0
	Art.blobs_on = quality == 0
	if is_inside_tree():
		get_tree().call_group("blob", "set_visible", quality == 0)


func _body(shape: Shape3D, at: Vector3, surface: String) -> StaticBody3D:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = shape
	b.add_child(c)
	b.position = at
	b.set_meta("surface", surface)
	add_child(b)
	return b


func _cyl_shape(r: float, h: float) -> CylinderShape3D:
	var s := CylinderShape3D.new()
	s.radius = r
	s.height = h
	return s


func _box_shape(size: Vector3) -> BoxShape3D:
	var s := BoxShape3D.new()
	s.size = size
	return s


func _island() -> void:
	# sand all round, the grass sits north of centre so the beach is wide in the south
	var sand := _body(_cyl_shape(42, 6), Vector3(0, -3.02, 0), "sand")
	var sm := Art.mesh(Art.cylinder(42, 47, 6, 96), _ground("#d6b47a", "#c39d62", 0.35, 0.6))
	sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sand.add_child(sm)
	var grass := _body(_cyl_shape(30, 4), Vector3(0, -2.0, -4), "grass")
	var gm := Art.mesh(Art.cylinder(30, 30.6, 4, 96), _ground("#69b35f", "#47944f", 0.18, 0.9))
	gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grass.add_child(gm)
	var lip := Art.mesh(Art.cylinder(30.6, 30.9, 0.04, 96), Art.plastic(Color("#5fa865"), 0.8), Vector3(0, -0.035, -4))
	lip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lip)
	var sea := Art.mesh(_sea_mesh(), _sea_material(), Vector3(0, -0.7, 0))
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sea.set_meta("dynamic", true)
	add_child(sea)


## Ground with a soft two-tone pattern and fine speckle, so large areas don't look flat.
func _ground(a: String, b: String, scale: float, roughness: float) -> ShaderMaterial:
	if not _ground_shader:
		_ground_shader = Shader.new()
		_ground_shader.code = """
shader_type spatial;
uniform vec3 col_a : source_color;
uniform vec3 col_b : source_color;
uniform float scale = 0.2;
uniform float rough = 0.8;
varying vec3 wp;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float n = noise(wp.xz * scale) * 0.65 + noise(wp.xz * scale * 3.3) * 0.35;
	vec3 c = mix(col_a, col_b, smoothstep(0.25, 0.8, n));
	c *= 0.93 + noise(wp.xz * 9.0) * 0.12;
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = 0.3;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _ground_shader
	m.set_shader_parameter("col_a", Color(a))
	m.set_shader_parameter("col_b", Color(b))
	m.set_shader_parameter("scale", scale)
	m.set_shader_parameter("rough", roughness)
	return m


func _sea_mesh() -> PlaneMesh:
	var p := PlaneMesh.new()
	p.size = Vector2(420, 420)
	p.subdivide_width = 70
	p.subdivide_depth = 70
	return p


func _sea_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode specular_schlick_ggx;
uniform vec3 deep : source_color = vec3(0.04, 0.30, 0.62);
uniform vec3 shallow : source_color = vec3(0.22, 0.78, 0.82);
varying vec3 wp;
float wave(vec2 p, vec2 d, float k, float s) { return sin(dot(p, d) * k + TIME * s); }
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = wave(wp.xz, vec2(1.0, 0.2), 0.18, 1.1) * 0.13 + wave(wp.xz, vec2(-0.3, 1.0), 0.15, 0.8) * 0.12
			+ wave(wp.xz, vec2(0.7, 0.7), 0.5, 1.9) * 0.04;
	VERTEX.y += h;
	// slope of the same waves for the normal
	float dx = cos(dot(wp.xz, vec2(1.0, 0.2)) * 0.18 + TIME * 1.1) * 0.13 * 0.18
			+ cos(dot(wp.xz, vec2(-0.3, 1.0)) * 0.15 + TIME * 0.8) * 0.12 * 0.15 * -0.3
			+ cos(dot(wp.xz, vec2(0.7, 0.7)) * 0.5 + TIME * 1.9) * 0.04 * 0.5 * 0.7;
	float dz = cos(dot(wp.xz, vec2(1.0, 0.2)) * 0.18 + TIME * 1.1) * 0.13 * 0.18 * 0.2
			+ cos(dot(wp.xz, vec2(-0.3, 1.0)) * 0.15 + TIME * 0.8) * 0.12 * 0.15
			+ cos(dot(wp.xz, vec2(0.7, 0.7)) * 0.5 + TIME * 1.9) * 0.04 * 0.5 * 0.7;
	NORMAL = normalize(vec3(-dx * 3.0, 1.0, -dz * 3.0));
}
void fragment() {
	float r = length(wp.xz);
	vec3 c = mix(deep, shallow, smoothstep(75.0, 44.0, r));
	float foam = smoothstep(0.55, 0.95, sin(r * 2.0 - TIME * 1.6)) * smoothstep(49.0, 44.5, r);
	foam += smoothstep(45.5, 44.2, r) * 0.8;
	c = mix(c, vec3(1.0), clamp(foam, 0.0, 1.0) * 0.75);
	ALBEDO = c;
	ROUGHNESS = mix(0.06, 0.6, clamp(foam, 0.0, 1.0));
	SPECULAR = 0.7;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


func _zone_of(p: Vector3) -> String:
	if p.x > 13.0 and absf(p.z) < 10.0:
		return "road"
	if p.z < -13.0:
		return "hill"
	if p.x < -13.0:
		return "workshop"
	if p.z > 22.0:
		return "beach"
	return "plaza"


func zone_light() -> void:
	Pad.light(ZONES[_zone_of(robot.global_position)][1])


func _add_station(s: Station, at: Vector3, face := Vector3.INF, gear := "") -> Station:
	s.world = self
	s.position = at
	if face != Vector3.INF:
		s.rotation.y = atan2(face.x - at.x, face.z - at.z)
	if gear != "":
		s.set_meta("gear", gear)
	add_child(s)
	_stations.append(s)
	return s


## Gears a station gives the first time it is done.
func _reward(s: Station, offset: Vector3) -> void:
	var id := _station_gear(s)
	_spawn_gear(id, s.global_position + offset, true)


func _plaza() -> void:
	# a paved circle and the big robot statue
	add_child(Art.mesh(Art.cylinder(9, 9, 0.06, 64), Art.plastic(Color("#d79a62"), 0.7), Vector3(0, 0.0, -4)))
	var ring := Art.mesh(Art.cylinder(9.3, 9.3, 0.05, 48), Art.plastic(Color("#a5683f"), 0.7), Vector3(0, -0.005, -4))
	add_child(ring)
	var ped := _body(_cyl_shape(2.6, 1.6), Vector3(0, 0.8, -7), "metal")
	ped.add_child(Art.mesh(Art.cylinder(2.4, 2.7, 1.6, 32), Art.pbr("tech_panels", Color("#c7d0db"), 0.6, 0.5)))
	_statue(Vector3(0, 1.6, -7), 3.2)
	_sign = _add_station(load("res://scripts/stations/name_sign.gd").new(), Vector3(6.5, 0, 3), SPAWN + Vector3(0, 0, 4))
	_sign.call("set_player_name", _cfg.get_value("progress", "name", ""))
	_sign.connect("named", func(t: String):
		_cfg.set_value("progress", "name", t)
		_save())


## The giant Godot head; its pupils follow you around.
func _statue(at: Vector3, k: float) -> void:
	var root := Node3D.new()
	root.position = at
	add_child(root)
	var head := Node3D.new()
	head.position.y = 0.5 * k
	root.add_child(head)
	_statue_eyes.assign(Robot.build_head(head, k))
	for e in _statue_eyes:
		e.set_meta("dynamic", true)
	_body(_cyl_shape(0.6 * k, 0.95 * k), at + Vector3(0, 0.5 * k, 0), "metal")


func _hill() -> void:
	var rock := Art.toon(Color("#8f8a83"), true)
	var plateau := _body(_cyl_shape(6, 10), Vector3(0, 5, -26), "grass")
	plateau.add_child(Art.mesh(Art.cylinder(5.6, 6.4, 10, 28), rock))
	plateau.add_child(Art.mesh(Art.cylinder(6.05, 6.05, 0.3, 28), Art.toon(Color("#7cc47f")), Vector3(0, 4.9, 0)))
	# flag on top
	var pole := Art.mesh(Art.cylinder(0.07, 0.07, 3, 8), Art.pbr("steel", Color.WHITE, 2.0, 0.9), Vector3(3.5, 11.5, -28))
	add_child(pole)
	var flag := Art.mesh(Art.box(Vector3(1.4, 0.8, 0.05)), Art.toon(Robot.BLUE, true), Vector3(4.2, 12.6, -28))
	add_child(flag)
	# stepping pillars
	for p in [[Vector3(6, 0, -18), 1.5], [Vector3(8, 0, -21.3), 3.0], [Vector3(7, 0, -24.5), 4.5]]:
		var h: float = p[1]
		var b := _body(_cyl_shape(1.2, h), p[0] + Vector3(0, h / 2, 0), "metal")
		b.add_child(Art.mesh(Art.cylinder(1.2, 1.3, h, 20), Art.pbr("rivet_panels", Color("#c7d0db"), 0.5, 0.6)))
		b.add_child(Art.mesh(Art.cylinder(1.22, 1.22, 0.12, 20), Art.pbr("anti_slip", Color("#ff9f43"), 1.0, 0.4), Vector3(0, h / 2, 0)))
	_add_station(load("res://scripts/stations/spring_pad.gd").new(), Vector3(0, 0, -16.5))
	var l := Art.label("SPRING HILL", 140, Color("#7bd389"))
	l.position = Vector3(-4, 4.5, -16)
	add_child(l)


func _road() -> void:
	var y := 0.06
	var x0 := 14.0
	var seg := 3.4
	var kinds := [["sand", "SAND", Color("#f2c879")], ["wood", "PLANKS", Color("#b07a45")],
			["metal", "METAL", Color("#9aa6b5")], ["ice", "ICE", Color("#cdeffd")], ["wood", "LOGS", Color("#8a5a2e")]]
	for i in kinds.size():
		var k: Array = kinds[i]
		var cx := x0 + seg * (i + 0.5)
		var b := _body(_box_shape(Vector3(seg, 0.12, 4.5)), Vector3(cx, y - 0.06, 0), k[0])
		var top := Art.pbr("anti_slip", k[2], 1.0, 0.7) if k[0] == "metal" else Art.plastic(k[2], 0.25 if k[0] == "ice" else 0.75)
		b.add_child(Art.mesh(Art.box(Vector3(seg, 0.12, 4.5)), top))
		match k[1]:
			"PLANKS":
				for j in 6:
					b.add_child(Art.mesh(Art.box(Vector3(0.05, 0.13, 4.5)), Art.toon(Color("#7d5330")), Vector3(-seg / 2 + 0.55 * (j + 0.6), 0, 0)))
			"METAL":
				for j in 8:
					b.add_child(Art.mesh(Art.box(Vector3(seg, 0.13, 0.06)), Art.pbr("steel", Color("#6d7886"), 2.0, 0.8), Vector3(0, 0, -2.0 + j * 0.57)))
			"ICE":
				var m := Art.toon(Color("#e8f8ff"), false, 0.3)
				b.add_child(Art.mesh(Art.box(Vector3(seg - 0.3, 0.13, 4.2)), m))
			"LOGS":
				for j in 4:
					var log := _body(_cyl_shape(0.18, 4.5), Vector3(cx - seg / 2 + 0.5 + j * 0.8, y + 0.06, 0), "wood")
					log.rotation.x = PI / 2
					log.add_child(Art.mesh(Art.cylinder(0.18, 0.18, 4.5, 12), Art.toon(Color("#a0673a"), true)))
		# an arch with the name over each strip
		var sign := Art.label(k[1], 110, k[2].lightened(0.2))
		sign.position = Vector3(cx, 3.4, 0)
		add_child(sign)
	for i in kinds.size() + 1:
		for s in [-1, 1]:
			var post := Art.mesh(Art.cylinder(0.12, 0.12, 2.8, 12), Art.pbr("painted_gun_metal", Color("#ff9f43"), 1.5, 0.5), Vector3(x0 + seg * i, 1.4, s * 2.6))
			add_child(post)
	var l := Art.label("RUMBLE ROAD", 140, Color("#ff9f43"))
	l.position = Vector3(12, 5, -6)
	add_child(l)


func _beach() -> void:
	var steps: Station = _add_station(load("res://scripts/stations/light_steps.gd").new(), Vector3(-5, 0, 32), Vector3.INF, "steps")
	steps.connect("solved", func(): _reward(steps, Vector3(0, 1, -2.5)))
	_add_station(load("res://scripts/stations/radio.gd").new(), Vector3(4, 0, 30.5), Vector3(0, 0, 20))
	# lighthouse on a rock
	var lh := Node3D.new()
	lh.position = Vector3(14, 0, 37)
	add_child(lh)
	var rock := _body(_cyl_shape(3.2, 1.6), lh.position + Vector3(0, 0.3, 0), "metal")
	rock.add_child(Art.mesh(Art.cylinder(3, 3.6, 1.6, 16), Art.toon(Color("#a7a29a"), true)))
	for i in 5:
		var c := Color("#ff5d5d") if i % 2 == 0 else Color("#f8f8f8")
		lh.add_child(Art.mesh(Art.cylinder(1.5 - i * 0.12, 1.62 - i * 0.12, 1.8, 20), Art.toon(c, true), Vector3(0, 1.9 + i * 1.8, 0)))
	lh.add_child(Art.mesh(Art.cylinder(1.3, 1.3, 0.2, 20), Art.pbr("painted_gun_metal", Color("#5a6a80"), 1.0, 0.7), Vector3(0, 10.0, 0)))
	var lamp := Art.mesh(Art.sphere(0.8, 12), Art.toon(Color("#fff6d8"), false, 0.6), Vector3(0, 10.8, 0))
	lamp.set_meta("dynamic", true)
	lh.add_child(lamp)
	lh.add_child(Art.mesh(Art.cylinder(0.1, 1.0, 0.7, 16), Art.toon(Color("#ff5d5d"), true), Vector3(0, 11.9, 0)))
	_body(_cyl_shape(1.5, 10), lh.position + Vector3(0, 5, 0), "metal")
	steps.set("lighthouse", lh)
	steps.set("lamp", lamp)
	var l := Art.label("SUNNY BEACH", 140, Color("#ffd166"))
	l.position = Vector3(-14, 4, 27)
	add_child(l)


func _workshop() -> void:
	var deck := _body(_box_shape(Vector3(17, 0.16, 18)), Vector3(-22, 0.0, 0), "wood")
	deck.add_child(Art.mesh(Art.box(Vector3(17, 0.16, 18)), Art.plastic(Color("#c49060"), 0.7)))
	for j in 12:
		deck.add_child(Art.mesh(Art.box(Vector3(0.05, 0.17, 18)), Art.toon(Color("#9c6d42")), Vector3(-8.5 + 1.42 * (j + 0.5), 0, 0)))
	var hub := Vector3(0, 0, 0)
	var board: Station = _add_station(load("res://scripts/stations/drawing_board.gd").new(), Vector3(-22, 0.08, -6.5), Vector3(-22, 0, 10), "draw")
	board.connect("first_drawing", func(): _reward(board, Vector3(0, 1, 3)))
	var maze: Station = _add_station(load("res://scripts/stations/tilt_maze.gd").new(), Vector3(-26.5, 0.08, 1.5), Vector3(-15, 0, 1.5), "maze")
	maze.connect("solved", func(): _reward(maze, Vector3(3.5, 1, 0)))
	var bal: Station = _add_station(load("res://scripts/stations/balloon.gd").new(), Vector3(-19, 0.08, 5), hub, "balloon")
	bal.connect("popped", func(): _reward(bal, Vector3(0, 1, 2.5)))
	var l := Art.label("THE WORKSHOP", 140, Color("#9b7bff"))
	l.position = Vector3(-14, 5, -9)
	add_child(l)


func _decor() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	# round trees on the grass (one multimesh for trunks, one for crowns)
	var trunk := Art.merge([[Art.cylinder(0.22, 0.3, 2.0, 8), Transform3D(Basis(), Vector3(0, 1.0, 0))]])
	var crown := Art.merge([[Art.sphere(1.3, 8), Transform3D(Basis(), Vector3(0, 2.8, 0))],
			[Art.sphere(0.9, 8), Transform3D(Basis(), Vector3(0.7, 3.5, 0.2))],
			[Art.sphere(0.8, 8), Transform3D(Basis(), Vector3(-0.6, 3.4, -0.3))]])
	var spots: Array[Transform3D] = []
	var tries := 0
	while spots.size() < 30 and tries < 3000:
		tries += 1
		var p := Vector3(rng.randf_range(-29, 29), 0, rng.randf_range(-33, 25))
		if Vector2(p.x, p.z + 4).length() > 28.0 or not _clear(p):
			continue
		var ok := true
		for s in spots:
			if s.origin.distance_to(p) < 3.5:
				ok = false
				break
		if not ok:
			continue
		var k := rng.randf_range(0.8, 1.3)
		spots.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * k), p))
		_body(_cyl_shape(0.35 * k, 3.0), p + Vector3(0, 1.5, 0), "wood")
	_multimesh(trunk, Art.toon(Color("#8a5a2e")), spots).set_meta("bake", spots)
	_multimesh(crown, Art.toon(Color("#4fae5c"), true), spots).set_meta("bake", spots)
	# palms on the beach
	for i in 9:
		var a := lerpf(0.35, PI - 0.35, i / 8.0) + rng.randf_range(-0.1, 0.1)
		var p := Vector3(cos(a) * 38.5, 0, sin(a) * 38.5)
		if not _clear(p):
			continue
		_palm(p, rng)
	# flowers: tiny coloured dots in the grass
	var flower := Art.merge([[Art.sphere(0.12, 4), Transform3D(Basis(), Vector3(0, 0.12, 0))]])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = flower
	mm.instance_count = 260
	var cols := [Color("#ff7a9a"), Color("#ffd166"), Color("#ffffff"), Color("#9b7bff")]
	for i in mm.instance_count:
		var p := Vector3(rng.randf_range(-28, 28), 0, rng.randf_range(-32, 24))
		if Vector2(p.x, p.z + 4).length() > 28.5 or not _clear(p):
			p = Vector3(0, -10, 0)
		mm.set_instance_transform(i, Transform3D(Basis(), p))
		mm.set_instance_color(i, cols[i % cols.size()])
	var fm := StandardMaterial3D.new()
	fm.vertex_color_use_as_albedo = true
	fm.roughness = 0.6
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = fm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# tufts of grass: three thin blades, thousands of them in one draw call
	var blade := Art.cylinder(0.0, 0.035, 0.32, 4)
	var tuft := Art.merge([[blade, Transform3D(Basis(Vector3.FORWARD, 0.25), Vector3(0.04, 0.15, 0))],
			[blade, Transform3D(Basis(Vector3.FORWARD, -0.3), Vector3(-0.05, 0.14, 0.02))],
			[blade, Transform3D(Basis(Vector3.RIGHT, 0.3), Vector3(0, 0.16, -0.04))]])
	var tm := MultiMesh.new()
	tm.transform_format = MultiMesh.TRANSFORM_3D
	tm.use_colors = true
	tm.mesh = tuft
	tm.instance_count = 2400
	for i in tm.instance_count:
		var p := Vector3(rng.randf_range(-29, 29), 0, rng.randf_range(-33, 25))
		if Vector2(p.x, p.z + 4).length() > 29.5 or Vector2(p.x, p.z + 4).length() < 9.6 \
				or (p.x > 13.0 and absf(p.z) < 2.6) or (p.x < -13.0 and p.x > -30.5 and absf(p.z) < 9.0):
			p = Vector3(0, -10, 0)
		var k := rng.randf_range(0.7, 1.4)
		tm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(k, k * rng.randf_range(0.8, 1.3), k)), p))
		tm.set_instance_color(i, Color("#4fa352").lerp(Color("#86c45f"), rng.randf()))
	var tmi := MultiMeshInstance3D.new()
	tmi.multimesh = tm
	tmi.material_override = fm
	tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tmi)
	# clouds
	_clouds = Node3D.new()
	_clouds.set_meta("dynamic", true)
	add_child(_clouds)
	var puff := Art.merge([[Art.sphere(3, 8), Transform3D()], [Art.sphere(2.2, 8), Transform3D(Basis(), Vector3(3, -0.6, 0.5))],
			[Art.sphere(2.4, 8), Transform3D(Basis(), Vector3(-3, -0.5, -0.4))]])
	var ct: Array[Transform3D] = []
	for i in 10:
		var a := TAU * i / 10.0 + rng.randf_range(-0.2, 0.2)
		var r := rng.randf_range(55, 90)
		ct.append(Transform3D(Basis().scaled(Vector3(1.4, 0.7, 1.0) * rng.randf_range(0.8, 1.5)), Vector3(cos(a) * r, rng.randf_range(22, 34), sin(a) * r)))
	var cm := Art.plastic(Color("#ffffff"), 1.0, 0.45)
	_multimesh(puff, cm, ct, _clouds, false)


func _clear(p: Vector3) -> bool:
	# keep decoration off the plaza, the road, the stations and the spawn
	if Vector2(p.x, p.z + 4).length() < 11.0:
		return false
	if absf(p.x) < 9.0 and p.z > -2.0 and p.z < 18.0: # spawn and the first camera view
		return false
	if absf(p.z) < 5.5 or absf(p.x) < 5.5: # paths from the plaza out to each zone
		return false
	if p.x > 12.0 and absf(p.z) < 4.0:
		return false
	if p.x < -12.0 and p.x > -31.0 and absf(p.z) < 10.0:
		return false
	if Vector2(p.x, p.z + 26).length() < 8.0 or Vector2(p.x, p.z + 17).length() < 4.0:
		return false
	if p.x > 4 and p.x < 10 and p.z < -15 and p.z > -27:
		return false
	for c in CRATES:
		if (c[0] as Vector3).distance_to(p) < 2.0:
			return false
	for g in GEARS:
		var gp: Vector3 = GEARS[g]
		if Vector2(gp.x - p.x, gp.z - p.z).length() < 2.0:
			return false
	if p.z > 26 and p.x > -12 and p.x < 18:
		return false
	return true


func _multimesh(m: Mesh, mat: Material, xforms: Array[Transform3D], parent: Node = self, shadows := true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = m
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _palm(p: Vector3, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.position = p
	root.rotation.y = rng.randf() * TAU
	add_child(root)
	var lean := rng.randf_range(0.1, 0.25)
	var top := Vector3.ZERO
	for i in 6:
		var seg := Art.mesh(Art.cylinder(0.2 - i * 0.015, 0.24 - i * 0.015, 0.9, 8), Art.toon(Color("#b58a5a") if i % 2 == 0 else Color("#9c7448")), top + Vector3(0, 0.45, 0))
		seg.rotation.z = -lean * i * 0.4
		root.add_child(seg)
		top += Vector3(sin(lean * i * 0.4) * 0.9, cos(lean * i * 0.4) * 0.9, 0)
	for i in 6:
		var leaf := Node3D.new()
		leaf.position = top
		leaf.rotation = Vector3(0, TAU * i / 6.0, 0)
		root.add_child(leaf)
		var blade := Art.mesh(Art.box(Vector3(0.5, 0.06, 2.0)), Art.toon(Color("#3f9e55"), true), Vector3(0, -0.3, 1.0))
		blade.rotation.x = 0.35
		leaf.add_child(blade)
	_body(_cyl_shape(0.3, 5), p + Vector3(0, 2.5, 0), "wood")


# ---------------------------------------------------------------- gears and crates


func _spawn_gear(id: String, at: Vector3, pop := false) -> void:
	if id == "" or id in _collected:
		return
	var g := Gear.new()
	g.id = id
	g.position = at
	add_child(g)
	g.collected.connect(_on_gear)
	if pop:
		g.pop_out()


func _on_gear(g: Gear) -> void:
	if g.id in _collected:
		return
	_collected.append(g.id)
	_cfg.set_value("progress", "gears", _collected)
	_save()
	hud.gears(_collected.size(), _total, true)
	if _collected.size() == _total:
		hud.banner("Every gear found!")
		Sfx.play("fanfare", 0.0)
		Pad.notify("Godot's Playground: you found every gear!")


func _on_punch(at: Vector3, dir: Vector3) -> void:
	Pad.rumble(0.2, 0.2, 0.06)
	for c in _crates:
		if is_instance_valid(c) and c.global_position.distance_to(at - Vector3(0, 0.15, 0)) < 1.4:
			c.hit(dir)
			Sfx.play_var("tps/hit", -6.0)
			Fx.sparks(self, at, -dir + Vector3.UP * 0.6)


func _on_crate(c: Crate) -> void:
	_crates.erase(c)
	Fx.dust(self, c.global_position + Vector3.UP * 0.5, Color("#d9c2a0"), 12, 1.1, 2.0)
	Fx.ring(self, c.global_position, Color("#ffd9a0"), 2.6)
	Sfx.play_var("tps/explode", -14.0)
	if c.gear_id != "":
		_spawn_gear(c.gear_id, c.global_position + Vector3(0, 1, 0), true)


func _save() -> void:
	_cfg.save(SAVE)


# ---------------------------------------------------------------- flow


func _start() -> void:
	if playing:
		return
	playing = true
	Sfx.play("ui_open", -4.0)
	hud.hide_title()
	var tw := hud.fade(1.0, 0.35)
	tw.tween_callback(func():
		cam.orbit = false
		cam.yaw = 0.0
		robot.frozen = false
		_zone = ""
		hud.fade(0.0, 0.5))
	tw.tween_interval(0.6)
	tw.tween_callback(func():
		if _collected.is_empty():
			hud.banner("Find all the gears!"))


func _toggle_pause() -> void:
	if not playing:
		return
	var on := not get_tree().paused
	get_tree().paused = on
	hud.paused(on)
	Sfx.play("ui_open" if on else "ui_close", -6.0)


const QUALITY_NAMES := ["Fast", "Shadows", "Sharp shadows"]


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("quality"):
		set_quality((quality + 1) % 3)
		_cfg.set_value("settings", "quality", quality)
		_save()
		hud.banner("Graphics: " + QUALITY_NAMES[quality], Color.WHITE)
	hud.stats(Engine.get_frames_per_second(), QUALITY_NAMES[quality])
	if not playing:
		if Input.is_action_just_pressed("jump"):
			_start()
		return
	# statue pupils follow the robot
	for e in _statue_eyes:
		var to := (robot.global_position + Vector3.UP - e.global_position).normalized()
		var local: Vector3 = (e.get_parent() as Node3D).global_transform.basis.inverse() * to
		e.rotation = Vector3(-asin(clampf(local.y, -0.6, 0.6)) * 0.5, atan2(local.x, local.z) * 0.4, 0)
	_clouds.rotation.y += delta * 0.004
	var z := _zone_of(robot.global_position)
	if z != _zone:
		_zone = z
		hud.zone(ZONES[z][0])
		if not _active or not _active.in_use:
			Pad.light(ZONES[z][1])
	_stations_tick(delta)


func _stations_tick(delta: float) -> void:
	if _active and _active.in_use:
		if Input.is_action_just_pressed("back"):
			_active.leave()
		_active.tick(delta)
		_refresh()
		return
	var best: Station = null
	var best_d := INF
	for s in _stations:
		var d := s.global_position.distance_to(robot.global_position)
		if d < best_d and s.is_near(robot.global_position):
			best = s
			best_d = d
	if best != _active:
		if _active:
			_active.exit()
		_active = best
		if _active:
			_active.enter()
	if _active:
		_active.tick(delta)
		if _active.usable and Input.is_action_just_pressed("use") and robot.is_on_floor():
			_active.use()
	_refresh()


func refresh_prompt() -> void:
	_prompt_cache = [null]
	_refresh()


func _refresh() -> void:
	var p: Array = _active.prompt() if _active else []
	if p != _prompt_cache:
		_prompt_cache = p
		hud.prompt(p)

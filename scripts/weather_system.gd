class_name XianxiaWeatherSystem
extends Node3D

# Dynamic HD-2D Four-Season Weather Controller (Clear / Jiangnan Rain / Summit Snow / Auto Cycle)
# - Drives RenderingServer global shader params (weather_rain / weather_snow) smoothly
# - Modulates sky, directional sunlight, shadow softness, bounce fill, atmospheric haze & AgX exposure
# - Manages lightweight GPU-driven 16-bit pixel rain streaks, ground splashes & drifting snowflakes
#   centered around the active camera/player footprint (0 shadow cost, 0 CPU particle updates)

enum WeatherMode {
	CLEAR = 0,
	RAIN = 1,
	SNOW = 2,
	AUTO = 3,
}

const MODE_NAMES := ["晴朗", "烟雨", "飞雪", "自动流转"]
const AUTO_SEQUENCE := [
	{"rain": 0.0,  "snow": 0.0,  "hold": 70.0},
	{"rain": 0.92, "snow": 0.0,  "hold": 65.0},
	{"rain": 0.0,  "snow": 0.0,  "hold": 55.0},
	{"rain": 0.0,  "snow": 0.86, "hold": 65.0},
]

var mode: int = WeatherMode.CLEAR
var current_rain: float = 0.0
var current_snow: float = 0.0
var target_rain: float = 0.0
var target_snow: float = 0.0
var transition_speed: float = 0.42

var _auto_idx: int = 0
var _auto_timer: float = 0.0

var _env: Environment
var _sky_mat: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _bounce: DirectionalLight3D
var _follow_target: Node3D

var _rain_particles: GPUParticles3D
var _splash_particles: GPUParticles3D
var _snow_particles: GPUParticles3D

# Captured Clear-Daylight Baselines (guarantees exact 0-drift restoration when rain=0 & snow=0!)
var _base_sky_top := Color(0.30, 0.46, 0.62)
var _base_sky_hor := Color(0.86, 0.86, 0.82)
var _base_gnd_hor := Color(0.40, 0.44, 0.42)
var _base_amb_energy := 0.42
var _base_exposure := 1.04
var _base_contrast := 1.12
var _base_saturation := 0.96
var _base_bloom := 0.14
var _base_fog_col := Color("#b8d2d4")
var _base_fog_energy := 0.72
var _base_fog_density := 0.00055
var _base_fog_sky := 0.22
var _base_sun_col := Color("#fff6e6")
var _base_sun_energy := 2.65
var _base_sun_blur := 1.25
var _base_bounce_col := Color("#9eb2c4")
var _base_bounce_energy := 0.34

func setup(world_env: WorldEnvironment, sun_light: DirectionalLight3D, bounce_light: DirectionalLight3D, follow_node: Node3D) -> void:
	name = "XianxiaWeatherSystem"
	_sun = sun_light
	_bounce = bounce_light
	_follow_target = follow_node
	if world_env != null and world_env.environment != null:
		_env = world_env.environment
		if _env.sky != null and _env.sky.sky_material is ProceduralSkyMaterial:
			_sky_mat = _env.sky.sky_material as ProceduralSkyMaterial
			_base_sky_top = _sky_mat.sky_top_color
			_base_sky_hor = _sky_mat.sky_horizon_color
			_base_gnd_hor = _sky_mat.ground_horizon_color
		_base_amb_energy = _env.ambient_light_energy
		_base_exposure = _env.tonemap_exposure
		_base_contrast = _env.adjustment_contrast
		_base_saturation = _env.adjustment_saturation
		_base_bloom = _env.glow_bloom
		_base_fog_col = _env.fog_light_color
		_base_fog_energy = _env.fog_light_energy
		_base_fog_density = _env.fog_density
		_base_fog_sky = _env.fog_sky_affect
	if _sun != null:
		_base_sun_col = _sun.light_color
		_base_sun_energy = _sun.light_energy
		_base_sun_blur = _sun.shadow_blur
	if _bounce != null:
		_base_bounce_col = _bounce.light_color
		_base_bounce_energy = _bounce.light_energy

	if DisplayServer.get_name() != "headless":
		_build_weather_particles()
	_apply_weather_state(0.0, 0.0)

func set_mode(new_mode: int, immediate := false) -> void:
	mode = clampi(new_mode, 0, WeatherMode.AUTO)
	match mode:
		WeatherMode.CLEAR:
			target_rain = 0.0
			target_snow = 0.0
		WeatherMode.RAIN:
			target_rain = 0.92
			target_snow = 0.0
		WeatherMode.SNOW:
			target_rain = 0.0
			target_snow = 0.86
		WeatherMode.AUTO:
			_auto_idx = 0
			_auto_timer = 0.0
			target_rain = float(AUTO_SEQUENCE[0]["rain"])
			target_snow = float(AUTO_SEQUENCE[0]["snow"])
	if immediate:
		set_weather_immediate(target_rain, target_snow)

func cycle_manual_mode() -> int:
	# Clean V-key toggle cycle: Clear -> Rain -> Snow -> Clear
	var next_m := (mode + 1) % 3
	if mode == WeatherMode.AUTO:
		next_m = WeatherMode.RAIN if (current_rain < 0.3 and current_snow < 0.3) else WeatherMode.CLEAR
	set_mode(next_m, false)
	return next_m

func set_weather_immediate(rain: float, snow: float) -> void:
	current_rain = clampf(rain, 0.0, 1.0)
	current_snow = clampf(snow, 0.0, 1.0)
	target_rain = current_rain
	target_snow = current_snow
	_sync_particle_anchor()
	_apply_weather_state(current_rain, current_snow)
	# Restart particle pre-warming cleanly so verification captures show full steady-state precipitation!
	if _rain_particles != null and current_rain > 0.05:
		_rain_particles.restart()
	if _splash_particles != null and current_rain > 0.05:
		_splash_particles.restart()
	if _snow_particles != null and current_snow > 0.05:
		_snow_particles.restart()

func _process(delta: float) -> void:
	if mode == WeatherMode.AUTO:
		_auto_timer += delta
		var cur_stage: Dictionary = AUTO_SEQUENCE[_auto_idx]
		if _auto_timer >= float(cur_stage["hold"]):
			_auto_timer = 0.0
			_auto_idx = (_auto_idx + 1) % AUTO_SEQUENCE.size()
			var nxt: Dictionary = AUTO_SEQUENCE[_auto_idx]
			target_rain = float(nxt["rain"])
			target_snow = float(nxt["snow"])

	var step_rate := transition_speed * delta
	var prev_r := current_rain
	var prev_s := current_snow
	current_rain = move_toward(current_rain, target_rain, step_rate)
	current_snow = move_toward(current_snow, target_snow, step_rate)

	if absf(current_rain - prev_r) > 0.0001 or absf(current_snow - prev_s) > 0.0001:
		_apply_weather_state(current_rain, current_snow)

	if current_rain > 0.02 or current_snow > 0.02:
		_sync_particle_anchor()

func _sync_particle_anchor() -> void:
	var anchor := Vector3.ZERO
	if _follow_target != null and is_instance_valid(_follow_target):
		if _follow_target is CultivatorPlayer:
			var cp := _follow_target as CultivatorPlayer
			if cp.camera_pivot != null and is_instance_valid(cp.camera_pivot):
				anchor = cp.camera_pivot.global_position
			else:
				anchor = cp.global_position
		else:
			anchor = _follow_target.global_position
	if _rain_particles != null:
		_rain_particles.global_position = anchor + Vector3(1.5, 13.0, 0.0)
	if _splash_particles != null:
		_splash_particles.global_position = anchor + Vector3(0.0, 0.06, 0.0)
	if _snow_particles != null:
		# Tall mid-air snow volume spanning from ground to canopy tops so gentle flakes fill the entire frame!
		_snow_particles.global_position = anchor + Vector3(1.0, 8.5, 0.0)

func _apply_weather_state(rain: float, snow: float) -> void:
	RenderingServer.global_shader_parameter_set("weather_rain", rain)
	RenderingServer.global_shader_parameter_set("weather_snow", snow)

	# Compute normalized weather blend weights
	var clear_w := clampf(1.0 - rain - snow, 0.0, 1.0)
	var total_w := maxf(0.0001, clear_w + rain + snow)
	var wc := clear_w / total_w
	var wr := rain / total_w
	var ws := snow / total_w

	if _sky_mat != null:
		_sky_mat.sky_top_color = _base_sky_top * wc + Color(0.22, 0.29, 0.34) * wr + Color(0.36, 0.48, 0.59) * ws
		_sky_mat.sky_horizon_color = _base_sky_hor * wc + Color(0.50, 0.58, 0.62) * wr + Color(0.81, 0.86, 0.90) * ws
		_sky_mat.ground_horizon_color = _base_gnd_hor * wc + Color(0.27, 0.32, 0.34) * wr + Color(0.68, 0.74, 0.79) * ws

	if _env != null:
		_env.ambient_light_energy = _base_amb_energy * wc + 0.56 * wr + 0.52 * ws
		_env.tonemap_exposure = _base_exposure * wc + 0.99 * wr + 0.96 * ws
		_env.adjustment_contrast = _base_contrast * wc + 1.08 * wr + 1.08 * ws
		_env.adjustment_saturation = _base_saturation * wc + 0.90 * wr + 0.95 * ws
		_env.glow_bloom = _base_bloom * wc + 0.19 * wr + 0.15 * ws
		_env.fog_light_color = _base_fog_col * wc + Color("#8ca4ae") * wr + Color("#c7d8e4") * ws
		_env.fog_light_energy = _base_fog_energy * wc + 0.64 * wr + 0.78 * ws
		_env.fog_density = _base_fog_density * wc + 0.0034 * wr + 0.0019 * ws
		_env.fog_sky_affect = _base_fog_sky * wc + 0.42 * wr + 0.34 * ws

	if _sun != null:
		_sun.light_color = _base_sun_col * wc + Color("#bed0dc") * wr + Color("#e6f0f9") * ws
		_sun.light_energy = _base_sun_energy * wc + 1.38 * wr + 1.94 * ws
		_sun.shadow_blur = _base_sun_blur * wc + 2.35 * wr + 1.65 * ws

	if _bounce != null:
		_bounce.light_color = _base_bounce_col * wc + Color("#7f9db2") * wr + Color("#9ec1de") * ws
		_bounce.light_energy = _base_bounce_energy * wc + 0.58 * wr + 0.54 * ws

	if _rain_particles != null:
		var rain_on := rain > 0.02
		_rain_particles.visible = rain_on
		_rain_particles.emitting = rain_on
		_rain_particles.amount_ratio = clampf(rain, 0.04, 1.0) if rain_on else 0.0
	if _splash_particles != null:
		var splash_on := rain > 0.08
		_splash_particles.visible = splash_on
		_splash_particles.emitting = splash_on
		_splash_particles.amount_ratio = clampf(rain, 0.04, 1.0) if splash_on else 0.0
	if _snow_particles != null:
		var snow_on := snow > 0.02
		_snow_particles.visible = snow_on
		_snow_particles.emitting = snow_on
		_snow_particles.amount_ratio = clampf(snow, 0.04, 1.0) if snow_on else 0.0

func _build_weather_particles() -> void:
	var p_shader := load("res://shaders/pixel_weather_particle.gdshader") as Shader
	if p_shader == null:
		return

	# 1. Slanted 16-bit Pixel Rain Streaks (delicate Jiangnan misty rain)
	_rain_particles = GPUParticles3D.new()
	_rain_particles.name = "PixelRainParticles"
	_rain_particles.amount = 780
	_rain_particles.lifetime = 0.92
	_rain_particles.preprocess = 0.92
	_rain_particles.emitting = false
	_rain_particles.visible = false
	_rain_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain_particles.visibility_aabb = AABB(Vector3(-26, -24, -26), Vector3(52, 30, 52))

	var rain_pm := ParticleProcessMaterial.new()
	rain_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	rain_pm.emission_box_extents = Vector3(21.0, 4.5, 19.0)
	rain_pm.direction = Vector3(-0.14, -1.0, 0.05)
	rain_pm.spread = 2.0
	rain_pm.initial_velocity_min = 21.0
	rain_pm.initial_velocity_max = 26.0
	rain_pm.gravity = Vector3(-1.4, -8.0, 0.4)
	rain_pm.scale_min = 0.85
	rain_pm.scale_max = 1.18
	var rain_ramp := GradientTexture1D.new()
	var rg := Gradient.new()
	rg.offsets = PackedFloat32Array([0.0, 0.14, 0.82, 1.0])
	rg.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.0)])
	rain_ramp.gradient = rg
	rain_pm.color_ramp = rain_ramp
	_rain_particles.process_material = rain_pm

	var rain_mesh := QuadMesh.new()
	rain_mesh.size = Vector2(0.022, 0.68)
	var rain_mat := ShaderMaterial.new()
	rain_mat.shader = p_shader
	rain_mat.set_shader_parameter("particle_mode", 0)
	rain_mat.set_shader_parameter("tint", Color(0.84, 0.93, 0.98, 0.54))
	rain_mat.set_shader_parameter("wind_lean", -0.14)
	rain_mesh.material = rain_mat
	_rain_particles.draw_pass_1 = rain_mesh
	add_child(_rain_particles)

	# 2. Delicate Pixel Ground Raindrop Splashes around player
	_splash_particles = GPUParticles3D.new()
	_splash_particles.name = "PixelRainSplashes"
	_splash_particles.amount = 130
	_splash_particles.lifetime = 0.30
	_splash_particles.preprocess = 0.30
	_splash_particles.emitting = false
	_splash_particles.visible = false
	_splash_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_splash_particles.visibility_aabb = AABB(Vector3(-18, -3, -18), Vector3(36, 6, 36))

	var spl_pm := ParticleProcessMaterial.new()
	spl_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	spl_pm.emission_box_extents = Vector3(11.0, 0.12, 10.0)
	spl_pm.gravity = Vector3.ZERO
	spl_pm.initial_velocity_min = 0.0
	spl_pm.initial_velocity_max = 0.0
	spl_pm.scale_min = 0.75
	spl_pm.scale_max = 1.25
	var spl_ramp := GradientTexture1D.new()
	var sg := Gradient.new()
	sg.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	sg.colors = PackedColorArray([Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.0)])
	spl_ramp.gradient = sg
	spl_pm.color_ramp = spl_ramp
	_splash_particles.process_material = spl_pm

	var spl_mesh := QuadMesh.new()
	spl_mesh.size = Vector2(0.24, 0.24)
	var spl_mat := ShaderMaterial.new()
	spl_mat.shader = p_shader
	spl_mat.set_shader_parameter("particle_mode", 2)
	spl_mat.set_shader_parameter("tint", Color(0.84, 0.94, 0.98, 0.44))
	spl_mesh.material = spl_mat
	_splash_particles.draw_pass_1 = spl_mesh
	add_child(_splash_particles)

	# 3. Gentle 16-bit Pixel Drifting Snowflakes (full-height volume so snow gracefully fills ground & sky!)
	_snow_particles = GPUParticles3D.new()
	_snow_particles.name = "PixelSnowParticles"
	_snow_particles.amount = 640
	_snow_particles.lifetime = 4.6
	_snow_particles.preprocess = 4.6
	_snow_particles.emitting = false
	_snow_particles.visible = false
	_snow_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_snow_particles.visibility_aabb = AABB(Vector3(-28, -20, -28), Vector3(56, 32, 56))

	var snow_pm := ParticleProcessMaterial.new()
	snow_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	snow_pm.emission_box_extents = Vector3(22.0, 9.0, 20.0)
	snow_pm.direction = Vector3(-0.28, -1.0, 0.14)
	snow_pm.spread = 16.0
	snow_pm.initial_velocity_min = 1.8
	snow_pm.initial_velocity_max = 2.9
	snow_pm.gravity = Vector3(-0.42, -0.65, 0.20)
	snow_pm.turbulence_enabled = true
	snow_pm.turbulence_noise_strength = 1.25
	snow_pm.turbulence_noise_scale = 3.2
	snow_pm.scale_min = 0.78
	snow_pm.scale_max = 1.38
	var snow_ramp := GradientTexture1D.new()
	var ng := Gradient.new()
	ng.offsets = PackedFloat32Array([0.0, 0.12, 0.84, 1.0])
	ng.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.96), Color(1, 1, 1, 0.88), Color(1, 1, 1, 0.0)])
	snow_ramp.gradient = ng
	snow_pm.color_ramp = snow_ramp
	_snow_particles.process_material = snow_pm

	var snow_mesh := QuadMesh.new()
	snow_mesh.size = Vector2(0.135, 0.135)
	var snow_mat := ShaderMaterial.new()
	snow_mat.shader = p_shader
	snow_mat.set_shader_parameter("particle_mode", 1)
	snow_mat.set_shader_parameter("tint", Color(0.95, 0.98, 1.0, 0.92))
	snow_mesh.material = snow_mat
	_snow_particles.draw_pass_1 = snow_mesh
	add_child(_snow_particles)

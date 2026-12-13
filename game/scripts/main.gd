extends Node3D
## Sets up the world: sky, city, player, vehicles, traffic, cows and HUD.

@export_file("*.json") var map_file := "res://data/dwarka_sec19.json"
@export var traffic_count := 14
@export var cow_count := 8

var city: CityBuilder
var player: Player
var rig: CameraRig
var vehicles: Array[Vehicle] = []
var current_vehicle: Vehicle = null

var _hint: Label
var _speed: Label
var _area: Label
var _autodrive := false


func _ready() -> void:
	randomize()
	_setup_input()
	_setup_environment()

	city = CityBuilder.new()
	add_child(city)
	if not city.load_map(map_file):
		return

	# Start on the road closest to the map's origin (the chosen spawn point).
	# Prefer a proper street over a narrow service lane hugging a wall.
	var start := city.nearest_road_point(Vector3.ZERO, ["residential", "tertiary", "secondary", "living_street", "unclassified"])
	var start_pos: Vector3 = start.point
	var road_dir: Vector3 = start.dir
	var side := Vector3.UP.cross(road_dir)  # left of the road direction

	player = Player.new()
	add_child(player)
	player.global_position = start_pos + Vector3.UP * 0.5

	# Parked in the left lane just ahead of and behind you, ready to drive.
	var lane: float = start.get("width", 6.0) * 0.25
	var auto := _spawn_vehicle("auto", start_pos + road_dir * 6.0 + side * lane, road_dir)
	_spawn_vehicle("car", start_pos - road_dir * 8.0 + side * lane, road_dir)

	_spawn_traffic()
	_spawn_cows(start_pos)

	rig = CameraRig.new()
	add_child(rig)
	rig.global_position = player.global_position
	rig.yaw = atan2(-road_dir.x, -road_dir.z)
	rig.set_target(player, 5.0)

	_build_hud()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_apply_test_flags(auto)


## Flags for automated checks and screenshots, passed after `--`:
##   godot --path game -- --autodrive     get in the auto and drive off
##   godot --path game -- --overview      camera high above the map
func _apply_test_flags(auto: Vehicle) -> void:
	var args := OS.get_cmdline_user_args()
	if "--autodrive" in args:
		player.global_position = auto.global_position + Vector3.UP
		_enter_vehicle(auto)
		Input.action_press("move_forward")
		_autodrive = true
	if "--overview" in args:
		rig.pitch = -0.9
		rig.set_target(player, 260.0)


func _process(_delta: float) -> void:
	if player == null:
		return
	player.camera_yaw = rig.yaw
	if _autodrive and Engine.get_process_frames() % 30 == 0:
		var v := current_vehicle
		var moving := 0
		for other in vehicles:
			if other != v and other.speed_kmh() > 3:
				moving += 1
		print("autodrive t=%.1f pos=%s speed=%d km/h on_floor=%s traffic_moving=%d/%d" % [
			Time.get_ticks_msec() / 1000.0, v.global_position.snapped(Vector3.ONE * 0.1), v.speed_kmh(),
			v.is_on_floor(), moving, vehicles.size() - 2])
	if current_vehicle:
		_speed.text = "%d km/h" % current_vehicle.speed_kmh()
		_hint.text = "E: get out   H: horn   Space: brake" if current_vehicle.speed_kmh() < 10 else ""
	else:
		_speed.text = ""
		var v := _nearest_vehicle(3.5)
		_hint.text = ("E: get in the " + v.display_name) if v else ""


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact"):
		if current_vehicle:
			_exit_vehicle()
		else:
			var v := _nearest_vehicle(3.5)
			if v:
				_enter_vehicle(v)
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ------------------------------------------------------------ vehicles

func _spawn_vehicle(kind: String, pos: Vector3, facing: Vector3) -> Vehicle:
	var v := Vehicle.new()
	v.kind = kind
	add_child(v)
	v.global_position = pos + Vector3.UP * 0.3
	v.look_at(v.global_position + facing, Vector3.UP)
	vehicles.append(v)
	return v


func _spawn_traffic() -> void:
	var candidates := []
	for road in city.drivable_roads:
		if road.type in ["residential", "tertiary", "secondary", "living_street"]:
			var line: PackedVector3Array = road.line
			if line.size() >= 2 and line[0].length() < 800.0 and _length(line) > 60.0:
				candidates.append(road)
	candidates.shuffle()
	for i in min(traffic_count, candidates.size()):
		var road: Dictionary = candidates[i]
		var line: PackedVector3Array = road.line
		var dir := (line[1] - line[0]).normalized()
		var lane: Vector3 = Vector3.UP.cross(dir) * road.width * 0.25
		var v := _spawn_vehicle("auto" if randf() < 0.5 else "car", line[0] + lane, dir)
		v.path = line
		v.path_width = road.width


func _length(line: PackedVector3Array) -> float:
	var total := 0.0
	for i in range(line.size() - 1):
		total += line[i].distance_to(line[i + 1])
	return total


func _nearest_vehicle(max_dist: float) -> Vehicle:
	var best: Vehicle = null
	var best_d := max_dist
	for v in vehicles:
		var d := v.global_position.distance_to(player.global_position)
		if d < best_d:
			best = v
			best_d = d
	return best


func _enter_vehicle(v: Vehicle) -> void:
	current_vehicle = v
	v.driven = true
	v.path = PackedVector3Array()  # it's yours now, no more autopilot
	player.visible = false
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.get_child(0).set_deferred("disabled", true)
	rig.set_target(v, 8.0)


func _exit_vehicle() -> void:
	var v := current_vehicle
	if v.speed_kmh() >= 10:
		return
	v.driven = false
	v.speed = 0.0
	current_vehicle = null
	# Step out on the left side.
	player.global_position = v.global_position + v.global_transform.basis.x * -1.8 + Vector3.UP * 0.3
	player.visible = true
	player.process_mode = Node.PROCESS_MODE_INHERIT
	player.get_child(0).set_deferred("disabled", false)
	rig.set_target(player, 5.0)


# ------------------------------------------------------------ world

func _spawn_cows(near: Vector3) -> void:
	for i in cow_count:
		var guess := near + Vector3(randf_range(-150, 150), 0, randf_range(-150, 150))
		var spot: Vector3 = city.nearest_road_point(guess).point
		var cow := Cow.new()
		add_child(cow)
		cow.global_position = spot + Vector3(randf_range(-2, 2), 0.3, randf_range(-2, 2))


func _setup_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.45, 0.6, 0.8)
	sky_mat.sky_horizon_color = Color(0.85, 0.8, 0.7)  # a bit of Delhi haze
	sky_mat.ground_horizon_color = Color(0.75, 0.7, 0.6)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.85
	env.fog_enabled = true
	env.fog_light_color = Color(0.8, 0.75, 0.65)
	env.fog_density = 0.0007
	env.ssao_enabled = true
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 0.9
	sun.light_color = Color(1.0, 0.95, 0.85)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 250.0
	add_child(sun)


func _setup_input() -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"interact": [KEY_E, KEY_F], "horn": [KEY_H], "brake": [KEY_SPACE],
		"jump": [KEY_SPACE], "sprint": [KEY_SHIFT],
	}
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for k in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var help := Label.new()
	help.text = "WASD move · Mouse look · Shift run · Space jump/brake · E get in/out · H horn · Esc free mouse"
	help.position = Vector2(16, 12)
	help.add_theme_font_size_override("font_size", 15)
	help.add_theme_color_override("font_outline_color", Color.BLACK)
	help.add_theme_constant_override("outline_size", 5)
	layer.add_child(help)

	_area = Label.new()
	_area.text = city.data.get("name", "") + "\n" + city.data.get("attribution", "")
	_area.position = Vector2(16, 36)
	_area.add_theme_font_size_override("font_size", 13)
	_area.add_theme_color_override("font_outline_color", Color.BLACK)
	_area.add_theme_constant_override("outline_size", 4)
	layer.add_child(_area)

	_hint = Label.new()
	_hint.anchor_left = 0.5
	_hint.anchor_right = 0.5
	_hint.anchor_top = 1.0
	_hint.anchor_bottom = 1.0
	_hint.offset_left = -300
	_hint.offset_right = 300
	_hint.offset_top = -70
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 22)
	_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_hint.add_theme_constant_override("outline_size", 6)
	layer.add_child(_hint)

	_speed = Label.new()
	_speed.anchor_left = 1.0
	_speed.anchor_right = 1.0
	_speed.offset_left = -180
	_speed.offset_top = 12
	_speed.add_theme_font_size_override("font_size", 30)
	_speed.add_theme_color_override("font_outline_color", Color.BLACK)
	_speed.add_theme_constant_override("outline_size", 6)
	layer.add_child(_speed)

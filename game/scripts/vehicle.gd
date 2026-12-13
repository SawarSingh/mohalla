class_name Vehicle
extends CharacterBody3D
## A drivable vehicle with simple arcade handling.
## The model is built from basic shapes for now; contributors can swap in real
## 3D models later (see CONTRIBUTING.md).

@export var kind := "auto"  # "auto" (auto-rickshaw) or "car"

var display_name := "auto-rickshaw"
var max_speed := 14.0       # m/s (auto ~50 km/h)
var acceleration := 6.0
var turn_rate := 1.6        # radians/s at full steering
var driven := false
var speed := 0.0            # forward speed, m/s
var horn: AudioStreamPlayer3D
var _horn_playback: AudioStreamGeneratorPlayback
var _horn_time := 0.0
var _horn_phase := 0.0

## Autopilot: when nobody is driving, follow this road polyline on the left
## side (India drives on the left), turning round at the ends.
var path := PackedVector3Array()
var path_width := 6.0
var _path_i := 1
var _path_step := 1

const GRAVITY := 20.0


func _ready() -> void:
	add_to_group("traffic_obstacle")
	match kind:
		"car":
			display_name = "car"
			max_speed = 22.0
			acceleration = 8.0
			turn_rate = 1.3
			_build_car()
		_:
			_build_auto()
	_setup_horn()


func _physics_process(delta: float) -> void:
	var throttle := 0.0
	var steer := 0.0
	if not driven and path.size() > 1:
		var ai := _autopilot()
		throttle = ai.x
		steer = ai.y
	if driven:
		throttle = Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
		steer = Input.get_action_strength("move_left") - Input.get_action_strength("move_right")
		if Input.is_action_just_pressed("horn"):
			_horn_time = 0.45

	if Input.is_action_pressed("brake") and driven:
		speed = move_toward(speed, 0.0, 18.0 * delta)
	elif throttle != 0.0:
		var limit: float = max_speed if throttle > 0.0 else max_speed * 0.35
		speed = move_toward(speed, throttle * limit, acceleration * delta)
	else:
		speed = move_toward(speed, 0.0, 3.0 * delta)  # rolling resistance

	# Steering only works when moving, and flips when reversing, like a real car.
	var grip: float = clamp(abs(speed) / 4.0, 0.0, 1.0)
	rotate_y(steer * turn_rate * grip * sign(speed) * delta)

	var forward := -global_transform.basis.z
	velocity.x = forward.x * speed
	velocity.z = forward.z * speed
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()

	# Hitting a wall or another vehicle kills most of the speed.
	for i in get_slide_collision_count():
		var n := get_slide_collision(i).get_normal()
		if abs(n.y) < 0.5 and forward.dot(n) * sign(speed) < -0.5:
			speed *= 0.3

	_process_horn(delta)


func _autopilot() -> Vector2:
	var prev := path[_path_i - _path_step]
	var target := path[_path_i]
	var dir := (target - prev).normalized()
	var lane := Vector3.UP.cross(dir) * path_width * 0.25
	var aim := target + lane
	aim.y = global_position.y
	if global_position.distance_to(aim) < 5.0:
		_path_i += _path_step
		if _path_i < 0 or _path_i >= path.size():
			_path_step = -_path_step
			_path_i += _path_step * 2
			_path_i = clampi(_path_i, 0, path.size() - 1)
	var forward := -global_transform.basis.z
	var to_aim := aim - global_position
	to_aim.y = 0
	var steer: float = clamp(forward.signed_angle_to(to_aim, Vector3.UP) * 2.0, -1.0, 1.0)
	var throttle := 0.55
	if abs(steer) > 0.6:
		throttle = 0.3  # slow down for corners
	# Stop for people, cows and other vehicles ahead.
	for other in get_tree().get_nodes_in_group("traffic_obstacle"):
		if other == self or not other.visible:
			continue
		var off: Vector3 = other.global_position - global_position
		off.y = 0
		var d := off.length()
		if d < 11.0 and d > 0.1 and forward.dot(off / d) > 0.82:
			throttle = 0.0
			if d < 7.0:
				return Vector2(-1.0 if speed > 0.5 else 0.0, steer)
	return Vector2(throttle, steer)


func speed_kmh() -> int:
	return int(abs(speed) * 3.6)


# ---------------------------------------------------------------- models

func _box(size: Vector3, pos: Vector3, color: Color) -> void:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material = mat
	m.mesh = mesh
	m.position = pos
	add_child(m)


func _wheel(pos: Vector3, radius: float) -> void:
	var m := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.22
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.08, 0.08, 0.08)
	mesh.material = mat
	m.mesh = mesh
	m.rotation_degrees.z = 90
	m.position = pos
	add_child(m)


func _collider(size: Vector3, y: float) -> void:
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	c.position.y = y
	add_child(c)


func _build_auto() -> void:
	# Delhi CNG auto: green lower body, yellow canopy, three wheels.
	var green := Color(0.1, 0.5, 0.2)
	var yellow := Color(0.95, 0.78, 0.1)
	_box(Vector3(1.35, 0.55, 2.5), Vector3(0, 0.55, 0.1), green)          # body
	_box(Vector3(1.4, 0.08, 2.2), Vector3(0, 1.75, 0.2), yellow)          # roof
	_box(Vector3(0.06, 0.95, 0.06), Vector3(0.65, 1.25, -0.8), yellow)   # front pillars
	_box(Vector3(0.06, 0.95, 0.06), Vector3(-0.65, 1.25, -0.8), yellow)
	_box(Vector3(1.35, 0.95, 0.08), Vector3(0, 1.25, 1.25), yellow)       # back panel
	_box(Vector3(1.2, 0.5, 0.05), Vector3(0, 1.3, -0.95), Color(0.6, 0.8, 0.9, 1))  # windscreen
	_box(Vector3(1.0, 0.25, 0.6), Vector3(0, 0.95, 0.75), Color(0.15, 0.15, 0.15))  # seat
	_box(Vector3(0.25, 0.08, 0.06), Vector3(0, 0.75, -1.18), Color(1, 1, 0.8))      # headlight
	_wheel(Vector3(0, 0.28, -1.0), 0.28)
	_wheel(Vector3(0.68, 0.28, 0.9), 0.28)
	_wheel(Vector3(-0.68, 0.28, 0.9), 0.28)
	_collider(Vector3(1.4, 1.5, 2.6), 0.8)


func _build_car() -> void:
	var paint: Color = [Color(0.92, 0.92, 0.92), Color(0.7, 0.1, 0.1), Color(0.55, 0.57, 0.6),
		Color(0.15, 0.2, 0.4)][randi() % 4]
	_box(Vector3(1.75, 0.7, 4.0), Vector3(0, 0.65, 0), paint)
	_box(Vector3(1.6, 0.6, 2.1), Vector3(0, 1.3, 0.2), paint.darkened(0.1))
	_box(Vector3(1.5, 0.5, 0.05), Vector3(0, 1.3, -0.86), Color(0.3, 0.4, 0.5))
	_box(Vector3(1.5, 0.45, 0.05), Vector3(0, 1.3, 1.26), Color(0.3, 0.4, 0.5))
	for x in [-0.85, 0.85]:
		for z in [-1.3, 1.3]:
			_wheel(Vector3(x, 0.33, z), 0.33)
	_collider(Vector3(1.8, 1.4, 4.1), 0.75)


# ---------------------------------------------------------------- horn

func _setup_horn() -> void:
	horn = AudioStreamPlayer3D.new()
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050
	gen.buffer_length = 0.1
	horn.stream = gen
	horn.unit_size = 12.0
	add_child(horn)
	horn.play()
	_horn_playback = horn.get_stream_playback()


func _process_horn(delta: float) -> void:
	if _horn_playback == null:
		return
	# Auto horns are high and nasal, car horns lower.
	var freq: float = 520.0 if kind == "auto" else 380.0
	var frames := _horn_playback.get_frames_available()
	for i in frames:
		var s := 0.0
		if _horn_time > 0.0:
			_horn_phase = fmod(_horn_phase + freq / 22050.0, 1.0)
			s = (0.25 if _horn_phase < 0.5 else -0.25)
		_horn_playback.push_frame(Vector2(s, s))
	_horn_time = max(_horn_time - delta, 0.0)

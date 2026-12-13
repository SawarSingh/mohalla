class_name Cow
extends CharacterBody3D
## A cow that wanders slowly and does not care about your traffic.

var home := Vector3.ZERO
var _heading := 0.0
var _timer := 0.0
var _walking := false


func _ready() -> void:
	add_to_group("traffic_obstacle")
	home = global_position
	_heading = randf() * TAU
	var white := Color(0.93, 0.91, 0.86)
	_box(Vector3(0.8, 0.8, 1.8), Vector3(0, 1.1, 0), white)                     # body
	_box(Vector3(0.5, 0.5, 0.6), Vector3(0, 1.45, -1.1), white)                 # head
	_box(Vector3(0.35, 0.3, 0.2), Vector3(0, 1.35, -1.45), Color(0.8, 0.6, 0.55))  # nose
	_box(Vector3(0.06, 0.3, 0.06), Vector3(0.18, 1.8, -1.05), Color(0.4, 0.33, 0.25))  # horns
	_box(Vector3(0.06, 0.3, 0.06), Vector3(-0.18, 1.8, -1.05), Color(0.4, 0.33, 0.25))
	_box(Vector3(0.4, 0.35, 0.5), Vector3(0, 1.6, -0.3), white.darkened(0.05))    # hump
	for x in [-0.28, 0.28]:
		for z in [-0.7, 0.7]:
			_box(Vector3(0.15, 0.75, 0.15), Vector3(x, 0.375, z), white.darkened(0.1))
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = Vector3(0.9, 1.5, 2.4)
	c.shape = s
	c.position = Vector3(0, 0.8, -0.2)
	add_child(c)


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


func _physics_process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_walking = randf() < 0.5
		_timer = randf_range(3.0, 8.0)
		_heading += randf_range(-1.2, 1.2)
		# Drift back home if it has wandered too far.
		var to_home := home - global_position
		if to_home.length() > 25.0:
			_heading = atan2(-to_home.x, -to_home.z)
	rotation.y = lerp_angle(rotation.y, _heading, 2.0 * delta)
	var forward := -global_transform.basis.z
	var v := forward * (0.8 if _walking else 0.0)
	velocity.x = v.x
	velocity.z = v.z
	velocity.y = -0.5 if is_on_floor() else velocity.y - 20.0 * delta
	move_and_slide()

class_name Player
extends CharacterBody3D
## The person you walk around as.

const WALK_SPEED := 4.0
const RUN_SPEED := 8.0
const JUMP_SPEED := 6.0
const GRAVITY := 20.0

var camera_yaw := 0.0  # set by the camera rig every frame
var _body: Node3D


func _ready() -> void:
	add_to_group("traffic_obstacle")
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.75
	shape.shape = capsule
	shape.position.y = 0.875
	add_child(shape)

	_body = Node3D.new()
	add_child(_body)
	_part(CapsuleMesh.new(), Vector3(0, 0.95, 0), Color(0.95, 0.55, 0.15), Vector3(0.65, 0.5, 0.55))  # kurta
	_part(SphereMesh.new(), Vector3(0, 1.55, 0), Color(0.55, 0.38, 0.27), Vector3(0.42, 0.46, 0.42))  # head
	_part(SphereMesh.new(), Vector3(0, 1.68, 0.03), Color(0.1, 0.08, 0.07), Vector3(0.44, 0.25, 0.44))  # hair
	_part(BoxMesh.new(), Vector3(0, 0.25, 0), Color(0.9, 0.88, 0.8), Vector3(0.45, 0.5, 0.3))  # pyjama


func _part(mesh: PrimitiveMesh, pos: Vector3, color: Color, scale_by: Vector3) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material = mat
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.position = pos
	m.scale = scale_by
	_body.add_child(m)


func _physics_process(delta: float) -> void:
	var input := Vector2(
		Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
		Input.get_action_strength("move_back") - Input.get_action_strength("move_forward"))
	var dir := Vector3(input.x, 0, input.y).rotated(Vector3.UP, camera_yaw)
	if dir.length() > 1.0:
		dir = dir.normalized()
	var speed: float = RUN_SPEED if Input.is_action_pressed("sprint") else WALK_SPEED
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	if is_on_floor():
		velocity.y = JUMP_SPEED if Input.is_action_just_pressed("jump") else -0.5
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	if dir.length() > 0.1:
		var target := atan2(-dir.x, -dir.z)
		_body.rotation.y = lerp_angle(_body.rotation.y, target, 12.0 * delta)

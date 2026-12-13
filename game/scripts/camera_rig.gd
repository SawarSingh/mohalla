class_name CameraRig
extends Node3D
## Third-person camera that follows whatever you are controlling.
## Mouse looks around; when driving it swings back behind the vehicle.

var target: Node3D
var yaw := 0.0
var pitch := -0.3
var _arm: SpringArm3D
var _since_mouse := 10.0


func _ready() -> void:
	_arm = SpringArm3D.new()
	_arm.spring_length = 6.0
	_arm.margin = 0.3
	add_child(_arm)
	var cam := Camera3D.new()
	cam.far = 1500.0
	cam.fov = 70.0
	_arm.add_child(cam)
	cam.current = true


func set_target(node: Node3D, distance: float) -> void:
	target = node
	_arm.spring_length = distance
	_arm.clear_excluded_objects()
	if node is CollisionObject3D:
		_arm.add_excluded_object(node.get_rid())


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * 0.004
		pitch = clamp(pitch - event.relative.y * 0.004, -1.2, 0.3)
		_since_mouse = 0.0


func _process(delta: float) -> void:
	if target == null:
		return
	_since_mouse += delta
	global_position = global_position.lerp(target.global_position + Vector3.UP * 1.6, 1.0 - exp(-14.0 * delta))
	if target is Vehicle and _since_mouse > 1.5:
		yaw = lerp_angle(yaw, target.global_rotation.y, 1.0 - exp(-3.0 * delta))
		pitch = lerp(pitch, -0.25, 1.0 - exp(-3.0 * delta))
	rotation = Vector3(pitch, yaw, 0)

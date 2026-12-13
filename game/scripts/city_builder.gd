class_name CityBuilder
extends Node3D
## Builds the 3D neighbourhood from a map JSON made by tools/osm_to_game.py.
## Everything is merged into a few big meshes so 1000+ buildings stay fast.

const ROAD_COLORS := {
	"secondary": Color(0.24, 0.24, 0.26), "primary": Color(0.24, 0.24, 0.26),
	"tertiary": Color(0.27, 0.27, 0.28), "residential": Color(0.33, 0.32, 0.31),
	"living_street": Color(0.36, 0.34, 0.32), "service": Color(0.38, 0.36, 0.33),
	"footway": Color(0.62, 0.55, 0.47), "path": Color(0.6, 0.5, 0.38),
	"cycleway": Color(0.55, 0.3, 0.28), "pedestrian": Color(0.6, 0.56, 0.5),
}
## Draw order: higher sits slightly above lower, so roads never flicker.
const ROAD_RANK := {
	"path": 0, "footway": 1, "cycleway": 1, "track": 1, "pedestrian": 2, "service": 3,
	"living_street": 4, "residential": 5, "unclassified": 5, "tertiary_link": 6,
	"secondary_link": 6, "tertiary": 7, "secondary": 8, "primary": 9, "trunk": 9,
}
const AREA_COLORS := {
	"park": Color(0.36, 0.5, 0.25), "water": Color(0.25, 0.4, 0.45),
	"commercial": Color(0.55, 0.5, 0.45), "parking": Color(0.42, 0.41, 0.4),
	"dirt": Color(0.6, 0.48, 0.34), "residential": Color(0.6, 0.55, 0.46),
}
## Typical Delhi DDA / society flat colours: cream, beige, brick, dusty pink.
const WALL_COLORS := [
	Color(0.87, 0.80, 0.66), Color(0.80, 0.70, 0.55), Color(0.72, 0.42, 0.3),
	Color(0.85, 0.68, 0.62), Color(0.9, 0.86, 0.78), Color(0.75, 0.6, 0.45),
	Color(0.68, 0.66, 0.62),
]
## Roads cars and cows may use.
const DRIVABLE := ["secondary", "tertiary", "residential", "living_street", "unclassified",
	"service", "secondary_link", "tertiary_link", "primary", "trunk"]

var data: Dictionary
var drivable_roads: Array = []  # Array of PackedVector3Array polylines
var bounds := Rect2()


func load_map(path: String) -> bool:
	var text := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Could not read map file " + path)
		return false
	data = parsed
	_build_ground()
	_build_areas()
	_build_roads()
	_build_buildings()
	_build_labels()
	return true


func _material(color_from_vertex := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = color_from_vertex
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.95
	return m


func _v2(p) -> Vector2:
	return Vector2(p[0], p[1])


func _build_ground() -> void:
	# Bounds from all road points, plus a margin.
	var first := true
	for r in data.roads:
		for p in r.pts:
			if first:
				bounds = Rect2(_v2(p), Vector2.ZERO)
				first = false
			else:
				bounds = bounds.expand(_v2(p))
	bounds = bounds.grow(200.0)

	var mesh := PlaneMesh.new()
	mesh.size = bounds.size
	var mat := _material(false)
	mat.albedo_color = Color(0.55, 0.47, 0.36)  # dusty Delhi earth
	mesh.material = mat
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.position = Vector3(bounds.get_center().x, 0, bounds.get_center().y)
	add_child(inst)

	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	body.add_child(shape)
	add_child(body)


func _add_flat_polygon(st: SurfaceTool, poly: PackedVector2Array, y: float, color: Color) -> void:
	var idx := Geometry2D.triangulate_polygon(poly)
	if idx.is_empty():
		return
	for i in idx:
		st.set_color(color)
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(poly[i].x, y, poly[i].y))


func _build_areas() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Residential plots first, so parks inside them draw on top.
	for pass_kind in ["residential", "other"]:
		for a in data.areas:
			var is_res: bool = a.kind == "residential"
			if (pass_kind == "residential") != is_res:
				continue
			var poly := PackedVector2Array()
			for p in a.poly:
				poly.append(_v2(p))
			var y: float = 0.02 if is_res else 0.04
			_add_flat_polygon(st, poly, y, AREA_COLORS.get(a.kind, Color.GRAY))
	_add_mesh(st, _material())


func _build_roads() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var marks := SurfaceTool.new()  # white centre-line dashes on big roads
	marks.begin(Mesh.PRIMITIVE_TRIANGLES)

	for r in data.roads:
		var rank: int = ROAD_RANK.get(r.type, 3)
		var y := 0.06 + rank * 0.006
		var color: Color = ROAD_COLORS.get(r.type, Color(0.33, 0.32, 0.31))
		var half: float = r.width * 0.5
		var pts: Array = r.pts
		for i in range(pts.size() - 1):
			var a := _v2(pts[i])
			var b := _v2(pts[i + 1])
			if a.distance_to(b) < 0.01:
				continue
			var side := (b - a).normalized().orthogonal() * half
			_quad(st, a + side, b + side, b - side, a - side, y, color)
			if r.type in ["secondary", "tertiary", "primary"] and not r.oneway:
				_dashes(marks, a, b, y + 0.004)
		# Round joints so corners have no gaps.
		for p in pts:
			_disc(st, _v2(p), half, y, color)

		if r.type in DRIVABLE:
			var line := PackedVector3Array()
			for p in pts:
				line.append(Vector3(p[0], 0, p[1]))
			drivable_roads.append({"line": line, "width": r.width, "type": r.type})

	_add_mesh(st, _material())
	var mark_mat := _material(false)
	mark_mat.albedo_color = Color(0.92, 0.9, 0.82)
	_add_mesh(marks, mark_mat)


func _quad(st: SurfaceTool, a: Vector2, b: Vector2, c: Vector2, d: Vector2, y: float, color: Color) -> void:
	for p in [a, b, c, a, c, d]:
		st.set_color(color)
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(p.x, y, p.y))


func _disc(st: SurfaceTool, center: Vector2, radius: float, y: float, color: Color) -> void:
	const SEGMENTS := 10
	for i in SEGMENTS:
		var a0 := TAU * i / SEGMENTS
		var a1 := TAU * (i + 1) / SEGMENTS
		for p in [center, center + Vector2(cos(a0), sin(a0)) * radius, center + Vector2(cos(a1), sin(a1)) * radius]:
			st.set_color(color)
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(p.x, y, p.y))


func _dashes(st: SurfaceTool, a: Vector2, b: Vector2, y: float) -> void:
	var dir := (b - a).normalized()
	var side := dir.orthogonal() * 0.08
	var length := a.distance_to(b)
	var t := 0.0
	while t + 3.0 < length:
		var p0 := a + dir * t
		var p1 := a + dir * (t + 3.0)
		_quad(st, p0 + side, p1 + side, p1 - side, p0 - side, y, Color.WHITE)
		t += 7.0


func _build_buildings() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for bld in data.buildings:
		var poly := PackedVector2Array()
		for p in bld.poly:
			poly.append(_v2(p))
		if poly.size() < 3:
			continue
		var h: float = bld.h
		var wall: Color = WALL_COLORS[int(bld.id) % WALL_COLORS.size()]
		var roof := wall.darkened(0.25)
		# Outward normals depend on the polygon's winding direction.
		var ccw := _signed_area(poly) > 0.0
		var n := poly.size()
		for i in n:
			var a := poly[i]
			var b := poly[(i + 1) % n]
			var edge := (b - a).normalized()
			var out2: Vector2 = Vector2(edge.y, -edge.x) if ccw else Vector2(-edge.y, edge.x)
			var normal := Vector3(out2.x, 0, out2.y)
			var tops := [Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y), Vector3(b.x, h, b.y),
				Vector3(a.x, 0, a.y), Vector3(b.x, h, b.y), Vector3(a.x, h, a.y)]
			for v in tops:
				# Walls fade darker towards street level (dust and grime).
				st.set_color(wall if v.y > 0.0 else wall.darkened(0.35))
				st.set_normal(normal)
				st.add_vertex(v)
		_add_flat_polygon(st, poly, h, roof)
	_add_mesh(st, _material(), true)


func _signed_area(poly: PackedVector2Array) -> float:
	var s := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		s += a.x * b.y - b.x * a.y
	return s * 0.5


func _build_labels() -> void:
	for l in data.labels:
		var label := Label3D.new()
		label.text = l.text
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 96
		label.pixel_size = 0.02
		label.outline_size = 18
		label.modulate = Color(1, 0.95, 0.8)
		label.position = Vector3(l.pos[0], 24, l.pos[1])
		label.visibility_range_end = 450.0
		add_child(label)


func _add_mesh(st: SurfaceTool, mat: Material, with_collision := false) -> void:
	var mesh := st.commit()
	if mesh.get_surface_count() == 0:
		return
	mesh.surface_set_material(0, mat)
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	add_child(inst)
	if with_collision:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = mesh.create_trimesh_shape()
		body.add_child(shape)
		add_child(body)


## Closest point on any drivable road to `pos`, with the road's direction there.
func nearest_road_point(pos: Vector3, types: Array = []) -> Dictionary:
	var best := {"point": pos, "dir": Vector3.FORWARD, "dist": INF}
	for road in drivable_roads:
		if not types.is_empty() and not road.type in types:
			continue
		var line: PackedVector3Array = road.line
		for i in range(line.size() - 1):
			var p := Geometry3D.get_closest_point_to_segment(pos, line[i], line[i + 1])
			var d := p.distance_to(pos)
			if d < best.dist:
				best = {"point": p, "dir": (line[i + 1] - line[i]).normalized(), "dist": d,
					"width": road.width}
	return best

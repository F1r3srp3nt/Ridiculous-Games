## Accumulates many flat-shaded, vertex-coloured boxes into a single mesh.
## The whole house is built from boxes; batching them per room keeps draw calls
## (and therefore battery use on phones) very low.
class_name MeshBatcher
extends RefCounted

var _st := SurfaceTool.new()
var _emissive := SurfaceTool.new()
var _count := 0
var _emissive_count := 0
var rng := RandomNumberGenerator.new()
## Per-box random brightness variation for a hand-made look.
var jitter: float = 0.04


func _init(seed_value: int = 1) -> void:
	rng.seed = seed_value
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_emissive.begin(Mesh.PRIMITIVE_TRIANGLES)


## Adds a box. `xform` places the box centre; `size` is the full extent.
func add_box(xform: Transform3D, size: Vector3, color: Color, emissive: bool = false) -> void:
	var c := color
	if not emissive and jitter > 0.0:
		var j := rng.randf_range(-jitter, jitter)
		c = Color(clampf(c.r + j, 0, 1), clampf(c.g + j, 0, 1), clampf(c.b + j, 0, 1), c.a)
	var st := _emissive if emissive else _st
	var h := size * 0.5
	var corners := [
		Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z),
	]
	# Faces as quads (counter-clockwise seen from outside).
	var faces := [
		[4, 5, 6, 7, Vector3.BACK], [1, 0, 3, 2, Vector3.FORWARD],
		[0, 4, 7, 3, Vector3.LEFT], [5, 1, 2, 6, Vector3.RIGHT],
		[7, 6, 2, 3, Vector3.UP], [0, 1, 5, 4, Vector3.DOWN],
	]
	var basis := xform.basis
	for f in faces:
		var n: Vector3 = (basis * f[4]).normalized()
		var shade := 0.82 + 0.18 * maxf(n.y, 0.0) - 0.08 * maxf(-n.y, 0.0)
		var fc := c if emissive else Color(c.r * shade, c.g * shade, c.b * shade, c.a)
		var quad := [xform * corners[f[0]], xform * corners[f[1]], xform * corners[f[2]], xform * corners[f[3]]]
		for idx in [0, 2, 1, 0, 3, 2]:
			st.set_color(fc)
			st.set_normal(n)
			st.add_vertex(quad[idx])
	if emissive:
		_emissive_count += 1
	else:
		_count += 1


func is_empty() -> bool:
	return _count == 0 and _emissive_count == 0


func build(material: Material, emissive_material: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if _count > 0:
		_st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	if _emissive_count > 0:
		_emissive.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, emissive_material)
	return mesh

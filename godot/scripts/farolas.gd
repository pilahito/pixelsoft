extends Node3D
## Farolas de la calle: malla unica instanciada, bombilla emisiva (la recoge el
## bloom) y, en PC, un foco real por farola que dibuja su haz en la niebla
## volumetrica. Donde no hay bloom o niebla volumetrica (movil, Medio) el halo y
## el haz se imitan con mallas aditivas, que casi no cuestan.

const ALTO := 2.7
const SHADER_POSTE = """
shader_type spatial;
uniform float encendida = 0.0;
void fragment() {
	// COLOR.a = 0 en el cristal de la bombilla
	float luz = 1.0 - COLOR.a;
	ALBEDO = COLOR.rgb; ROUGHNESS = 0.45; METALLIC = 0.6 * COLOR.a;
	EMISSION = COLOR.rgb * luz * encendida * 7.0;
}
"""
const SHADER_HALO = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float encendida = 0.0;
void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(c, 1.0));
}
void fragment() {
	float d = clamp(1.0 - length(UV - 0.5) * 2.0, 0.0, 1.0);
	ALBEDO = vec3(1.0, 0.76, 0.42) * d * d * d * 0.8 * encendida;
}
"""
## Haz (cono) y mancha de luz en el suelo, segun UV.y y la normal.
const SHADER_HAZ = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float encendida = 0.0;
void fragment() {
	// COLOR.r = fuerza (1 arriba, 0 abajo); COLOR.g = 1 en la mancha del suelo
	float canto = mix(pow(abs(dot(normalize(NORMAL), VIEW)), 1.5), 1.0, COLOR.g);
	ALBEDO = vec3(1.0, 0.74, 0.42) * COLOR.r * COLOR.r * canto * mix(0.22, 0.30, COLOR.g) * encendida;
}
"""

var _mats := {}
var _focos: Array = []
var _huella := ""
var _anoche := 0.0
var _focos_si := false
var _halo_si := true
var _haz_si := true

func _init() -> void:
	for k in {"poste": SHADER_POSTE, "halo": SHADER_HALO, "haz": SHADER_HAZ}:
		var m = ShaderMaterial.new(); m.shader = Shader.new()
		m.shader.code = {"poste": SHADER_POSTE, "halo": SHADER_HALO, "haz": SHADER_HAZ}[k]; _mats[k] = m

func _cilindro(st: SurfaceTool, c: Vector3, r0: float, r1: float, h: float, col: Color, lados := 8) -> void:
	for i in lados:
		var a = TAU * i / lados; var b = TAU * (i + 1) / lados
		var p = [Vector3(cos(a) * r0, 0, sin(a) * r0), Vector3(cos(b) * r0, 0, sin(b) * r0), Vector3(cos(a) * r1, h, sin(a) * r1), Vector3(cos(b) * r1, h, sin(b) * r1)]
		for v in [p[0], p[2], p[1], p[1], p[2], p[3], Vector3(0, h, 0), p[3], p[2], Vector3.ZERO, p[0], p[1]]:
			st.set_color(col); st.add_vertex(c + v)

func _malla_poste() -> ArrayMesh:
	var st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); st.set_smooth_group(-1)
	var hierro = Color(0.09, 0.10, 0.12)
	_cilindro(st, Vector3.ZERO, 0.11, 0.09, 0.22, hierro)
	_cilindro(st, Vector3(0, 0.2, 0), 0.045, 0.035, ALTO - 0.45, hierro)
	_cilindro(st, Vector3(0, ALTO - 0.28, 0), 0.07, 0.13, 0.06, hierro)
	_cilindro(st, Vector3(0, ALTO - 0.22, 0), 0.10, 0.13, 0.26, Color(1.0, 0.70, 0.36, 0.0))
	_cilindro(st, Vector3(0, ALTO + 0.04, 0), 0.17, 0.03, 0.14, hierro)
	st.generate_normals(); return st.commit()

func _malla_haz() -> ArrayMesh:
	var st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n = 20; var r = 1.55
	for i in n:
		var a = TAU * i / n; var b = TAU * (i + 1) / n
		var pa = Vector3(cos(a), 0, sin(a)); var pb = Vector3(cos(b), 0, sin(b))
		var arriba = Vector3(0, ALTO - 0.25, 0); var suelo = Vector3(0, 0.09, 0)
		for v in [[arriba + pa * 0.1, 1.0, pa], [arriba + pb * 0.1, 1.0, pb], [suelo + pa * r, 0.0, pa], [suelo + pa * r, 0.0, pa], [arriba + pb * 0.1, 1.0, pb], [suelo + pb * r, 0.0, pb]]:
			st.set_color(Color(v[1], 0, 0)); st.set_normal(v[2]); st.add_vertex(v[0])
		for v in [[suelo, 1.0], [suelo + pa * r * 1.25, 0.0], [suelo + pb * r * 1.25, 0.0]]:
			st.set_color(Color(v[1], 1, 0)); st.set_normal(Vector3.UP); st.add_vertex(v[0])
	return st.commit()

## Reparte las farolas por las dos aceras, saltando lo construido. Solo rehace
## algo si han cambiado los huecos.
func colocar(ocupado: Array) -> void:
	var sitios: Array[Vector3] = []
	var z0 = Juego.CALLE_Y + 0.5
	for i in 12:
		var x0 = -6.0 + i * 5.0
		for intento in [[0, 1], [0, -1], [1.2, 1], [-1.2, 1], [1.2, -1], [-1.2, -1], [2.2, 1], [2.2, -1]]:
			var lado = intento[1] * (1 if i % 2 else -1)
			var p = Vector2(x0 + intento[0], z0 + lado * 1.05)
			if ocupado.all(func(r): return not r.grow(0.12).has_point(p)): sitios.append(Vector3(p.x, 0, p.y)); break
	var huella = str(sitios)
	if huella == _huella: return
	_huella = huella
	for h in get_children(): h.free()
	_focos.clear()
	var quad = QuadMesh.new(); quad.size = Vector2(1.7, 1.7)
	for parte in [["Postes", _malla_poste(), "poste", 0.0], ["Halos", quad, "halo", ALTO - 0.08], ["Haces", _malla_haz(), "haz", 0.0]]:
		var mm = MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = parte[1]; mm.instance_count = sitios.size()
		for i in sitios.size(): mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, sitios[i] + Vector3(0, parte[3], 0)))
		var mmi = MultiMeshInstance3D.new(); mmi.name = parte[0]; mmi.multimesh = mm; mmi.material_override = _mats[parte[2]]
		if parte[2] != "poste": mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
	for s in sitios:
		var f = SpotLight3D.new(); f.position = s + Vector3(0, ALTO - 0.3, 0); f.rotation.x = -PI / 2
		f.spot_range = 5.5; f.spot_angle = 52; f.spot_attenuation = 0.8; f.light_color = Color(1, 0.76, 0.45)
		f.light_volumetric_fog_energy = 9.0; f.shadow_enabled = false
		f.distance_fade_enabled = true; f.distance_fade_begin = 70; f.distance_fade_length = 15
		add_child(f); _focos.append(f)
	_aplicar()

## focos = luces reales (PC); bloom / volumetrica = si faltan, se imitan.
func modo(focos: bool, bloom: bool, volumetrica: bool) -> void:
	_focos_si = focos; _halo_si = not bloom; _haz_si = not volumetrica
	_aplicar()

func encender(anoche: float) -> void:
	_anoche = anoche; _aplicar()

func _aplicar() -> void:
	for m in _mats.values(): m.set_shader_parameter("encendida", _anoche)
	if has_node("Halos"): get_node("Halos").visible = _halo_si and _anoche > 0.0
	if has_node("Haces"): get_node("Haces").visible = _haz_si and _anoche > 0.0
	for f in _focos: f.visible = _focos_si and _anoche > 0.0; f.light_energy = 3.0 * _anoche

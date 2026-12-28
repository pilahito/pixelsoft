extends Node3D
## Lago al norte del pueblo y charcos cuando llueve. Con reflejos planos leen la
## imagen de reflejo_plano.gd; sin ellos reflejan el cielo (Medio, Bajo y movil).

const Plano = preload("res://scripts/reflejo_plano.gd")
const Vegetacion = preload("res://scripts/vegetacion.gd")

const COMUN = """
uniform sampler2D reflejo : filter_linear, repeat_disable;
uniform vec3 cielo : source_color = vec3(0.6, 0.75, 0.95);
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float ruido(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
vec3 leer_reflejo(vec2 uv, vec2 onda) {
#ifdef PLANO
	// La camara reflejada tiene el eje X invertido (ver reflejo_plano.gd)
	return texture(reflejo, clamp(vec2(1.0 - uv.x, uv.y) + onda, vec2(0.001), vec2(0.999))).rgb;
#else
	return cielo;
#endif
}
"""

const LAGO = """
shader_type spatial;
render_mode ambient_light_disabled, depth_draw_never;
#include_comun
uniform vec3 color : source_color = vec3(0.05, 0.20, 0.25);
uniform vec3 orilla : source_color = vec3(0.16, 0.38, 0.36);
uniform float luz = 1.0;
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float altura(vec2 p) {
	return ruido(p * 1.3 + vec2(TIME * 0.35, TIME * 0.2)) * 0.6 + ruido(p * 3.1 - vec2(TIME * 0.5, -TIME * 0.3)) * 0.3;
}
void fragment() {
	float e = 0.12; float a = altura(w.xz);
	vec2 g = vec2(altura(w.xz + vec2(e, 0.0)) - a, altura(w.xz + vec2(0.0, e)) - a) / e;
	vec3 n = normalize(vec3(-g.x * 0.10, 1.0, -g.y * 0.10));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float f = 0.06 + 0.94 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	// COLOR.r: 0 en la orilla, 1 en lo hondo
	float hondo = smoothstep(0.0, 1.0, COLOR.r);
	ALBEDO = mix(orilla, color, hondo) * (1.0 - f);
	ROUGHNESS = 0.12; SPECULAR = 0.5;
	EMISSION = leer_reflejo(SCREEN_UV, g * 0.012) * clamp(f * 1.6 + 0.16, 0.0, 1.0) + ALBEDO * cielo * 0.35 * luz;
	ALPHA = clamp(COLOR.r * 9.0, 0.0, 1.0) * mix(0.78, 0.97, hondo);
}
"""

const CHARCOS = """
shader_type spatial;
render_mode ambient_light_disabled, depth_draw_never;
#include_comun
uniform float cantidad = 0.0;
uniform float calle = 12.5;
uniform float lluvia = 0.0;
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float n = ruido(w.xz * 0.55) * 0.65 + ruido(w.xz * 1.7 + 9.0) * 0.35;
	float en_calle = 1.0 - smoothstep(0.75, 0.95, abs(w.z - calle));
	float nivel = mix(0.80, 0.30, cantidad) - en_calle * 0.10;
	float m = smoothstep(nivel, nivel + 0.10, n) * smoothstep(0.0, 0.15, cantidad);
	// Gotas: anillos que crecen en una rejilla
	vec2 c = floor(w.xz * 2.2); vec2 q = fract(w.xz * 2.2) - 0.5; float t = fract(TIME * 1.3 + h21(c));
	float d = length(q); float anillo = sin((d - t * 0.5) * 50.0) * smoothstep(0.08, 0.0, abs(d - t * 0.5)) * (1.0 - t) * lluvia;
	vec2 onda = (d > 0.001 ? q / d : vec2(0.0)) * anillo;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(onda.x * 0.25, 1.0, onda.y * 0.25)), 0.0)).xyz);
	float f = 0.10 + 0.90 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = vec3(0.02, 0.025, 0.03); ROUGHNESS = 0.08; SPECULAR = 0.5;
	EMISSION = leer_reflejo(SCREEN_UV, onda * 0.02) * clamp(f * 1.5, 0.0, 1.0);
	ALPHA = m * clamp(0.45 + f, 0.0, 0.92);
}
"""

var plano = Plano.new()
var _lago: MeshInstance3D
var _charcos: MeshInstance3D
var _visor: VisibleOnScreenNotifier3D
var _bruma: FogVolume
var _con_plano := false

func _init() -> void:
	add_child(plano)
	var c: Vector2 = Vegetacion.LAGO.get_center()
	var arena = MeshInstance3D.new(); arena.mesh = _disco(1.07); arena.position = Vector3(c.x, 0.02, c.y); arena.layers = Plano.CAPA_SIN_REFLEJO
	arena.material_override = Texturas.material("asfalto", Color(0.80, 0.70, 0.50)); arena.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(arena)
	_lago = MeshInstance3D.new(); _lago.mesh = _disco(1.0); _lago.position = Vector3(c.x, Plano.ALTURA, c.y)
	_charcos = MeshInstance3D.new(); var pm = PlaneMesh.new(); pm.size = Vector2(Juego.ANCHO + 20, Juego.ALTO + 6); _charcos.mesh = pm
	_charcos.position = Vector3(Juego.ANCHO / 2.0, Plano.ALTURA + 0.02, Juego.ALTO / 2.0 + 1.0); _charcos.visible = false
	for m in [_lago, _charcos]: m.layers = Plano.CAPA_SIN_REFLEJO; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(m)
	_charcos.sorting_offset = 1.0
	_visor = VisibleOnScreenNotifier3D.new(); _visor.layers = Plano.CAPA_SIN_REFLEJO
	var s: Vector2 = Vegetacion.LAGO.size; _visor.aabb = AABB(Vector3(-s.x / 2, -0.1, -s.y / 2), Vector3(s.x, 0.3, s.y)); _visor.position = _lago.position; add_child(_visor)
	_materiales(false)

## Mancha ovalada de borde irregular; COLOR.r = 0 en la orilla y 1 dentro.
func _disco(esc: float) -> ArrayMesh:
	var st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n = 64; var r: Vector2 = Vegetacion.LAGO.size / 2.0
	var anillos = [0.0, 0.8, 1.0]
	var p = func(i: int, k: float) -> Vector3:
		var a = TAU * i / n; var borde = 0.88 + 0.07 * sin(a * 3.0 + 0.7) + 0.05 * sin(a * 5.0 + 2.1)
		return Vector3(cos(a) * r.x, 0, sin(a) * r.y) * borde * k * esc
	st.set_normal(Vector3.UP)
	for j in 2:
		for i in n:
			var q = [[p.call(i, anillos[j]), 1.0], [p.call(i + 1, anillos[j]), 1.0], [p.call(i, anillos[j + 1]), 1.0 - j], [p.call(i + 1, anillos[j + 1]), 1.0 - j]]
			for k in ([0, 2, 3] if j == 0 else [0, 2, 1, 1, 2, 3]): st.set_color(Color(q[k][1], 0, 0)); st.add_vertex(q[k][0])
	return st.commit()

func _materiales(con_plano: bool) -> void:
	_con_plano = con_plano
	for par in [[_lago, LAGO], [_charcos, CHARCOS]]:
		var m = ShaderMaterial.new(); m.shader = Shader.new()
		m.shader.code = par[1].replace("#include_comun", ("#define PLANO\n" if con_plano else "") + COMUN)
		if con_plano: m.set_shader_parameter("reflejo", plano.textura())
		par[0].material_override = m
	_charcos.material_override.set_shader_parameter("calle", Juego.CALLE_Y + 0.5)

func configurar(calidad_plano: String) -> void:
	plano.configurar(calidad_plano)
	_materiales(plano.textura() != null)

func ambiente(cielo: Color, luz: float, bruma: float) -> void:
	for m in [_lago, _charcos]: m.material_override.set_shader_parameter("cielo", cielo)
	_lago.material_override.set_shader_parameter("luz", luz)
	if bruma > 0.0 and _bruma == null: _crear_bruma()
	if _bruma: _bruma.material.density = bruma; _bruma.visible = bruma > 0.0

## Bruma sobre el lago. Se crea solo si hay niebla volumetrica: el renderizador
## Compatibility no admite este tipo de shader y daria un error.
func _crear_bruma() -> void:
	var c: Vector2 = Vegetacion.LAGO.get_center(); var s: Vector2 = Vegetacion.LAGO.size
	_bruma = FogVolume.new(); _bruma.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	_bruma.size = Vector3(s.x * 1.1, 3.0, s.y * 1.2); _bruma.position = Vector3(c.x, 0.4, c.y)
	var fm = FogMaterial.new(); fm.albedo = Color(0.9, 0.94, 1.0); fm.edge_fade = 0.8; fm.height_falloff = 0.6
	_bruma.material = fm; add_child(_bruma)

func paso(cam: Camera3D, entorno: Environment, charcos: float, llueve: bool) -> void:
	_charcos.visible = charcos > 0.01
	if _charcos.visible:
		_charcos.material_override.set_shader_parameter("cantidad", charcos)
		_charcos.material_override.set_shader_parameter("lluvia", 1.0 if llueve else 0.0)
	plano.actualizar(cam, entorno, _charcos.visible or _visor.is_on_screen())

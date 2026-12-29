extends Node3D
## Instanciado procedural: arboles del pueblo, bosque de alrededor, arbustos,
## flores y rocas. Las mallas se construyen por codigo (tronco y copa en una sola
## pieza, con el color en los vertices) y cada especie se dibuja con MultiMesh
## troceado por zonas, para que lo que no se ve no se pinte. Todo sale de una
## semilla fija: el paisaje es siempre el mismo.

const SHADER = """
shader_type spatial;
render_mode cull_back;
uniform float viento = 0.05;
void vertex() {
	// COLOR.a = cuanto se mece ese vertice (0 = tronco, roca)
	vec3 w = MODEL_MATRIX[3].xyz;
	VERTEX.x += sin(TIME * 1.4 + w.x * 0.37 + w.z * 0.21) * viento * COLOR.a;
	VERTEX.z += cos(TIME * 1.1 + w.x * 0.23) * viento * 0.6 * COLOR.a;
}
void fragment() { ALBEDO = COLOR.rgb; ROUGHNESS = 0.85; SPECULAR = 0.3; }
"""
const TROZO := 20.0
const MARGEN := 34.0        # ancho del bosque alrededor del pueblo
const LAGO := Rect2(4, -19, 32, 16)   # zona reservada al lago (x, z)

var _mat: ShaderMaterial
var _mallas := {}
var _pueblo: Node3D
var _paisaje: Array = []    # MultiMeshInstance3D del bosque, arbustos...
var _densidad := -1.0

func _init() -> void:
	_mat = ShaderMaterial.new(); _mat.shader = Shader.new(); _mat.shader.code = SHADER
	_mallas = {"roble": _roble(), "pino": _pino(), "abedul": _abedul(), "arbusto": _arbusto(), "flor": _flor(), "roca": _roca()}
	for m in _mallas.values(): m.surface_set_material(0, _mat)

func viento(v: float) -> void:
	_mat.set_shader_parameter("viento", v)

# ------------------------------------------------------------- mallas
## Godot toma como cara visible la que va en sentido horario vista desde fuera.
func _cara(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color, meceo: float) -> void:
	var l = col.srgb_to_linear()
	for p in [a, b, c]:
		st.set_color(Color(l.r, l.g, l.b, clampf(p.y * meceo, 0.0, 1.0))); st.add_vertex(p)

## Tronco de cono de 'lados' caras entre dos alturas (radio 0 = punta).
func _cono(st: SurfaceTool, y0: float, r0: float, y1: float, r1: float, lados: int, col: Color, meceo := 0.0, tapa := false) -> void:
	for i in lados:
		var a = TAU * i / lados; var b = TAU * (i + 1) / lados
		var p0 = Vector3(cos(a) * r0, y0, sin(a) * r0); var p1 = Vector3(cos(b) * r0, y0, sin(b) * r0)
		var q0 = Vector3(cos(a) * r1, y1, sin(a) * r1); var q1 = Vector3(cos(b) * r1, y1, sin(b) * r1)
		_cara(st, p0, p1, q0, col, meceo)
		if r1 > 0.0: _cara(st, p1, q1, q0, col, meceo)
		if tapa: _cara(st, Vector3(0, y0, 0), p1, p0, col.darkened(0.25), meceo)

## Bola facetada e irregular (copa, arbusto, roca), mas clara por arriba.
func _bola(st: SurfaceTool, c: Vector3, r: Vector3, col: Color, meceo: float, semilla: int, irregular := 0.16) -> void:
	var rng = RandomNumberGenerator.new(); rng.seed = semilla
	var an = 7; var al = 5; var p = []
	for j in al + 1:
		var fila = []
		for i in an:
			var k = 1.0 + rng.randf_range(-irregular, irregular) if j > 0 and j < al else 1.0
			var f = PI * j / al; var t = TAU * (i + 0.5 * (j % 2)) / an
			fila.append(c + Vector3(sin(f) * cos(t), cos(f), sin(f) * sin(t)) * r * k)
		p.append(fila)
	for j in al:
		var tono = col.lightened(0.14 * (1.0 - float(j) / al)).darkened(0.22 * float(j) / al)
		for i in an:
			var s = (i + 1) % an; var d = j % 2
			var a0 = p[j][i]; var a1 = p[j][s]; var b0 = p[j + 1][i]; var b1 = p[j + 1][s]
			var tris = [[a0, a1, b0], [a1, b1, b0]] if d == 0 else [[a0, b1, b0], [a0, a1, b1]]
			for t in tris: if t[0] != t[1] and t[1] != t[2] and t[0] != t[2]: _cara(st, t[0], t[2], t[1], tono, meceo)

func _cerrar(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals(); return st.commit()

func _nueva() -> SurfaceTool:
	var st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); st.set_smooth_group(-1); return st

func _roble() -> ArrayMesh:
	var st = _nueva()
	_cono(st, 0, 0.17, 1.1, 0.10, 6, Color(0.43, 0.29, 0.18))
	_bola(st, Vector3(0, 1.65, 0), Vector3(0.78, 0.72, 0.78), Color(0.30, 0.58, 0.27), 0.45, 3)
	_bola(st, Vector3(0.42, 1.4, 0.2), Vector3(0.45, 0.42, 0.45), Color(0.27, 0.53, 0.25), 0.45, 5)
	_bola(st, Vector3(-0.36, 1.5, -0.28), Vector3(0.48, 0.42, 0.48), Color(0.33, 0.61, 0.29), 0.45, 8)
	return _cerrar(st)

func _pino() -> ArrayMesh:
	var st = _nueva()
	_cono(st, 0, 0.13, 0.7, 0.10, 6, Color(0.38, 0.26, 0.17))
	for i in 4:
		var y = 0.55 + i * 0.52; var r = 0.82 - i * 0.17
		_cono(st, y, r, y + 0.85, 0.0, 8, Color(0.16, 0.40, 0.26).lightened(i * 0.05), 0.3, true)
	return _cerrar(st)

func _abedul() -> ArrayMesh:
	var st = _nueva()
	_cono(st, 0, 0.09, 1.3, 0.06, 6, Color(0.87, 0.85, 0.80))
	_bola(st, Vector3(0, 1.85, 0), Vector3(0.52, 0.95, 0.52), Color(0.52, 0.70, 0.28), 0.45, 12)
	return _cerrar(st)

func _arbusto() -> ArrayMesh:
	var st = _nueva()
	_bola(st, Vector3(0, 0.24, 0), Vector3(0.42, 0.32, 0.42), Color(0.25, 0.50, 0.24), 0.4, 21, 0.22)
	_bola(st, Vector3(0.3, 0.18, 0.12), Vector3(0.27, 0.23, 0.27), Color(0.29, 0.55, 0.26), 0.4, 22, 0.22)
	return _cerrar(st)

func _flor() -> ArrayMesh:
	var st = _nueva()
	_cono(st, 0, 0.012, 0.24, 0.01, 3, Color(0.25, 0.5, 0.2), 1.0)
	_cono(st, 0.24, 0.02, 0.28, 0.075, 5, Color.WHITE, 1.0)
	_cono(st, 0.28, 0.075, 0.31, 0.0, 5, Color.WHITE, 1.0)
	return _cerrar(st)

func _roca() -> ArrayMesh:
	var st = _nueva()
	_bola(st, Vector3(0, 0.1, 0), Vector3(0.34, 0.24, 0.28), Color(0.55, 0.55, 0.53), 0.0, 31, 0.28)
	return _cerrar(st)

# ------------------------------------------------------------- reparto
## 'puntos' = [[Transform3D, Color], ...]. Un MultiMesh por zona de TROZO metros.
func _instanciar(malla: String, puntos: Array, padre: Node3D, alcance := 0.0, sombra := true) -> Array:
	var zonas = {}
	for p in puntos:
		var k = Vector2i(floori(p[0].origin.x / TROZO), floori(p[0].origin.z / TROZO))
		zonas.get_or_add(k, []).append(p)
	var hechos = []
	for k in zonas:
		var mm = MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true
		mm.mesh = _mallas[malla]; mm.instance_count = zonas[k].size()
		var centro = Vector3((k.x + 0.5) * TROZO, 0, (k.y + 0.5) * TROZO)
		for i in zonas[k].size():
			var t: Transform3D = zonas[k][i][0]; t.origin -= centro
			mm.set_instance_transform(i, t); mm.set_instance_color(i, zonas[k][i][1])
		var mmi = MultiMeshInstance3D.new(); mmi.multimesh = mm; mmi.position = centro
		if not sombra: mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if alcance > 0.0: mmi.visibility_range_end = alcance + TROZO
		padre.add_child(mmi); hechos.append(mmi)
	return hechos

func _punto(rng: RandomNumberGenerator, x: float, z: float, esc: float, tinte := Color.WHITE) -> Array:
	var b = Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(esc, esc * rng.randf_range(0.88, 1.15), esc))
	return [Transform3D(b, Vector3(x, 0, z)), tinte]

func _verde(rng: RandomNumberGenerator) -> Color:
	return Color(rng.randf_range(0.85, 1.2), rng.randf_range(0.88, 1.1), rng.randf_range(0.8, 1.05))

## Arboles del pueblo (los que gestiona Juego). Se rehace si se tala alguno.
func pueblo(lista: Array) -> void:
	if _pueblo: _pueblo.queue_free()
	_pueblo = Node3D.new(); _pueblo.name = "Arboles"; add_child(_pueblo)
	var por = {"roble": [], "pino": [], "abedul": []}
	for a in lista:
		var rng = RandomNumberGenerator.new(); rng.seed = int(a[0]) * 1009 + int(a[1]) * 37 + 1
		por[["roble", "roble", "pino", "abedul"][rng.randi() % 4]].append(_punto(rng, a[0] + 0.5, a[1] + 0.5, rng.randf_range(0.9, 1.3), _verde(rng)))
	for m in por: _instanciar(m, por[m], _pueblo)

func _en_lago(x: float, z: float, holgura: float) -> bool:
	var d = (Vector2(x, z) - LAGO.get_center()) / (LAGO.size / 2.0 + Vector2.ONE * holgura)
	return d.length() < 1.0

## Bosque, arbustos, flores y rocas. densidad 0..100. 'ocupado' = Rect2 de edificios.
func paisaje(densidad: float, ocupado: Array, alcance_detalle: float) -> void:
	if densidad == _densidad: return
	_densidad = densidad
	for n in _paisaje: n.queue_free()
	_paisaje.clear()
	if densidad <= 0: return
	var k = densidad / 100.0
	var rng = RandomNumberGenerator.new(); rng.seed = 2026
	var ruido = FastNoiseLite.new(); ruido.seed = 11; ruido.frequency = 0.045
	var W = float(Juego.ANCHO); var H = float(Juego.ALTO); var calle = Juego.CALLE_Y + 0.5
	var por = {"roble": [], "pino": [], "abedul": [], "arbusto": [], "flor": [], "roca": []}
	for i in int(1500 * k):
		var x = rng.randf_range(-MARGEN, W + MARGEN); var z = rng.randf_range(-MARGEN, H + MARGEN)
		var fuera = maxf(maxf(-x, x - W), maxf(-z, z - H))   # metros fuera del pueblo
		if fuera < 1.5 or absf(z - calle) < 2.6 or _en_lago(x, z, 1.6): continue
		if ruido.get_noise_2d(x, z) + clampf(fuera / 16.0, 0.0, 0.9) < 0.12: continue   # claros cerca, espeso lejos
		var n = ruido.get_noise_2d(x + 200.0, z)
		var esp = "pino" if n > 0.08 else ("abedul" if n < -0.22 else "roble")
		por[esp].append(_punto(rng, x, z, rng.randf_range(1.0, 1.75), _verde(rng)))
	for i in int(420 * k):
		var x = rng.randf_range(-12, W + 12); var z = rng.randf_range(-12, H + 12)
		if not _libre(x, z, ocupado, 0.7) or _en_lago(x, z, 0.8): continue
		if i % 4 == 0: por.roca.append(_punto(rng, x, z, rng.randf_range(0.5, 1.4)))
		else: por.arbusto.append(_punto(rng, x, z, rng.randf_range(0.6, 1.2), _verde(rng)))
	var petalos = [Color(1, 0.85, 0.25), Color(1, 0.45, 0.5), Color(0.95, 0.95, 1), Color(0.65, 0.5, 1)]
	for i in int(170 * k):   # corros de flores del mismo color
		var cx = rng.randf_range(-6, W + 6); var cz = rng.randf_range(-6, H + 6); var col: Color = petalos[rng.randi() % petalos.size()]
		for j in rng.randi_range(5, 11):
			var x = cx + rng.randfn(0, 0.5); var z = cz + rng.randfn(0, 0.5)
			if _libre(x, z, ocupado, 0.25) and not _en_lago(x, z, 0.4): por.flor.append(_punto(rng, x, z, rng.randf_range(0.8, 1.4), col.srgb_to_linear()))
	for m in por: _paisaje += _instanciar(m, por[m], self, alcance_detalle if m in ["flor", "roca", "arbusto"] else 0.0, m != "flor")

func _libre(x: float, z: float, ocupado: Array, holgura: float) -> bool:
	if absf(z - (Juego.CALLE_Y + 0.5)) < 1.0 + holgura: return false
	for r in ocupado: if r.grow(holgura).has_point(Vector2(x, z)): return false
	return true

func rehacer_paisaje(ocupado: Array, alcance: float) -> void:
	var d = _densidad; _densidad = -1.0; paisaje(d, ocupado, alcance)

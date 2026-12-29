extends RefCounted
## Gradacion de color con LUT 3D (tabla 17x17x17 en Environment). Cada "look"
## tine sombras y luces por separado, cosa que brillo/contraste/saturacion no
## pueden hacer. Cuesta una lectura de textura por pixel: vale tambien en movil.

const N := 17
## look -> [tinte de sombras, tinte de luces, contraste en S]
const LOOKS = {
	"cartoon": [Color(-0.01, 0.0, 0.03), Color(0.03, 0.015, -0.02), 0.15],
	"cálida": [Color(0.015, 0.0, -0.01), Color(0.05, 0.02, -0.05), 0.10],
	"cine": [Color(-0.025, 0.012, 0.035), Color(0.045, 0.012, -0.04), 0.25],
}
const NOCHE = [Color(-0.02, -0.004, 0.035), Color(0.02, 0.005, -0.015), 0.0]

static var _cache := {}

static func color(c: Color, look: String, noche: bool) -> Color:
	var r = c
	for p in ([LOOKS[look]] if LOOKS.has(look) else []) + ([NOCHE] if noche else []):
		var l = r.get_luminance()
		# Los tintes se anulan en negro y blanco puros: el gris no se ensucia en los extremos
		var s = p[0] * (4.0 * l * (1.0 - l) * (1.0 - l)); var h = p[1] * (4.0 * l * l * (1.0 - l))
		r = Color(r.r + s.r + h.r, r.g + s.g + h.g, r.b + s.b + h.b)
		for i in 3: r[i] = lerpf(clampf(r[i], 0, 1), smoothstep(0.0, 1.0, r[i]), p[2])
	return Color(r.r, r.g, r.b)

## null = sin cambios (look neutro de dia).
static func textura(look: String, noche: bool) -> Texture3D:
	if not noche and not LOOKS.has(look): return null
	var clave = look + ("*" if noche else "")
	if not _cache.has(clave):
		var capas: Array[Image] = []
		for b in N:
			var img = Image.create(N, N, false, Image.FORMAT_RGB8)
			for g in N: for r in N: img.set_pixel(r, g, color(Color(r, g, b) / float(N - 1), look, noche))
			capas.append(img)
		var t = ImageTexture3D.new(); t.create(Image.FORMAT_RGB8, N, N, N, false, capas); _cache[clave] = t
	return _cache[clave]

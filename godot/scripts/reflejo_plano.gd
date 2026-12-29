extends Node3D
## Reflejos planos de verdad (Godot no los trae): una segunda camara, reflejada
## bajo el plano del agua, pinta el pueblo en una textura HDR que luego leen el
## lago y los charcos. A diferencia del SSR, refleja tambien lo que queda fuera
## de la pantalla. Cuesta volver a dibujar la escena: solo PC, y se apaga solo
## cuando no hay agua a la vista.

const ALTURA := 0.06         # plano comun del lago y los charcos
const CAPA_SIN_REFLEJO := 2  # suelo, carteles... lo que el espejo no debe pintar
const ESCALA = {"media": 0.5, "alta": 0.75}

var calidad := "no"
var _vista: SubViewport
var _cam: Camera3D
var _ent := Environment.new()
var _principal: Camera3D
var _entorno: Environment
var _hay_agua := false

func _init() -> void:
	process_priority = 100   # su _process va despues de que camara.gd mueva la camara

func configurar(q: String) -> void:
	calidad = q if ESCALA.has(q) else "no"
	if calidad == "no":
		if _vista: _vista.queue_free(); _vista = null; _cam = null
		return
	if _vista: return
	_vista = SubViewport.new(); _vista.use_hdr_2d = true   # lineal y sin recortar los brillos
	_vista.positional_shadow_atlas_size = 0; _vista.mesh_lod_threshold = 4.0
	_vista.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_cam = Camera3D.new(); _cam.cull_mask = 0xFFFFF & ~CAPA_SIN_REFLEJO; _cam.environment = _ent
	_vista.add_child(_cam); add_child(_vista)

func textura() -> Texture2D:
	return _vista.get_texture() if _vista else null

## Copia el cielo y la luz ambiente, sin posproceso (eso ya lo hace la imagen final).
func copiar_entorno(e: Environment) -> void:
	_ent.background_mode = e.background_mode; _ent.background_color = e.background_color; _ent.sky = e.sky
	_ent.ambient_light_source = e.ambient_light_source; _ent.ambient_light_color = e.ambient_light_color
	_ent.ambient_light_energy = e.ambient_light_energy; _ent.ambient_light_sky_contribution = e.ambient_light_sky_contribution
	_ent.reflected_light_source = e.reflected_light_source
	_ent.tonemap_mode = Environment.TONE_MAPPER_LINEAR

## Matriz de la camara reflejada en y = ALTURA. El eje X se invierte para que
## siga siendo una rotacion valida; el shader lo deshace leyendo en 1 - x.
static func reflejar(t: Transform3D) -> Transform3D:
	var m = Basis.from_scale(Vector3(1, -1, 1))
	return Transform3D(Basis(m * -t.basis.x, m * t.basis.y, m * t.basis.z), Vector3(t.origin.x, 2.0 * ALTURA - t.origin.y, t.origin.z))

## Guarda que hay que reflejar; la copia de la camara se hace en _process, cuando
## ya se ha movido (si no, el reflejo iria un fotograma por detras al seguir a un Sim).
func preparar(cam: Camera3D, entorno: Environment, hay_agua: bool) -> void:
	_principal = cam; _entorno = entorno; _hay_agua = hay_agua

func _process(_d: float) -> void:
	if _principal: actualizar(_principal, _entorno, _hay_agua)

func actualizar(cam: Camera3D, entorno: Environment, hay_agua: bool) -> void:
	if _vista == null: return
	_vista.render_target_update_mode = SubViewport.UPDATE_ALWAYS if hay_agua else SubViewport.UPDATE_DISABLED
	if not hay_agua: return
	var tam = Vector2i(cam.get_viewport().get_visible_rect().size * cam.get_viewport().get_screen_transform().get_scale() * ESCALA[calidad])
	tam = tam.clamp(Vector2i(64, 64), Vector2i(2560, 1440))
	if _vista.size != tam: _vista.size = tam
	copiar_entorno(entorno)
	_cam.fov = cam.fov; _cam.keep_aspect = cam.keep_aspect; _cam.near = cam.near; _cam.far = cam.far
	_cam.global_transform = reflejar(cam.global_transform.orthonormalized())

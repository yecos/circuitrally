class_name SpeedEffect3D
extends CanvasLayer
## Sensación de velocidad: desenfoque radial hacia el punto de fuga y líneas de
## viento en los bordes. El coche y el centro de la carretera quedan nítidos.
## Solo lee VehicleState y la cámara. Va por debajo del HUD (capa 0).

const START_KMH := 70.0
const FULL_KMH := 170.0

var state: VehicleState
var target: Node3D
var camera: Camera3D
## La escena lo apaga en modo de fluidez.
var enabled := true
var strength := 0.0

var _rect: ColorRect
var _material: ShaderMaterial

func _ready() -> void:
	layer = 0
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform float strength = 0.0;
uniform vec2 focus = vec2(0.5, 0.42);
uniform vec2 car_center = vec2(0.5, 0.72);
uniform vec2 car_radius = vec2(0.14, 0.14);
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
// 0 sobre el coche, 1 lejos de él.
float outside_car(vec2 uv) {
	vec2 d = (uv - car_center) / car_radius;
	return smoothstep(0.85, 1.35, length(d));
}
void fragment() {
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 dir = SCREEN_UV - focus;
	float r = length(dir * vec2(aspect, 1.0));
	float amount = strength * smoothstep(0.14, 0.85, r) * outside_car(SCREEN_UV);
	vec3 base = texture(screen_tex, SCREEN_UV).rgb;
	vec3 sum = base;
	float total = 1.0;
	float jitter = hash(FRAGCOORD.xy);
	for (int i = 0; i < 14; i++) {
		float t = (float(i) + jitter) / 14.0;
		vec2 uv = SCREEN_UV - dir * t * amount * 0.11;
		// No arrastrar los píxeles del coche al fondo.
		float w = outside_car(uv);
		sum += texture(screen_tex, uv).rgb * w;
		total += w;
	}
	vec3 color = sum / total;
	// Líneas de viento: sectores finos que avanzan desde el punto de fuga.
	float angle = atan(dir.y, dir.x * aspect);
	float lane = floor(angle * 38.0);
	float seed = hash(vec2(lane, 3.0));
	float travel = fract(r * (0.9 + seed) - TIME * (1.6 + seed) + seed * 7.0);
	float streak = step(0.80, hash(vec2(lane, floor(TIME * 3.0 + seed * 5.0))))
		* smoothstep(0.0, 0.25, travel) * smoothstep(0.55, 0.25, travel)
		* smoothstep(0.5, 0.0, abs(fract(angle * 38.0) - 0.5) + 0.2);
	float edge = smoothstep(0.42, 0.95, r);
	color += vec3(0.85, 0.92, 1.0) * streak * edge * strength * strength * 0.34;
	color *= 1.0 - smoothstep(0.55, 1.15, r) * strength * 0.16;
	COLOR = vec4(color, 1.0);
}
"""
	_material = ShaderMaterial.new()
	_material.shader = shader
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _material
	_rect.visible = false
	add_child(_rect)

func _process(delta: float) -> void:
	var goal := 0.0
	if enabled and state != null and target != null and camera != null and state.active:
		goal = smoothstep(START_KMH, FULL_KMH, state.speed_kmh)
	strength = lerpf(strength, goal, 1.0 - exp(-4.0 * delta))
	_rect.visible = strength > 0.01
	if not _rect.visible or target == null or camera == null:
		return
	var size := get_viewport().get_visible_rect().size
	var xf := target.get_global_transform_interpolated()
	var forward := -xf.basis.z.normalized()
	var ahead := xf.origin + forward * 60.0
	var body := xf.origin + Vector3.UP * 0.25
	if camera.is_position_behind(ahead) or camera.is_position_behind(body):
		return
	var center := camera.unproject_position(body) / size
	var right := camera.global_transform.basis.x.normalized()
	var half := absf(camera.unproject_position(body + right * 1.25).x / size.x - center.x)
	_material.set_shader_parameter("strength", strength)
	_material.set_shader_parameter("focus", camera.unproject_position(ahead) / size)
	_material.set_shader_parameter("car_center", center)
	_material.set_shader_parameter("car_radius", Vector2(half, half * size.x / size.y * 0.92))

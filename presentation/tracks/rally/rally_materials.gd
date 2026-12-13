class_name RallyMaterials3D
extends RefCounted
## Materiales procedurales de Valle Andino, sin texturas externas. Se crean una vez
## y se comparten entre segmentos. Mateo puede sustituirlos sin tocar las mallas:
## las UV de la calzada van de 0 a 1 a lo ancho y 1 cada 5 m a lo largo.

static var _cache := {}

## Suelta la caché (al liberar el mundo): los materiales viven mientras alguna malla
## los use.
static func clear() -> void:
	_cache.clear()

## Crea todos los materiales en el hilo principal. La caché no admite que dos hilos
## la llenen a la vez: hay que llamarla antes de construir segmentos en hilos.
static func warm_up() -> void:
	for name in ["asphalt", "cobblestone", "gravel"]:
		surface(name)
	shoulder(); terrain(); verge(); water(); concrete(); tunnel_light()
	line("white"); line("yellow")

## Material de cada superficie de la calzada (RallyRouteData.surfaces).
static func surface(name: String) -> Material:
	match name:
		"cobblestone":
			return _cached("cobblestone", _cobblestone)
		"gravel":
			return _cached("gravel", _gravel)
		_:
			return _cached("asphalt", _rally_asphalt)

static func _rally_asphalt() -> Material:
	var mat := WorldMaterials3D.road_material()
	mat.set_shader_parameter("rally_detail",1.0)
	return mat

static func shoulder() -> Material:
	return _cached("shoulder", func() -> Material:
		var mat := _gravel() as ShaderMaterial
		mat.set_shader_parameter("edge_blend", 1.0)
		return mat)

static func terrain() -> Material:
	return _cached("terrain", _terrain)

## La misma hierba del terreno, con una franja de tierra junto al arcén.
## La malla da en UV.x los metros desde el borde del arcén.
static func verge() -> Material:
	return _cached("verge", func() -> Material:
		var mat := _terrain() as ShaderMaterial
		mat.set_shader_parameter("verge", 1.0)
		return mat)

static func water() -> Material:
	return _cached("water", _water)

static func concrete() -> Material:
	return _cached("concrete", _concrete)

static func line(color_name: String) -> Material:
	return _cached("line_" + color_name, func() -> Material: return _line(color_name))

static func tunnel_light() -> Material:
	return _cached("tunnel_light", _tunnel_light)

static func _cached(key: String, factory: Callable) -> Material:
	if _cache.has(key):
		return _cache[key]
	var material: Material = factory.call()
	# Solo el hilo principal llena la caché. Un hilo de streaming que llega tarde
	# (después de clear(), al cerrar) no debe dejar materiales vivos en ella.
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		_cache[key] = material
	return material

const _NOISE := """
float hash21(vec2 p) {
	// Lejos del origen el producto pierde precisión y el ruido forma rayas.
	p = fract(mod(p, 289.0) * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	return noise2(p) * 0.5 + noise2(p * 2.03 + 7.1) * 0.3 + noise2(p * 4.1 + 3.7) * 0.2;
}
"""

static func _shader(code: String) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = code.replace("//NOISE", _NOISE)
	var material := ShaderMaterial.new()
	material.shader = shader
	return material

## Adoquín del pueblo: piedras de 0,22 × 0,14 m en hileras desplazadas.
static func _cobblestone() -> Material:
	return _shader("""
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
//NOISE
void fragment() {
	// UV: 0..1 a lo ancho (≈ 9 m), 1 cada 5 m a lo largo.
	vec2 m = vec2(UV.x * 9.0, UV.y * 5.0) / vec2(0.22, 0.14);
	float row = floor(m.y);
	m.x += hash21(vec2(row, 3.0)) * 0.8;
	vec2 cell = floor(m);
	vec2 f = fract(m);
	float edge = min(min(f.x, 1.0 - f.x) * 0.22, min(f.y, 1.0 - f.y) * 0.14);
	float joint = 1.0 - smoothstep(0.006, 0.02, edge);
	// Las juntas se funden a lo lejos para evitar el muaré.
	joint *= 1.0 - smoothstep(0.02, 0.08, fwidth(m.y) * 0.14);
	float tone = hash21(cell);
	// Colores en espacio lineal (0,12 lineal ≈ 0,38 en sRGB).
	vec3 stone = mix(vec3(0.085, 0.080, 0.074), vec3(0.16, 0.15, 0.135), tone);
	stone *= 0.85 + noise2(UV * vec2(40.0, 200.0)) * 0.2;
	vec3 base = mix(stone, vec3(0.10, 0.09, 0.08), joint * 0.85);
	ALBEDO = base * mix(1.0, 0.6, wetness);
	ROUGHNESS = mix(mix(0.82, 0.95, joint), 0.25, wetness);
	NORMAL_MAP = normalize(vec3(0.5, 0.5, 1.0) + vec3(0.0, 0.0, -joint * 0.3));
}
""")

## Grava y tierra compactada: arcenes y tramos sin asfaltar.
static func _gravel() -> Material:
	return _shader("""
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float edge_blend = 0.0;
uniform float base_altitude = 1450.0;
varying vec3 world_pos;
//NOISE
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world_pos.xz;
	float fade = 1.0-smoothstep(0.018,0.11,length(fwidth(p)));
	float grain = mix(0.5, hash21(floor(p*34.0)),fade);
	float stones = smoothstep(0.77, 0.96, noise2(p * 12.0 + 3.0));
	float patches = fbm(p * 0.35);
	vec3 base = mix(vec3(0.085, 0.075, 0.062), vec3(0.15, 0.135, 0.11), patches);
	base *= 0.82 + grain * 0.14 + noise2(p*1.7)*0.19;
	base = mix(base, vec3(0.22, 0.21, 0.19), stones * 0.16 * fade);
	// Metros fuera del borde del asfalto (calzada de unos 9 m).
	float out_m = max(0.0, abs(UV.x - 0.5) - 0.5) * 9.0;
	float ragged = out_m + (noise2(p * 1.3) - 0.5) * 0.9 + (noise2(p * 0.17) - 0.5) * 0.8;
	float weeds = smoothstep(0.62, 1.05, ragged) * edge_blend;
	float alt = smoothstep(2050.0, 2250.0, world_pos.y + base_altitude);
	weeds *= smoothstep(0.25, 0.6, noise2(p * 0.45 + 9.0)) * 0.9;
	base = mix(base, mix(vec3(0.070, 0.095, 0.030), vec3(0.17, 0.145, 0.060), alt) * (0.7 + noise2(p * 7.0) * 0.6 * fade + 0.3 * (1.0 - fade)), weeds);
	ALBEDO = base * mix(1.0, 0.62, wetness);
	ROUGHNESS = mix(0.96, 0.4, wetness);
}
""")

## Terreno: hierba según la altitud (cafetal templado abajo, páramo arriba),
## tierra y roca en las pendientes fuertes (taludes y muros).
static func _terrain() -> Material:
	return _shader("""
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 grass_low : source_color = vec4(0.14, 0.27, 0.17, 1.0);
uniform vec4 grass_mid : source_color = vec4(0.33, 0.42, 0.19, 1.0);
uniform vec4 paramo : source_color = vec4(0.66, 0.52, 0.24, 1.0);
uniform vec4 earth : source_color = vec4(0.31, 0.25, 0.18, 1.0);
uniform vec4 rock : source_color = vec4(0.36, 0.35, 0.33, 1.0);
uniform float base_altitude = 1450.0;
uniform float paramo_start = 2050.0;
uniform float paramo_full = 2250.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float verge = 0.0;
varying vec3 world_pos;
varying vec3 world_normal;
//NOISE
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec2 p = world_pos.xz;
	float large = fbm(p * 0.004);
	float mid = fbm(p * 0.05);
	float fine = noise2(p * 1.7);
	float alt = smoothstep(paramo_start, paramo_full, world_pos.y + base_altitude + (large - 0.5) * 120.0);
	vec3 grass = mix(grass_low.rgb, grass_mid.rgb, large);
	grass = mix(grass, paramo.rgb, alt);
	float ground_patch = fbm(p * 0.23);
	// Clusters of canopy and grass at several world scales; visible in distant hills.
	float woodland = smoothstep(0.37,0.65,fbm(p*0.018+vec2(41.0,17.0)))*(1.0-alt);
	float crowns = fbm(p*0.26+vec2(12.0,9.0));
	grass = mix(grass,grass*vec3(0.47,0.65,0.51),woodland*0.83);
	grass *= 0.63 + mid*0.38 + ground_patch*0.28 + fine*0.14 + woodland*crowns*0.22;
	float grain_fade=1.0-smoothstep(0.06,0.30,max(length(dFdx(p)),length(dFdy(p))));
	grass *= 1.0+(noise2(p*13.0)-0.5)*0.30*grain_fade;
	grass = mix(grass, earth.rgb * 0.76, smoothstep(0.69,0.84,ground_patch)*0.32);
	// Pendiente de la cara real (no la normal suavizada): los muros de los taludes
	// son roca aunque sus vértices compartan normal con la parte llana.
	vec3 face = normalize(cross(dFdy(world_pos), dFdx(world_pos)));
	// La cara solo manda en los muros; en el resto se usa la normal suavizada para
	// que no se dibujen los triángulos de la malla.
	float wall = 1.0 - smoothstep(0.35, 0.6, abs(face.y));
	float slope = 1.0 - clamp(mix(world_normal.y, abs(face.y), wall), 0.0, 1.0);
	float to_earth = smoothstep(0.24, 0.49, slope + (mid - 0.5) * 0.12);
	// Eroded banks: break up triangulated slope boundaries with exposed strata.
	float exposure = slope + (mid-0.5)*0.35 + (ground_patch-0.5)*0.26;
	float to_rock = smoothstep(0.245, 0.52, exposure + (fine-0.5)*0.14);
	// Three-axis sampling keeps tall cliffs from stretching the XZ noise.
	vec3 weights = pow(abs(face), vec3(3.0));
	weights /= max(0.001, weights.x + weights.y + weights.z);
	float stone = fbm(world_pos.yz * 0.8)*weights.x + fbm(world_pos.xz * 0.8)*weights.y + fbm(world_pos.xy * 0.8)*weights.z;
	float strata = noise2(vec2(p.x*0.14+p.y*0.10,world_pos.y*1.3));
	vec3 cliff = mix(rock.rgb*0.62, rock.rgb*1.18, smoothstep(0.18,0.82,stone));
	float fracture=1.0-smoothstep(0.018,0.075,abs(fract(world_pos.y*0.64+fbm(p*0.24)*1.8)-0.5));
	cliff *= (0.64 + strata*0.62)*(1.0-fracture*0.37);
	cliff = mix(cliff, grass*0.66, smoothstep(0.42,0.76,mid + 0.26*stone - 0.42*slope));
	grass *= mix(vec3(0.55,0.69,0.75),vec3(1.09,1.04,0.96),smoothstep(0.25,0.66,large));
	vec3 base = mix(grass, earth.rgb * (0.48 + stone * 0.78), to_earth);
	base = mix(base, cliff, to_rock);
	// Taludes: regueros de erosión que bajan por la pendiente, estratos, calvas de
	// tierra y matas, todo deformado para que no se repita.
	float bank = smoothstep(0.07, 0.24, slope) * (1.0 - to_rock * 0.7);
	float warp = fbm(p * 0.11);
	float along = world_pos.x * 0.83 + world_pos.z * 0.56 + warp * 7.0;
	float gully = smoothstep(0.54, 0.80, noise2(vec2(along * 0.75, world_pos.y * 0.12)));
	float scar = smoothstep(0.52, 0.70, fbm(vec2(along * 0.16, world_pos.y * 0.45 + warp * 2.0)));
	float tuft = noise2(p * 2.6 + vec2(world_pos.y * 2.1));
	float bed = noise2(vec2(along * 0.05, world_pos.y * 2.2 + warp * 3.0));
	vec3 soil = mix(earth.rgb * vec3(1.12, 0.92, 0.72), earth.rgb * vec3(0.62, 0.60, 0.58), bed);
	soil = mix(soil, paramo.rgb * 0.55, alt * 0.5);
	base = mix(base, soil, bank * max(scar * 0.62, gully * 0.35));
	base *= 1.0 + bank * (tuft - 0.5) * 0.55 * grain_fade;
	// Cuneta: tierra suelta junto al arcén, con el borde mordido por la hierba.
	if (verge > 0.5) {
		float reach = UV.x + (fbm(p * 0.55) - 0.5) * 2.4 + (noise2(p * 3.1) - 0.5) * 0.5 * grain_fade;
		float dirt = 1.0 - smoothstep(0.45, 1.15, reach);
		vec3 loose = mix(vec3(0.075, 0.062, 0.045), vec3(0.16, 0.135, 0.095), noise2(p * 0.8));
		loose *= 0.85 + noise2(p * 11.0) * 0.3 * grain_fade;
		base = mix(base, loose, dirt);
		base *= 1.0 - 0.28 * exp(-pow((reach - 1.55) * 1.8, 2.0));
	}
	// Warm ridges and cool hollows under broad cloud shadows.
	float cloud = smoothstep(0.27,0.70,noise2(p*0.0021+4.1-vec2(0.0082,0.0057)*TIME));
	base *= mix(vec3(0.66,0.76,0.86),vec3(1.04,1.02,0.96),cloud);
	// A lo lejos: manchas de bosque y barrancos grandes para dar volumen, y un
	// velo azulado que separa las cordilleras entre sí.
	float far = smoothstep(350.0, 1400.0, length(VERTEX));
	if (far > 0.0) {
		float ravine = fbm(vec2(p.x + p.y * 0.35, p.y - world_pos.y * 2.2) * 0.0085);
		float forest = smoothstep(0.42, 0.62, fbm(p * 0.0045 + vec2(world_pos.y * 0.006))) * (1.0 - alt * 0.7);
		base = mix(base, base * vec3(0.42, 0.55, 0.52), forest * far);
		base *= mix(1.0, 0.55 + ravine * 0.9, far);
		base = mix(base, vec3(0.085, 0.145, 0.22), smoothstep(1400.0, 5000.0, length(VERTEX)) * 0.4);
	}
	ALBEDO = base * mix(1.0, 0.7, wetness);
	ROUGHNESS = mix(mix(0.92, 0.72+stone*0.21, to_rock), 0.45, wetness);
}
""")

static func _water() -> Material:
	return _shader("""
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
varying vec3 world_pos;
//NOISE
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float ripple = noise2(world_pos.xz * 0.6 + vec2(TIME * 0.4, TIME * 0.25));
	vec3 deep = vec3(0.04, 0.12, 0.13);
	vec3 silt = vec3(0.17, 0.20, 0.15);
	ALBEDO = mix(deep, silt, 0.2 + ripple * 0.15);
	METALLIC = 0.1;
	ROUGHNESS = 0.08 + ripple * 0.1;
	SPECULAR = 0.6;
	NORMAL_MAP = normalize(vec3(0.5 + (ripple - 0.5) * 0.3, 0.5, 1.0));
}
""")

static func _concrete() -> Material:
	return _shader("""
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
varying vec3 world_pos;
//NOISE
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 p = world_pos;
	float stain = fbm(vec2(p.x + p.z, p.y) * 0.4);
	float speck = hash21(floor(vec2(p.x + p.z, p.y) * 30.0));
	vec3 base = vec3(0.24, 0.235, 0.22) * (0.8 + stain * 0.25 + speck * 0.05);
	base = mix(base, vec3(0.14, 0.15, 0.12), smoothstep(0.7, 0.9, stain) * 0.4);
	ALBEDO = base;
	ROUGHNESS = 0.9;
}
""")

static func _line(color_name: String) -> Material:
	var material := _shader("""
shader_type spatial;
uniform vec4 pigment : source_color;
varying vec2 metres;
//NOISE
void vertex() {
	metres = (MODEL_MATRIX*vec4(VERTEX,1.0)).xz;
}
void fragment() {
	float fade = 1.0-smoothstep(0.025,0.12,length(fwidth(metres)));
	float age = noise2(metres*1.8);
	float chips = smoothstep(0.60,0.89,noise2(metres*19.0)+0.25*age);
	float wear = 0.05+0.10*age+0.08*chips*fade;
	ALBEDO = mix(pigment.rgb,vec3(0.025,0.027,0.030),wear);
	ROUGHNESS = 0.59+0.32*wear;
}
""")
	material.set_shader_parameter("pigment",Color("#f2f0e6") if color_name == "white" else Color("#e8b521"))
	return material

static func _tunnel_light() -> Material:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#fff2d6")
	material.emission_enabled = true
	material.emission = Color("#ffe2a8")
	material.emission_energy_multiplier = 3.0
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material

extends RefCounted
## Valle Andino: continuous, restrained cinematic art direction. Visual only.
## Six palettes are blended over 300 metres on either side of each boundary.
const PROFILES := [
	{"sky":"#447da7","horizon":"#a5c4d7","sun":"#ffe0ab","fog":"#cbd9d8","energy":1.48,"ambient":0.58,"density":0.00025,"saturation":1.10,"contrast":1.10},
	{"sky":"#387a9c","horizon":"#c8d8bf","sun":"#ffdfaa","fog":"#cad8cc","energy":1.85,"ambient":0.56,"density":0.00030,"saturation":1.12,"contrast":1.10},
	{"sky":"#386d9b","horizon":"#c6d7e1","sun":"#ffddb0","fog":"#c0d3df","energy":1.70,"ambient":0.53,"density":0.00042,"saturation":1.03,"contrast":1.10},
	{"sky":"#7398ac","horizon":"#d5e2dd","sun":"#e9e9cf","fog":"#c4d5d7","energy":1.18,"ambient":0.68,"density":0.00072,"saturation":0.96,"contrast":1.04},
	{"sky":"#426d91","horizon":"#d5cbb3","sun":"#ffd6a0","fog":"#c2cdd0","energy":1.62,"ambient":0.54,"density":0.00047,"saturation":1.04,"contrast":1.12},
	{"sky":"#366b86","horizon":"#c3d6c3","sun":"#ffdfa6","fog":"#aebfb5","energy":1.46,"ambient":0.59,"density":0.00053,"saturation":1.09,"contrast":1.08},
]
enum LightMode { DAY, SUNSET, OVERCAST }
const NAMES := ["Día","Atardecer","Nublado"]
var mode := LightMode.DAY
var env: Environment
var sky: ProceduralSkyMaterial
var cloud_sky: ShaderMaterial
var sun: DirectionalLight3D
var fill: DirectionalLight3D
var last_profile := {}

func attach(rig: Node3D) -> void:
	env = (rig.get_node("PremiumEnvironment") as WorldEnvironment).environment
	sky = env.sky.sky_material as ProceduralSkyMaterial
	cloud_sky = ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = """
shader_type sky;
uniform vec4 zenith : source_color = vec4(0.18,0.42,0.68,1.0);
uniform vec4 horizon : source_color = vec4(0.65,0.77,0.85,1.0);
uniform vec4 cloud_tint : source_color = vec4(1.0);
uniform float cloud_cover = 0.47;
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float n(vec2 p){vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);}
float fbm(vec2 p){return 0.52*n(p)+0.26*n(p*2.03)+0.13*n(p*4.07)+0.065*n(p*8.13)+0.025*n(p*17.0);}
void sky(){
	vec3 v=EYEDIR;
	float h=max(v.y,0.0);
	vec3 base=mix(horizon.rgb,zenith.rgb,smoothstep(0.0,0.38,h));
	vec2 p=v.xz/(h+0.18)*2.1+vec2(4.0,2.0);
	float q=fbm(p+vec2(fbm(p*0.65),fbm(p*0.65+5.0))*1.9);
	// Jirones: el detalle fino muerde los bordes y las nubes se funden en la calima.
	q+=(fbm(p*5.3+7.0)-0.5)*0.16;
	float a=smoothstep(cloud_cover-0.02,cloud_cover+0.30,q)*smoothstep(0.02,0.24,h);
	float light=clamp(0.62+2.0*(q-fbm(p+vec2(0.12,-0.09))),0.55,1.0);
	vec3 cloud=mix(vec3(0.50,0.57,0.65),vec3(1.0,0.97,0.90),light);
	base=mix(base,cloud*cloud_tint.rgb,a*0.96);
	// Reflections below the horizon pick up the valley floor instead of white sky.
	float ground = smoothstep(0.0, 0.21, -v.y);
	vec3 earth = mix(vec3(0.11,0.14,0.10),vec3(0.045,0.046,0.05),abs(v.y));
	COLOR=mix(base,earth,ground);
}
"""
	cloud_sky.shader=shader
	env.sky.sky_material=cloud_sky
	env.sky.process_mode=Sky.PROCESS_MODE_INCREMENTAL
	sun = rig.get_node("Sun") as DirectionalLight3D
	fill = rig.get_node("SkyFill") as DirectionalLight3D
	# Warm side light, consistent across the stage; avoid sector-to-sector shadow jumps.
	sun.rotation_degrees = Vector3(-36.0,-54.0,0.0)
	sun.directional_shadow_max_distance = 180.0
	sun.shadow_blur = 1.15
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.88
	env.ambient_light_sky_contribution = 0.76
	env.ambient_light_color = Color("#adc6e1")
	env.ssao_intensity = 1.65
	env.ssao_radius = 1.15
	env.glow_intensity = 0.22
	env.glow_bloom = 0.025
	# Distant atmospheric depth without a dense blanket around the car.
	env.volumetric_fog_enabled = false
	# La calima toma el color del cielo: las cordilleras no se vuelven blancas.
	env.fog_aerial_perspective = 0.3

static func profile_at(data: RallyRouteData,d: float) -> Dictionary:
	var idx := clampi(int(data.sector_at(d).id)-1,0,PROFILES.size()-1)
	var lo := idx
	var hi := idx
	var t := 0.0
	for i in range(1,data.sectors.size()):
		var boundary := float(data.sectors[i].start)
		if absf(d-boundary)<=300.0:
			lo=i-1
			hi=i
			t=smoothstep(boundary-300.0,boundary+300.0,d)
			break
	var a: Dictionary = PROFILES[lo]
	var b: Dictionary = PROFILES[hi]
	var p := {}
	for key in a:
		p[key]=Color(a[key]).lerp(Color(b[key]),t) if a[key] is String else lerpf(float(a[key]),float(b[key]),t)
	p.cloud_cover = lerpf(0.49,0.36,clampf((float(p.density)-0.00025)/0.00085,0.0,1.0))
	p.density *= 1.05
	p.ambient *= 1.12
	p.contrast -= 0.025
	return p

func apply(data: RallyRouteData,d: float,weight: float=1.0) -> void:
	if env==null:
		return
	var p := profile_at(data,d)
	# The sector palette stays continuous when cycling lighting conditions.
	p.angle = -36.0
	match mode:
		LightMode.SUNSET:
			p.angle = -16.0
			p.sun = Color("#ffae63")
			p.sky = p.sky.lerp(Color("#674f89"),0.62)
			p.horizon = Color("#ffad77")
			p.fog = Color("#eab19c")
			p.ambient *= 0.80
			p.energy *= 1.22
			p.density *= 1.25
			p.cloud_cover = 0.52
		LightMode.OVERCAST:
			p.angle = -52.0
			p.sky = Color("#607887")
			p.horizon = Color("#bac9cb")
			p.fog = Color("#a4bbc7")
			p.sun = Color("#dae8ff")
			p.energy *= 0.32
			p.ambient *= 1.22
			p.saturation *= 0.87
			p.density *= 1.75
			p.cloud_cover = 0.29
	if p==last_profile:
		return
	last_profile=p
	sun.rotation_degrees = Vector3(p.angle,-54.0,0.0)
	cloud_sky.set_shader_parameter("cloud_tint", [Color.WHITE, Color("#ffb888"), Color("#acbcca")][mode])
	cloud_sky.set_shader_parameter("zenith",p.sky)
	cloud_sky.set_shader_parameter("horizon",p.horizon)
	cloud_sky.set_shader_parameter("cloud_cover",p.cloud_cover)
	sun.light_color=sun.light_color.lerp(p.sun,weight)
	sun.light_energy=lerpf(sun.light_energy,p.energy,weight)
	env.ambient_light_energy=lerpf(env.ambient_light_energy,p.ambient,weight)
	env.fog_light_color=env.fog_light_color.lerp(p.fog,weight)
	env.fog_density=lerpf(env.fog_density,p.density,weight)
	env.adjustment_saturation=lerpf(env.adjustment_saturation,p.saturation,weight)
	env.adjustment_contrast=lerpf(env.adjustment_contrast,p.contrast,weight)
	fill.light_energy=0.19

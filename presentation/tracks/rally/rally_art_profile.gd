extends RefCounted
## Valle Andino: continuous, restrained cinematic art direction. Visual only.
## Six palettes are blended over 300 metres on either side of each boundary.
const PROFILES := [
	{"sky":"#447da7","horizon":"#e4d2b4","sun":"#ffe0ab","fog":"#cbd9d8","energy":1.8,"ambient":0.58,"density":0.00025,"saturation":1.10,"contrast":1.10},
	{"sky":"#387a9c","horizon":"#c8d8bf","sun":"#ffdfaa","fog":"#cad8cc","energy":1.85,"ambient":0.56,"density":0.00030,"saturation":1.12,"contrast":1.10},
	{"sky":"#386d9b","horizon":"#c6d7e1","sun":"#ffddb0","fog":"#c0d3df","energy":1.70,"ambient":0.53,"density":0.00042,"saturation":1.03,"contrast":1.10},
	{"sky":"#7398ac","horizon":"#d5e2dd","sun":"#e9e9cf","fog":"#c4d5d7","energy":1.18,"ambient":0.68,"density":0.0011,"saturation":0.91,"contrast":1.04},
	{"sky":"#426d91","horizon":"#d5cbb3","sun":"#ffd6a0","fog":"#c2cdd0","energy":1.62,"ambient":0.54,"density":0.00047,"saturation":1.04,"contrast":1.12},
	{"sky":"#366b86","horizon":"#c3d6c3","sun":"#ffdfa6","fog":"#aebfb5","energy":1.46,"ambient":0.59,"density":0.00053,"saturation":1.09,"contrast":1.08},
]
var env: Environment
var sky: ProceduralSkyMaterial
var sun: DirectionalLight3D
var fill: DirectionalLight3D
var last_profile := {}

func attach(rig: Node3D) -> void:
	env = (rig.get_node("PremiumEnvironment") as WorldEnvironment).environment
	sky = env.sky.sky_material as ProceduralSkyMaterial
	sun = rig.get_node("Sun") as DirectionalLight3D
	fill = rig.get_node("SkyFill") as DirectionalLight3D
	# Warm side light, consistent across the stage; avoid sector-to-sector shadow jumps.
	sun.rotation_degrees = Vector3(-36.0,-54.0,0.0)
	sun.directional_shadow_max_distance = 180.0
	sun.shadow_blur = 1.15
	env.tonemap_exposure = 1.05
	env.glow_intensity = 0.22
	env.glow_bloom = 0.025
	# Distant atmospheric depth without a dense blanket around the car.
	env.volumetric_fog_enabled = false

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
	return p

func apply(data: RallyRouteData,d: float,weight: float=1.0) -> void:
	if env==null:
		return
	var p := profile_at(data,d)
	if p==last_profile:
		return
	last_profile=p
	sky.sky_top_color=sky.sky_top_color.lerp(p.sky,weight)
	sky.sky_horizon_color=sky.sky_horizon_color.lerp(p.horizon,weight)
	sky.ground_horizon_color=sky.ground_horizon_color.lerp(p.fog,weight)
	sun.light_color=sun.light_color.lerp(p.sun,weight)
	sun.light_energy=lerpf(sun.light_energy,p.energy,weight)
	env.ambient_light_energy=lerpf(env.ambient_light_energy,p.ambient,weight)
	env.fog_light_color=env.fog_light_color.lerp(p.fog,weight)
	env.fog_density=lerpf(env.fog_density,p.density,weight)
	env.adjustment_saturation=lerpf(env.adjustment_saturation,p.saturation,weight)
	env.adjustment_contrast=lerpf(env.adjustment_contrast,p.contrast,weight)
	fill.light_energy=0.20

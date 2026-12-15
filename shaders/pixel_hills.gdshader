shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D meadow : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D earth : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D granite : source_color, filter_nearest_mipmap, repeat_enable;
varying vec3 point;
varying vec3 norm;
uniform sampler2D clearing_mask : filter_linear, repeat_disable;
uniform sampler2D market_paving : source_color, filter_nearest_mipmap, repeat_disable;
uniform sampler2D south_paving : source_color, filter_nearest_mipmap, repeat_disable;

void vertex(){
	point=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	norm=MODEL_NORMAL_MATRIX*NORMAL;
}

void fragment(){
	vec3 n=normalize(norm);
	vec2 map_uv=vec2(
		((point.x+48.0)*(111.0/110.0)+0.5)/112.0,
		((point.z+38.0)*(147.0/146.0)+0.5)/148.0
	);
	vec3 splat=texture(clearing_mask,map_uv).rgb;
	vec2 grid=floor(point.xz*32.0)/32.0;
	float hill = sin(grid.x*0.33+grid.y*0.49)+sin(grid.x*0.86-grid.y*0.26)+0.44*sin(grid.y*2.51+grid.x*1.83);
	// Crisp 16-bit highland meadow turf & wildflowers (meadow_turf_pixel.png)
	vec3 grass=texture(meadow,point.xz/6.2,-0.35).rgb;
	vec3 dirt=texture(earth,point.xz/4.0,-0.25).rgb;
	float fleck=grass.g-0.22;
	float steep=1.0-smoothstep(0.54,0.84,n.y+hill*0.045);
	float stone=max(splat.b*(0.42+0.12*hill),steep);
	float path=smoothstep(0.12,0.85,splat.r+hill*0.092-fleck*0.95);
	float apron=length((grid-vec2(5.0,32.0))/vec2(23.5,11.8));
	float village=1.0-smoothstep(0.55,1.02,apron+hill*0.08+fleck*0.48);
	path=max(path,village*0.84);
	// Subtle stepped Wandering-Sword sunlight patches across rolling hills
	vec3 shade=mix(vec3(0.68,0.84,0.84),vec3(1.14,1.12,0.92),clamp(0.48+floor(hill*2.2)*0.12,0.0,1.0));
	vec3 base=mix(grass*shade,dirt*vec3(0.93,0.95,0.97),path);
	// Crisp 16-bit stratified granite crags on steep mountain slopes (cliff_strata_pixel.png)
	vec3 w=n*n; w*=w; w/=max(dot(w,vec3(1.0)),0.001);
	vec3 p=point/5.4;
	vec3 rock=texture(granite,p.zy,-0.30).rgb*w.x+texture(granite,p.xz,-0.30).rgb*w.y+texture(granite,p.xy,-0.30).rgb*w.z;
	vec3 painted=mix(base,rock*vec3(0.86,0.91,0.94),stone);
	// Wet mossy riverbanks & sunlit cobblestone riverbed below Y = -8.22 (South Suburb Jade Stream!)
	if (point.z > 44.0 && point.y < -8.12) {
		float wet = smoothstep(-8.15, -8.82, point.y);
		float cob = sin(grid.x * 5.2 + sin(grid.y * 4.8)) * cos(grid.y * 5.6 - grid.x * 3.1);
		vec3 pebble_bed = mix(vec3(0.24, 0.34, 0.31), vec3(0.44, 0.50, 0.43), smoothstep(-0.35, 0.45, cob));
		painted = mix(painted, mix(painted * vec3(0.62, 0.72, 0.66), pebble_bed, 0.68), wet);
	}
	// The town street & square live on one continuous ground surface (X in [-20, 30], Z in [16, 48] at 48 px/m).
	vec2 street_uv=(point.xz-vec2(-20.0,16.0))/vec2(50.0,32.0);
	vec4 paving=texture(market_paving,street_uv,-0.25);
	painted=mix(painted,paving.rgb,paving.a*smoothstep(0.72,0.96,n.y));
	// Qinglan South Suburb weathered bluestone & country dirt paths (X in [-20, 28], Z in [41.5, 85.5] at 32 px/m).
	vec2 south_uv=(point.xz-vec2(-20.0,41.5))/vec2(48.0,44.0);
	if (south_uv.x >= 0.0 && south_uv.x <= 1.0 && south_uv.y >= 0.0 && south_uv.y <= 1.0 && point.y > -8.40) {
		vec4 spav=texture(south_paving,south_uv,-0.25);
		painted=mix(painted,spav.rgb,spav.a*smoothstep(0.68,0.95,n.y));
	}
	// Painterly layered Xianxia distant ridges with crisp ink-jade contour tiers & atmospheric depth
	float dist=length(CAMERA_POSITION_WORLD-point);
	float far_mix=smoothstep(48.0,108.0,dist);
	float contour=n.y*0.85+hill*0.18+point.y*0.036;
	float layer=clamp(floor(contour*6.0)/6.0,0.0,1.0);
	vec3 ridge_shadow=vec3(0.068,0.135,0.168);
	vec3 ridge_mid=vec3(0.145,0.255,0.225);
	vec3 ridge_lit=vec3(0.245,0.345,0.240);
	vec3 ridge=layer<0.5 ? mix(ridge_shadow,ridge_mid,layer*2.0) : mix(ridge_mid,ridge_lit,(layer-0.5)*2.0);
	// Keep subtle hillside grass/rock micro-pattern alive even on distant ridges so hills never turn plastic-smooth!
	ridge *= mix(0.84, 1.12, clamp(dot(painted, vec3(0.3, 0.5, 0.2)) * 2.2, 0.0, 1.0));
	ALBEDO=mix(painted,ridge,0.70*far_mix);
	ROUGHNESS=0.95;
}

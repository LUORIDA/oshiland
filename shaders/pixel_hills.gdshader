shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform sampler2D meadow : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D earth : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D granite : source_color, filter_nearest_mipmap, repeat_enable;
varying vec3 point;
varying vec3 norm;
uniform sampler2D clearing_mask : filter_linear, repeat_disable;
uniform sampler2D market_paving : source_color, filter_nearest_mipmap, repeat_disable;

void vertex(){
	point=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	norm=MODEL_NORMAL_MATRIX*NORMAL;
}

void fragment(){
	vec3 n=normalize(norm);
	vec2 map_uv=((point.xz+vec2(48.0,38.0))*(111.0/110.0)+0.5)/112.0;
	vec3 splat=texture(clearing_mask,map_uv).rgb;
	vec2 grid=floor(point.xz*32.0)/32.0;
	float hill = sin(grid.x*0.33+grid.y*0.49)+sin(grid.x*0.86-grid.y*0.26)+0.44*sin(grid.y*2.51+grid.x*1.83);
	vec3 grass=texture(meadow,point.xz/8.0,-0.32).rgb;
	vec3 dirt=texture(earth,point.xz/4.0,-0.2).rgb;
	float fleck=grass.g-0.18;
	float steep=1.0-smoothstep(0.56,0.86,n.y+hill*0.04);
	float stone=max(splat.b*(0.40+0.12*hill),steep);
	float path=smoothstep(0.12,0.85,splat.r+hill*0.092-fleck*1.15);
	float apron=length((grid-vec2(5.0,32.0))/vec2(23.5,11.8));
	float village=1.0-smoothstep(0.55,1.02,apron+hill*0.08+fleck*0.55);
	path=max(path,village*0.84);
	vec3 shade=mix(vec3(0.60,0.80,0.84),vec3(1.18,1.14,0.88),clamp(0.45+floor(hill*2.0)*0.14,0.0,1.0));
	vec3 base=mix(grass*shade,dirt*vec3(0.93,0.95,0.97),path);
	vec3 w=n*n; w*=w; w/=max(dot(w,vec3(1.0)),0.001);
	vec3 p=point/5.0;
	vec3 rock=texture(granite,p.zy).rgb*w.x+texture(granite,p.xz).rgb*w.y+texture(granite,p.xy).rgb*w.z;
	vec3 painted=mix(base,rock*vec3(0.82,0.88,0.93),stone);
	// The town street & square live on one continuous ground surface (X in [-20, 30], Z in [16, 48] at 48 px/m).
	vec2 street_uv=(point.xz-vec2(-20.0,16.0))/vec2(50.0,32.0);
	vec4 paving=texture(market_paving,street_uv,-0.25);
	painted=mix(painted,paving.rgb,paving.a*smoothstep(0.72,0.96,n.y));
	// Softer, cooler ridges beyond the near grass. Remains explorable in flight.
	float far_mix=smoothstep(31.0,72.0,length(CAMERA_POSITION_WORLD-point));
	float layer=clamp(floor((n.y+hill*0.16+point.y*0.032)*5.0)/5.0,0.0,1.0);
	vec3 ridge=mix(vec3(0.064,0.132,0.155),vec3(0.19,0.29,0.23),layer);
	ALBEDO=mix(painted,ridge,0.77*far_mix);
	ROUGHNESS=0.95;
}

shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform vec4 deep : source_color;
uniform vec4 middle : source_color;
uniform vec4 light_leaf : source_color;
uniform float sway=0.03;
uniform vec3 color_weight=vec3(1.0,0.0,0.0);
uniform float lift=0.0;
uniform sampler2D sprig : source_color, filter_nearest_mipmap, repeat_disable;
uniform bool camphor=false;
varying vec3 position;
varying vec3 dome;
void vertex(){
	position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	dome=normalize((MODELVIEW_MATRIX*vec4(NORMAL,0.0)).xyz);
	float leash=clamp(VERTEX.y*0.25,0.0,1.0);
	float wave=sin(TIME*1.55+position.x*0.65+position.z*0.45)*0.65
		+sin(TIME*3.26+position.y*1.4+position.x*1.2)*0.35;
	VERTEX.x+=sway*leash*wave;
	VERTEX.z+=sway*leash*0.6*cos(TIME*1.31+position.z*0.7);
}
void fragment(){
	// Use original canopy AO and smooth normals on both sides of each cluster.
	float value=dot(COLOR.rgb,color_weight)+lift;
	if(camphor){
		vec4 leaf=texture(sprig,UV,0.18);
		ALPHA=leaf.a;
		ALPHA_SCISSOR_THRESHOLD=0.44;
		value=value*0.67+leaf.g*0.86-0.10;
	}
	vec3 cell=floor(position*24.0)/24.0;
	float patch=sin(cell.x*4.0+cell.z*3.0)+sin(cell.y*6.4-cell.z*5.0+cell.x*3.0);
	float t=clamp(floor((value+0.065*patch)*6.0+0.5)/6.0,0.0,1.0);
	vec3 pigment=mix(deep.rgb,middle.rgb,min(1.0,t*2.0));
	pigment=mix(pigment,light_leaf.rgb,max(0.0,t*2.0-1.0));
	ALBEDO=pigment;
	NORMAL=normalize(dome);
	BACKLIGHT=pigment*0.29;
	ROUGHNESS=0.91;
}

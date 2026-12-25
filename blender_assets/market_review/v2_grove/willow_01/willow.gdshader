shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D bark : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D sprigs : source_color, filter_nearest, repeat_disable;
uniform bool foliage = true;
uniform bool studio = false;
global uniform float weather_rain;
global uniform float weather_snow;
varying vec3 p;
varying vec3 normal_world;

void vertex() {
    p = VERTEX;
    normal_world = normalize(MODEL_NORMAL_MATRIX * NORMAL);
    if (foliage && !studio) {
        // Increasing flex from the attachment to the tip. The attachment stays on its limb.
        vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
        float phase = TIME * 1.63 + .68 * wp.x + .52 * wp.z;
        float wind = (.082 + weather_rain * .046) * UV.y * UV.y;
        VERTEX.x += wind * (sin(phase) + .21 * sin(phase*2.7));
        VERTEX.z += wind * .55 * cos(phase*.87);
    }
}

float grain(vec3 v) {
    vec3 q = fract(v * vec3(.1031,.1137,.1379));
    q += dot(q,q.yzx+19.19);
    return fract((q.x+q.y)*q.z);
}

// Shared swatches give shaded and sunlit sprays coherent bands of colour.
vec3 willow_paint(float v) {
    if (v < .18) { return vec3(.008,.024,.018); }
    if (v < .32) { return vec3(.017,.057,.029); }
    if (v < .45) { return vec3(.036,.092,.036); }
    if (v < .58) { return vec3(.079,.152,.042); }
    if (v < .71) { return vec3(.143,.225,.050); }
    if (v < .83) { return vec3(.222,.29,.049); }
    if (v < .94) { return vec3(.348,.401,.07); }
    return vec3(.478,.498,.10);
}

void fragment() {
    if (studio && p.y < 0.) { discard; }
    vec3 cell = floor(p*58.1);
    float cap = max(0.,normal_world.y);
    vec3 paint;
    if (foliage) {
        // Paired lance-shaped strokes, broken at the tips to separate the
        // silhouettes of long twigs. UV2 holds the tone and swatch offset.
        float rows = floor(11.+UV2.y*8.);
        vec2 size = vec2(19.,rows*7.);
        vec2 pixel = (floor(UV*size)+.5)/size;
        vec4 ink = texture(sprigs,vec2(UV2.y + pixel.x*.24, pixel.y));
        float x = pixel.x*2.-1.;
        float y = pixel.y;
        float side = step(0.,x);
        float reach = abs(x);
        float leaf = y*rows - reach*(.84+.24*UV2.y) + side*.47 + UV2.y*10.;
        float shape = grain(vec3(floor(leaf),UV2.y,side));
        leaf += .145*sin(leaf*2.04+UV2.y*28.);
        float width = .36 + .09*shape - .30*reach*reach;
        float vein = abs(fract(leaf)-.5);
        float center = .12 + .09*(1.-y);
        if (reach>center && (vein>width || y>.98)) { discard; }
        float wash = smoothstep(.25,.55,sqrt(ink.g));
        float stripe = step(.45,fract(leaf));
        float tone = UV2.x + .27*(.48-y) + .028*(p.y-3.8)
                     + .18*wash + .104*stripe + .045*cap + .12*(shape-.5)
                     - .20*reach - .127;
        if (vein>width-.08 && reach>center) { tone-=.12; }
        if (reach<.10) { tone-=.15; }
        paint = willow_paint(tone);
        NORMAL = normalize((VIEW_MATRIX * vec4(0.,1.,0.,0.)).xyz + NORMAL*.17);
    } else {
        vec2 bark_uv = (floor(UV * vec2(88.,94.))+.5)/vec2(88.,94.);
        vec3 wood = texture(bark,bark_uv).rgb;
        float line = sin(bark_uv.x*50.265+bark_uv.y*2.1+.52*sin(bark_uv.y*5.3));
        float key = dot(normal_world,normalize(vec3(-.65,.66,.39)));
        float value = wood.r*2.5 + .14*line + .29*key + .12*grain(floor(cell/2.));
        paint = vec3(.016,.010,.015);
        if (value>.19) { paint = vec3(.053,.029,.024); }
        if (value>.36) { paint = vec3(.115,.057,.030); }
        if (value>.53) { paint = vec3(.222,.106,.049); }
        if (value>.70) { paint = vec3(.359,.197,.087); }
        if (value>.84) { paint = vec3(.494,.293,.125); }
        float moss = step(.45,grain(floor(cell*.20))*.55+.33*grain(floor(cell*.58))) * step(p.y,.51+line*.24);
        paint = mix(paint,willow_paint(.36+.19*key),moss);
        NORMAL = normalize(mix(NORMAL,(VIEW_MATRIX * vec4(0.,1.,0.,0.)).xyz,.66));
    }
    float dust = weather_snow * smoothstep(.22,.9,cap+.27*grain(cell));
    ALBEDO = mix(paint * (1.-.25*weather_rain),vec3(.78,.84,.89),dust);
    ROUGHNESS = .96;
}

shader_type spatial;
render_mode specular_disabled;

uniform sampler2D tile : source_color, filter_nearest_mipmap, repeat_enable;
uniform int kind = 0;
instance uniform float curve_width = 0.0;
// 直梯以最高踏面为局部原点，弯梯由路径提供顶端高度。
instance uniform float top_tread_y = 0.0;
uniform vec3 tint = vec3(1.0);
uniform float emission = 0.0;
global uniform float weather_snow;
global uniform float weather_rain;
varying vec3 p;
varying vec3 n;

void vertex() {
    p = kind == 9 ? (MODEL_MATRIX * vec4(VERTEX,1.)).xyz : VERTEX;
    n = kind == 9 ? normalize(MODEL_NORMAL_MATRIX * NORMAL) : NORMAL;
    // 最高一级连同倒角微沉入平台，避免重叠区域的两种石纹争用深度。
    if (kind == 10 && VERTEX.y >= top_tread_y - 0.04) {
        VERTEX.y -= 0.012;
    }
}

void fragment() {
    // Positions are local metres, so grain stays attached to the turning wheel.
    vec2 wall = vec2(abs(n.x)>abs(n.z) ? p.z : p.x, -p.y);
    vec2 plane = abs(n.y) > 0.65 ? p.xz : wall;
    vec2 uv = plane * (58.1 / 256.0);
    if (kind == 1) {
        uv = vec2(p.x,abs(p.z)) * (58.1 / 256.0);
    } else if (kind == 2) {
        // Fan out over the eight hips. The centre seam lies under a ridge.
        float angle = atan(p.z, p.x);
        float sector = round(angle * 4.0 / PI) * PI / 4.0;
        vec2 dir = vec2(cos(sector),sin(sector));
        uv = vec2(dot(p.xz, vec2(-dir.y,dir.x)), dot(p.xz,dir)) * (58.1 / 256.0);
    } else if (kind == 3) {
        uv.y = clamp((2.82-p.y)/2.56, .015, .984);
        if (p.y > 2.84) uv.y = clamp((5.82-p.y)/3.25,.03,.64);
    } else if (kind == 4) {
        uv = wall * (58.1 / 256.0);
    } else if (kind == 5) {
        uv = p.xz * (58.1 / 256.0);
    } else if (kind == 6) {
        uv = vec2(p.x,atan(p.z,p.y-.30)) * (58.1 / 256.0);
    } else if (kind == 7 && abs(n.y) < .65) {
        uv = wall.yx * (58.1 / 256.0);
    }
    vec3 c = texture(tile, uv).rgb * tint;
    if (kind == 1 || kind == 2) {
        c = c * .58 + vec3(.005, .006, .007);
    } else if (kind == 7) {
        c = c * .70 + vec3(.014,.006,.003);
    } else if (kind == 5) {
        c = mix(c,vec3(.34,.21,.115),.34);
    } else if (kind == 10) {
        // 弯阶沿踏步横向 UV 分石，直阶沿模型横轴，转弯时砖缝随阶面旋转。
        float cross_step = curve_width > 0.0 ? UV.x - curve_width * .5 : p.x;
        float tread_y = floor(p.y * 6.0 + .5);
        vec2 chip_cell = floor(plane * 39.0);
        vec3 q = fract(vec3(chip_cell, tread_y) * vec3(.1031, .1137, .1379));
        q += dot(q, q.yzx + 19.19);
        float chip = fract((q.x + q.y) * q.z);
        float block = cross_step / 1.08 + fract(tread_y * .414) + .22;
        float joint = fract(block + (chip - .5) * .012);
        c = mix(c,vec3(.255,.265,.248),.33);
        c *= (.90 + .17 * fract(floor(block) * .37 + tread_y * .65));
        if (n.y > .65) {
            if (joint < .016 + .014 * step(.87, chip)) c *= .43;
            else if (joint < .042) c *= 1.18;
            float rim = smoothstep(1.06, 1.65, abs(cross_step));
            float damp = texture(tile, floor(p.xz * 16.) / 22.).g;
            if (chip < rim * .28 + rim * damp * .48) c = mix(c, vec3(.115,.148,.042), .68);
        } else {
            c *= .64;
        }
    } else if (kind == 9) {
        c = mix(c,vec3(.285,.266,.219),.32);
    } else if (kind == 8) {
        c = mix(c,vec3(.30,.29,.245),.19);
    } else if (kind == 11) {
        // Weathered mossy riverbank stone steps: darker earthy stone with moss on outer flanks/base & dirt dust at top lip
        vec3 cell = floor(p * 58.1);
        vec3 q = fract(cell * vec3(0.1031, 0.1137, 0.1379));
        q += dot(q, q.yzx + 19.19);
        float h = fract((q.x + q.y) * q.z);
        c = mix(c, vec3(0.155, 0.150, 0.125), 0.36) * (n.y > 0.65 ? 0.94 : 0.58);
        float flank_moss = smoothstep(0.76, 1.18, abs(p.x));
        float low_moss = 1.0 - smoothstep(0.18, 1.05, p.y);
        float moss_mask = clamp((flank_moss * 0.78 + low_moss * 0.42 + (1.0 - step(0.65, n.y)) * 0.18) * smoothstep(0.32, 0.78, h), 0.0, 0.72);
        c = mix(c, vec3(0.088, 0.132, 0.044) * (0.85 + 0.3 * h), moss_mask);
        float dirt_lip = (1.0 - smoothstep(-5.95, -5.15, p.z)) * smoothstep(0.45, 0.85, n.y);
        c = mix(c, vec3(0.24, 0.185, 0.115), dirt_lip * (0.38 + 0.28 * h));
    }
    float up = smoothstep(.42,.90,n.y);
    float frost = weather_snow * up;
    c *= 1.0 - weather_rain * (.06 + .15*up);
    ALBEDO = mix(c,vec3(.76,.79,.84),frost*frost);
    ROUGHNESS = .96 - weather_rain * up * .23;
    EMISSION = c * emission * smoothstep(.17,.65,c.r);
}

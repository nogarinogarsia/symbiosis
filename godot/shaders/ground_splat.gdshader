shader_type spatial;
render_mode unshaded, cull_back, specular_disabled, shadows_disabled;
// 마을 바닥: 잔디 텍스처 위에 흙길 텍스처를 "마스크"로 섞어 그린다 (동숲 느낌의 부드럽고 울퉁불퉁한 길 가장자리).
//  - 마스크(mask)는 월드 좌표(mask_min~mask_max)를 덮는 흑백 그림. 1 = 흙, 0 = 잔디. _build_ground()에서 길·광장 데이터로 그림.
//  - 가장자리: 마스크 값에 칸 단위 잡음을 더해 문턱(edge)에서 자르면 자로 자른 선이 아니라 들쭉날쭉한 경계가 된다.
//  - 색 처리(채도·밝기·안개)는 toon.gdshader의 MeshBasicMaterial 경로와 같다.

global uniform vec3 fog_color;
global uniform float fog_near;
global uniform float fog_far;

uniform sampler2D grass : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D mask : hint_default_black, filter_linear, repeat_disable;
uniform float grass_tile = 7.0;    // 잔디 그림 한 장이 덮는 칸 수
uniform float dirt_tile = 3.2;     // 흙 그림 한 장이 덮는 칸 수
uniform vec2 mask_min = vec2(-45.0, -40.0);
uniform vec2 mask_max = vec2(45.0, 35.0);
uniform float edge = 0.5;          // 이 값보다 크면 흙
uniform float edge_soft = 0.025;   // 경계를 섞는 폭 (작을수록 동숲처럼 또렷한 경계)
uniform float jitter = 0.34;       // 가장자리 들쭉날쭉 세기
uniform float jitter_cells = 1.3;  // 1칸(m)당 잡음 격자 수 (작을수록 큼직하게 울퉁불퉁)
uniform float spots = 0.38;        // 가장자리 근처 잔디 섬·흙 점 세기
uniform float slope_uv = 0.7;      // 비탈에서 무늬 늘어남 방지 (world_view SLOPE_UV)
uniform float tex_saturation = 1.0;
uniform float tex_brightness = 1.0;
uniform bool use_fog = true;

varying vec3 world_pos;
varying float fog_depth;

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// 격자 사이를 부드럽게 이은 값 잡음 (0~1)
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash2(i);
	float b = hash2(i + vec2(1.0, 0.0));
	float c = hash2(i + vec2(0.0, 1.0));
	float d = hash2(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vec3 lin_to_srgb(vec3 c) {
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}
vec3 srgb_to_lin(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

vec3 soften(vec3 rgb) {
	if (tex_saturation == 1.0 && tex_brightness == 1.0) return rgb;
	vec3 s = OUTPUT_IS_SRGB ? rgb : lin_to_srgb(rgb);
	float y = dot(s, vec3(0.299, 0.587, 0.114));
	s = clamp((vec3(y) + (s - vec3(y)) * tex_saturation) * tex_brightness, vec3(0.0), vec3(1.0));
	return OUTPUT_IS_SRGB ? s : srgb_to_lin(s);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec4 mv = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	fog_depth = -mv.z;
}

void fragment() {
	// 비탈에서는 높이만큼 v를 더 펼쳐 세로로 늘어나는 것을 막음 (바닥 메시 UV와 같은 규칙)
	vec2 w = vec2(world_pos.x, -world_pos.z + slope_uv * world_pos.y);
	vec3 g = texture(grass, w / grass_tile).rgb;
	vec3 d = texture(dirt, w / dirt_tile).rgb;
	vec2 muv = (world_pos.xz - mask_min) / (mask_max - mask_min);
	float m = texture(mask, muv).r;
	// 가장자리 잡음: 큰 덩어리 + 잔 떨림
	float n = vnoise(world_pos.xz * jitter_cells) * 0.7 + vnoise(world_pos.xz * jitter_cells * 3.1 + 17.0) * 0.3;
	m += (n - 0.5) * jitter;
	// 가장자리 근처에만 생기는 작은 잔디 섬(길 안쪽)과 흙 점(길 바깥): 동숲 길 타일의 떨어진 조각 느낌
	float s1 = vnoise(world_pos.xz * 2.6 + 41.0);
	float s2 = vnoise(world_pos.xz * 3.4 + 97.0);
	m -= smoothstep(0.74, 0.82, s1) * spots;
	m += smoothstep(0.76, 0.84, s2) * spots;
	float t = smoothstep(edge - edge_soft, edge + edge_soft, m);
	vec3 rgb = mix(soften(g), soften(d), t);
	vec3 lin = OUTPUT_IS_SRGB ? srgb_to_lin(rgb) : rgb;
	vec3 srgb = lin_to_srgb(clamp(lin, vec3(0.0), vec3(1.0)));
	if (use_fog && fog_far > 0.0) {
		srgb = mix(srgb, fog_color, smoothstep(fog_near, fog_far, fog_depth));
	}
	ALBEDO = OUTPUT_IS_SRGB ? srgb : srgb_to_lin(srgb);
}

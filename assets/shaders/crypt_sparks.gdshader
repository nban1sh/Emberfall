shader_type spatial;
// Sparks drifting up from the embers in the ground (scripts/crypt_sparks.gd). The graphics card works out where each
// one is: they keep to their places in the world, and those the player leaves behind come up again ahead.
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled, skip_vertex_transform;

global uniform vec3 crypt_player;
uniform float floor_y = 0.0;
uniform float reach = 15.0;      // metres from the player to where they end
uniform float rise = 5.5;        // how high they get before they go out
uniform float size = 0.085;      // metres, the half width of a spark with its glow
varying float glow;
varying float heat;

vec3 dice(float a, float b) {
	vec3 p = fract(vec3(a, b, a + b) * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.xxy + p.yzz) * p.zyx);
}

void vertex() {
	float id = float(INSTANCE_ID);
	vec3 own = dice(id, 7.0);
	float age = TIME / mix(5.0, 11.0, own.x) + own.y;
	float life = fract(age);
	vec3 r = dice(id, floor(age) + 19.0);          // a new place each time one is lit
	float wide = reach * 2.0;
	vec2 at = r.xy * wide;
	at += vec2(sin(TIME * 0.7 + own.z * 40.0), cos(TIME * 0.55 + own.x * 40.0)) * 0.35 * (0.3 + life);
	at += vec2(sin(life * 9.0 + own.y * 20.0), cos(life * 7.0 + own.z * 20.0)) * 0.25;
	vec2 off = mod(at - crypt_player.xz, wide) - reach;
	vec3 world = vec3(crypt_player.x + off.x, floor_y + 0.05 + life * rise * mix(0.5, 1.0, r.z), crypt_player.z + off.y);
	float flick = 0.72 + 0.28 * sin(TIME * mix(3.0, 6.0, own.z) + own.x * 50.0);
	glow = smoothstep(0.0, 0.08, life) * (1.0 - smoothstep(0.55, 1.0, life)) * (1.0 - smoothstep(reach * 0.75, reach, length(off))) * flick;
	heat = 1.0 - life;
	vec3 seen = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	glow *= smoothstep(1.0, 2.5, -seen.z);         // none right in front of the eye
	float s = size * mix(0.6, 1.25, own.y);
	VERTEX = seen + vec3(VERTEX.x * s, VERTEX.y * s * 1.3, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float core = 1.0 - smoothstep(0.12, 0.38, d);
	float halo = pow(max(1.0 - d, 0.0), 2.0) * 0.45;
	vec3 c = mix(vec3(1.0, 0.16, 0.02), vec3(1.0, 0.5, 0.14), heat);
	ALBEDO = c * (core * 1.7 + halo) * glow;
}

// The crypt's rubble, bones, urns, irons and the rest (assets/crypt/decor): vertex colour gives the colour,
// shade and worn edges; one of the painted surfaces (art-src/crypt-decor/paint_decor.py) gives the brushwork.
shader_type spatial;
render_mode diffuse_burley;

#include "res://assets/shaders/crypt_light.gdshaderinc"

uniform sampler2DArray paint : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);     // the stone of this part of the crypt
uniform vec4 other_tint : source_color = vec4(1.0);     // what its air has done to wood, iron, bone and the rest
uniform float paint_mean = 0.214;    // mid grey, linear: the average of every surface
uniform bool see_past = false;     // bars and grates: thin enough to see past, so never cut away

varying flat float layer;

void vertex() {
	layer = floor(UV2.x + 0.5);
}

void fragment() {
	if (!IN_SHADOW_PASS && !see_past && in_the_way(VERTEX, (VIEW_MATRIX * vec4(crypt_player, 1.0)).xyz, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y - crypt_player.y, FRAGCOORD.xy)) {
		discard;
	}
	vec3 g = texture(paint, vec3(UV, layer)).rgb / paint_mean;
	ALBEDO = COLOR.rgb * mix(vec3(1.0), g, clamp(COLOR.a * 1.4, 0.3, 1.0)) * (layer < 0.5 ? tint.rgb : other_tint.rgb);
	bool iron = layer > 1.5 && layer < 2.5;
	ROUGHNESS = iron ? 0.5 : (layer > 2.5 && layer < 4.5 ? 0.68 : 0.88);
	SPECULAR = iron ? 0.6 : 0.35;
	EMISSION = half_light(ALBEDO, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

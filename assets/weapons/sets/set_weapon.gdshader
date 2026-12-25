// The crypt set weapons and shields (authoring/weapon_kit.py). They have no textures: the vertex colour is the
// finished colour (as seen on screen, so dark tones keep their steps), UV is metal and roughness, UV2.x is glow.
shader_type spatial;

// The shared character lighting, so a weapon sits with the armour (settings from data/art.json char_style).
#define DULL_CLOTH
#include "res://assets/shaders/char_look.gdshaderinc"

void fragment() {
	vec3 c = pow(max(COLOR.rgb, 0.0), vec3(2.2));   // smoothed edges can reach below zero, which would paint black dots
	ALBEDO = c * (1.0 - 0.5 * min(UV2.x, 1.0));
	ROUGHNESS = max(UV.y, 0.5);
	METALLIC = UV.x * 0.5;
	EMISSION = c * UV2.x + half_light(ALBEDO, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz) * below(INV_VIEW_MATRIX[3].y);
}

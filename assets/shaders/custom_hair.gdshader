shader_type spatial;

#include "res://assets/shaders/char_look.gdshaderinc"

uniform vec3 hair_color = vec3(0.06, 0.02, 0.01);

void fragment() {
	ALBEDO = hair_color;
	ROUGHNESS = 0.9;
}

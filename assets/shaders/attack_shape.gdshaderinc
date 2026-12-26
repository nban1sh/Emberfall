// The area an enemy's attack covers, laid out over one shared grid: UV.x runs from where the blow starts
// (0) to where it ends (1), UV.y across it. A disc or ring when arc is a full turn, else a cone; a strip
// of width metres when width is above 0. The same numbers scripts/boss_fights.gd inside() goes by.
uniform float r0 = 0.0;
uniform float r1 = 5.0;
uniform float arc = 6.28319;
uniform float width = 0.0;
uniform float front = 0.0;   // how far the blow has come, 0 to 1
uniform float fade = 0.0;    // 0 fresh, 1 gone
uniform float seed = 0.0;
uniform sampler2D cells : repeat_enable, filter_linear_mipmap;    // low along the cracks between cells
uniform sampler2D smoke : repeat_enable, filter_linear_mipmap;    // soft clouds

vec3 shape_at(float side, float run) {
	if (width > 0.0) {
		return vec3(side * width * 0.5, 0.0, run);
	}
	float a = side * arc * 0.5;
	return vec3(sin(a) * run, 0.0, cos(a) * run);
}

// 0 in the middle to 1 on the open sides of a cone or strip; a full ring has none
float shape_side(float side) {
	return arc > 6.2 && width <= 0.0 ? 0.0 : abs(side);
}

// How fire falls on the crypt's floors and walls: Godot's own lighting (diffuse_burley, specular_schlick_ggx),
// written out here so that the painted bumps reach it by themselves instead of through NORMAL and ROUGHNESS.
//
// Corner shading (SSAO, on High) makes the engine draw everything twice: first only NORMAL, ROUGHNESS and the
// depth, then the picture. As long as those two came from the painting, every texture on the stone was looked up
// both times, and the first time also for the stone hidden behind other stone. Now they are the plain surface, and
// the graphics card leaves the painting out of the first drawing. So: don't write NORMAL or ROUGHNESS from a
// texture in a shader that uses this; set bump_n and bump_shine at the end of fragment().
varying vec3 bump_n;          // the painted normal, in view space
varying vec2 bump_shine;      // from shine()

// n is the painted normal in view space, spec what SPECULAR would have been. Gives how rough the stone is and how
// much it mirrors, seen straight on.
vec2 shine(vec3 n, float rough, float spec) {
	// Fine bumps far off are rougher, or they sparkle: Godot's roughness limiter at its usual strength.
	vec3 across = dFdx(n), up = dFdy(n);
	return vec2(sqrt(min(rough * rough + min(0.5 * (dot(across, across) + dot(up, up)), 0.18), 1.0)), 0.16 * spec * spec);
}

float schlick(float u) {
	float m = 1.0 - u;
	float m2 = m * m;
	return m2 * m2 * m;
}

void light() {
	if (ATTENUATION > 0.0001) {
		float rough = bump_shine.x, f0 = bump_shine.y;
		float nl = clamp(dot(bump_n, LIGHT), 0.0, 1.0);
		float nv = max(dot(bump_n, VIEW), 0.0001);
		vec3 h = normalize(VIEW + LIGHT);
		float lh = clamp(dot(LIGHT, h), 0.0, 1.0);
		float nh = clamp(dot(bump_n, h), 0.0, 1.0);
		vec3 come = LIGHT_COLOR * ATTENUATION * nl;

		float fd = 2.0 * lh * lh * rough - 0.5;
		DIFFUSE_LIGHT += come * ((1.0 + fd * schlick(nv)) * (1.0 + fd * schlick(nl)) / PI);

		float a = rough * rough;
		float na = nh * a;
		float k = a / (1.0 - nh * nh + na * na);
		float d = k * k / PI;
		float g = 0.5 / mix(2.0 * nl * nv, nl + nv, a);
		float f90 = clamp(f0 * 49.5, 0.0, 1.0);
		SPECULAR_LIGHT += come * (d * g * (f0 + (f90 - f0) * schlick(lh)) * SPECULAR_AMOUNT);
	}
}

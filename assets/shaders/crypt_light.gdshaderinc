// The crypt's painted half-light, shared by its stone, its props and everyone who walks there. A cool violet
// light falls from above and one side, a little teal comes back from the other, so blocks and bodies keep
// their shape in the dark between the fires. scripts/crypt.gd sets both; they are 0 outdoors.
global uniform vec3 crypt_fill;
global uniform float crypt_in;      // 1 inside the crypt
global uniform vec3 crypt_player;    // where the player stands

// True where a pillar, arch or hanging should not be drawn: above head height and either right by the camera, or
// nearer than the player and in front of them or of the ground before them. at and player are in view space,
// height is the point's height over the player's feet.
bool in_the_way(vec3 at, vec3 player, float height, vec2 pixel) {
	// Outdoors crypt_player isn't kept up to date, and the ruins there wear this stone too.
	if (crypt_in < 0.5 || height < 1.7 || -at.z > -player.z - 1.0) {
		return false;
	}
	vec2 by = at.xy / -at.z - player.xy / -player.z;     // on the screen, up and right of the player
	float off = length(vec2(by.x * 0.6, max(by.y, 0.0)));
	float grain = fract(52.98 * fract(dot(pixel, vec2(0.0671, 0.00584))));
	return -at.z < 4.5 || off < 0.36 + 0.10 * grain;
}

// What the half-light adds to a surface of colour c. n is its normal in the world.
vec3 half_light(vec3 c, vec3 n) {
	float above = max(dot(n, vec3(-0.46, 0.76, 0.46)), 0.0);
	float back = max(dot(n, vec3(0.80, 0.10, -0.59)), 0.0);
	return c * (crypt_fill * above + crypt_fill * vec3(0.30, 1.05, 0.95) * 0.55 * back);
}

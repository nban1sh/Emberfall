shader_type spatial;
// Drawn before ghost.gdshader: marks how deep the shade is without colouring anything, so only its
// nearest surface shows and not the clothes and limbs behind it.
render_mode unshaded, cull_back, depth_draw_always, shadows_disabled;

void fragment() {
	ALPHA = 0.0;
}

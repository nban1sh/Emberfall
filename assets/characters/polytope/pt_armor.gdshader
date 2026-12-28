// Polytope's armour colouring, rebuilt for Godot from their Unity shader.
// Each mask marks parts of the colour sheet in its red, green and blue channels (black = this part);
// Colours are linear (Polytope's own defaults; values over 1 brighten the grey sheet). Every part gets its own colour, so one set of meshes can be repainted per item.
shader_type spatial;

// The shared character lighting (scripts/char_style.gd sets its values from data/art.json).
#define DULL_CLOTH
#define PEOPLE
#include "res://assets/shaders/char_look.gdshaderinc"

uniform sampler2D base_tex : source_color, filter_linear_mipmap;
uniform sampler2D skin_eye_hair_mask : filter_nearest;
uniform sampler2D lips_scars_mask : filter_nearest;
uniform sampler2D leather_mask : filter_nearest;
uniform sampler2D feathers_mask : filter_nearest;
uniform sampler2D cloth_mask : filter_nearest;
uniform sampler2D metal_mask : filter_nearest;
uniform sampler2D gems_mask : filter_nearest;
uniform sampler2D custom_mask : filter_nearest;

uniform vec3 skin = vec3(2.0219, 1.0081, 0.6199);
uniform vec3 eyes = vec3(0.0735, 0.1321, 0.0505);
uniform vec3 hair = vec3(0.5943, 0.3518, 0.1093);
uniform vec3 sclera = vec3(0.9057, 0.8159, 0.8159);
uniform vec3 lips = vec3(0.8302, 0.3186, 0.2780);
uniform vec3 scars = vec3(0.8491, 0.5037, 0.3885);
uniform vec3 metal1 = vec3(2.0000, 0.6824, 0.1961);
uniform vec3 metal2 = vec3(0.4675, 0.4678, 0.5189);
uniform vec3 metal3 = vec3(0.4383, 0.4383, 0.4717);
uniform vec3 leather1 = vec3(0.4811, 0.2041, 0.0885);
uniform vec3 leather2 = vec3(0.4245, 0.1904, 0.0901);
uniform vec3 leather3 = vec3(0.1698, 0.0464, 0.0296);
uniform vec3 cloth1 = vec3(0.1465, 0.2821, 0.3491);
uniform vec3 cloth2 = vec3(1.0000, 0.0000, 0.0000);
uniform vec3 cloth3 = vec3(0.8774, 0.6337, 0.3435);
uniform vec3 gems1 = vec3(0.3774, 0.0000, 0.0665);
uniform vec3 gems2 = vec3(0.2023, 0.0000, 0.4340);
uniform vec3 gems3 = vec3(0.0000, 0.1132, 0.0121);
uniform vec3 feathers1 = vec3(0.7736, 0.4926, 0.4926);
uniform vec3 feathers2 = vec3(0.6792, 0.0000, 0.0000);
uniform vec3 feathers3 = vec3(0.0000, 0.1793, 0.7264);
uniform vec3 custom1 = vec3(0.0735, 0.1321, 0.0505);
uniform vec3 custom2 = vec3(0.5943, 0.3518, 0.1093);
uniform vec3 custom3 = vec3(2.0219, 1.0081, 0.6199);
uniform float metallic_amount = 0.65;
uniform vec3 seam_light = vec3(0.0);   // a fire (or another light) that shows in the gaps between the plates of some sets
uniform bool wood = false;   // a carved figure (scripts/house_rooms.gd dressed): bare skin is planed wood, with no face painted on

// Painted skin (authoring/build_people.py). UV2.x is 2 more than the place on the face's sheets, or 3 more
// than the place on the body's.
// face_mask: hair, iris, white of the eye, lips. face_paint: light and shade, blush, stubble, glint in the eye.
// body_paint: light and shade, blush, how far inside the underclothes (0.5 is the hem, 1.0 a centimetre in). The ink and scar sheets hold one drawing per channel; a pick chooses it.
uniform sampler2D face_mask : filter_linear_mipmap_anisotropic, hint_default_transparent;
uniform sampler2D face_paint : filter_linear_mipmap_anisotropic, hint_default_white;
uniform sampler2D face_ink : filter_linear_mipmap_anisotropic, hint_default_transparent;
uniform sampler2D face_scars : filter_linear_mipmap, hint_default_transparent;
uniform sampler2D body_paint : filter_linear_mipmap_anisotropic, hint_default_white;
uniform sampler2D body_ink : filter_linear_mipmap_anisotropic, hint_default_transparent;
uniform vec4 face_ink_pick = vec4(0.0);
uniform vec4 face_scar_pick = vec4(0.0);
uniform vec4 body_ink_pick = vec4(0.0);
uniform vec3 ink = vec3(0.02, 0.03, 0.04);
uniform float stubble = 0.1;
uniform float scalp = 1.0;   // 0 = no painted roots: a bald head

// Armour modelled for this game (authoring/armor_kit.py) marks itself with UV2.x over 5. Its vertex
// colour holds open or creased (red), worn edges (green) and mottling (blue); UV2.x from 10 up is chainmail, from 11.9 up quilting, 6 is bronze with green patches, 5.5 glows, 7.5 is the wearer's hair.
vec2 mail(vec2 p) {
	float row = floor(p.y);
	float seen = clamp(1.6 - 2.2 * max(fwidth(p.x), fwidth(p.y)), 0.0, 1.0);
	p.x += 0.5 * mod(row, 2.0);
	vec2 f = fract(p) - 0.5;
	float ring = 1.0 - smoothstep(0.06, 0.17, abs(length(f * vec2(1.0, 0.88)) - 0.37));
	// far away the rings melt into one even tone, so they don't flicker
	return vec2(mix(0.55, mix(0.16, 1.0 + 0.5 * -f.y, ring), seen), ring * seen);
}

// Padded cloth sewn in diamonds: dark seams, and each pad a little lighter towards its top.
float quilt(vec2 p) {
	float seen = clamp(1.5 - 2.5 * max(fwidth(p.x), fwidth(p.y)), 0.0, 1.0);
	vec2 f = abs(fract(vec2(p.x + p.y, p.x - p.y)) - 0.5);
	float seam = 0.5 - max(f.x, f.y);
	float pad = smoothstep(0.0, 0.30, seam);
	return mix(0.90, mix(0.52, 1.04, pad) + 0.10 * (fract(p.x + p.y) - fract(p.x - p.y)) * pad, seen);
}

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 n = fract(sin(vec4(dot(i, vec2(12.99, 78.23)), dot(i + vec2(1.0, 0.0), vec2(12.99, 78.23)), dot(i + vec2(0.0, 1.0), vec2(12.99, 78.23)), dot(i + vec2(1.0), vec2(12.99, 78.23)))) * 43758.5);
	return mix(mix(n.x, n.y, f.x), mix(n.z, n.w, f.x), f.y);
}

// Planed wood, the grain running up and down. p: metres in the world. Returns light and dark, and how much line.
vec2 planed(vec3 p) {
	float wave = grain(vec2(p.x * 9.0 + p.z * 7.0, p.y * 2.2)) + 0.5 * grain(vec2(p.x * 21.0 - p.z * 17.0, p.y * 5.0));
	float ring = fract((p.x * 0.8 + p.z * 0.6 + wave * 0.035) * 34.0);
	float seen = clamp(1.5 - 60.0 * max(fwidth(p.x), max(fwidth(p.y), fwidth(p.z))), 0.0, 1.0);   // melts into one tone far off
	float line = smoothstep(0.55, 0.95, ring) * (1.0 - smoothstep(0.95, 1.0, ring));
	float fibre = grain(vec2((p.x + p.z * 1.3) * 260.0, p.y * 9.0));
	return vec2(mix(1.0, 0.86 + 0.24 * fibre, seen) * (0.90 + 0.20 * wave / 1.5), line * seen);
}

// Our own armour's surface, painted by its place on the standing figure (authoring/stiff_plates.py):
// at.xyz metres, at.w a random number for each piece, plus 1 for the woven clothes of the townsfolk and guards,
// or plus 2 for clothes that are worked in.
varying vec4 at_rest;

void vertex() {
	at_rest = CUSTOM0;
}

// Broad strokes, longer along the body than across it, and a finer layer that melts away with distance.
float strokes(vec4 at) {
	float round_it = atan(at.x, at.z + 0.02) * 0.16 + at.x * 0.6 + at.w * 7.0;
	float seen = clamp(1.4 - 90.0 * max(fwidth(at.y), fwidth(at.x + at.z)), 0.0, 1.0);
	float broad = 0.65 * grain(vec2(round_it * 24.0, at.y * 13.0 + at.w * 9.0)) + 0.35 * grain(vec2(round_it * 52.0 + 5.0, at.y * 31.0));
	float fine = grain(vec2(round_it * 120.0, at.y * 75.0));
	return mix(broad, broad * 0.78 + fine * 0.22, seen);
}

// Homespun: threads over and under, a few of them thicker, melting into one tone with distance. About 1.
float weave(vec3 p) {
	vec2 t = vec2(p.x + p.z, p.y + 0.35 * (p.x - p.z)) * 260.0;
	float seen = clamp(1.5 - 2.2 * max(fwidth(t.x), fwidth(t.y)), 0.0, 1.0);
	vec2 f = abs(fract(t) - 0.5) * 2.0;
	float over = mod(floor(t.x) + floor(t.y), 2.0);
	float thread = mix(1.0 - f.x * f.x, 1.0 - f.y * f.y, over);
	float slub = grain(vec2(t.x * 0.9, t.y * 0.06)) + grain(vec2(t.x * 0.06, t.y * 0.9)) - 1.0;
	return 1.0 + seen * (0.34 * (thread - 0.67) + 0.22 * slub);
}

float turn_of(vec4 at) {
	return atan(at.x, at.z + 0.02) * 4.0;
}

// What polished metal mirrors, painted by hand: pale sky above, a dark line at the horizon, warm ground below.
float mirrored(vec3 r, float stroke) {
	float h = r.y + (stroke - 0.5) * 0.16;
	float sky = smoothstep(0.02, 0.50, h) * 0.85 + smoothstep(0.60, 0.72, h) * 0.75;
	float ground = 0.42 * (1.0 - smoothstep(-0.55, -0.05, h));
	return sky + ground;
}

float pick(float ch) {
	return 1.0 - step(0.1, ch);
}

void fragment() {
	vec3 b = texture(base_tex, UV).rgb;
	vec3 c = vec3(0.0);
	float rough = 1.0;
	float met = 0.0;
	vec4 m;
	skin_here = 0.0;
	m = texture(gems_mask, UV);
	c = mix(c, b * gems3, pick(m.b)); rough = mix(rough, 1.0, pick(m.b));
	c = mix(c, b * gems2, pick(m.g)); rough = mix(rough, 1.0, pick(m.g));
	c = mix(c, b * gems1, pick(m.r)); rough = mix(rough, 0.05, pick(m.r));
	m = texture(feathers_mask, UV);
	c = mix(c, b * feathers3, pick(m.b));
	c = mix(c, b * feathers2, pick(m.g));
	c = mix(c, b * feathers1, pick(m.r));
	m = texture(cloth_mask, UV);
	c = mix(c, b * cloth3, pick(m.b)); rough = mix(rough, 0.95, pick(m.b));
	c = mix(c, b * cloth2, pick(m.g)); rough = mix(rough, 0.95, pick(m.g));
	c = mix(c, b * cloth1, pick(m.r)); rough = mix(rough, 0.95, pick(m.r));
	m = texture(leather_mask, UV);
	c = mix(c, b * leather3, pick(m.b)); rough = mix(rough, 0.7, pick(m.b));
	c = mix(c, b * leather2, pick(m.g)); rough = mix(rough, 0.7, pick(m.g));
	c = mix(c, b * leather1, pick(m.r)); rough = mix(rough, 0.7, pick(m.r));
	m = texture(metal_mask, UV);
	c = mix(c, b * metal3, pick(m.b)); rough = mix(rough, 0.3, pick(m.b)); met = mix(met, metallic_amount, pick(m.b));
	c = mix(c, b * metal2, pick(m.g)); rough = mix(rough, 0.3, pick(m.g)); met = mix(met, metallic_amount, pick(m.g));
	c = mix(c, b * metal1, pick(m.r)); rough = mix(rough, 0.3, pick(m.r)); met = mix(met, metallic_amount, pick(m.r));
	m = texture(lips_scars_mask, UV);
	c = mix(c, b * scars, pick(m.b));
	c = mix(c, b * lips, pick(m.g)); rough = mix(rough, 0.6, pick(m.g));
	c = mix(c, b * sclera, pick(m.r)); rough = mix(rough, 0.5, pick(m.r));
	m = texture(skin_eye_hair_mask, UV);
	c = mix(c, b * eyes, pick(m.b)); rough = mix(rough, 0.3, pick(m.b));
	c = mix(c, b * hair, pick(m.g)); rough = mix(rough, 0.9, pick(m.g));
	c = mix(c, b * skin, pick(m.r)); rough = mix(rough, 0.7, pick(m.r));
	m = texture(custom_mask, UV);
	c = mix(c, b * custom1, pick(m.b));
	c = mix(c, b * custom2, pick(m.g));
	c = mix(c, b * custom3, pick(m.r));
	if (UV2.x > 1.9 && UV2.x < 4.5) {
		vec3 tone = skin * 0.73;   // the colour picked for the person, without the lift for the grey sheet
		tone *= mix(vec3(1.0), vec3(0.80, 0.63, 0.50), smoothstep(0.22, 0.75, tone.g));   // fair skin is warm, not chalk
		vec3 flush = tone * vec3(1.06, 0.62, 0.52);
		skin_here = 1.0;
		met = 0.0;
		rough = 0.8;
		if (UV2.x < 3.0) {
			vec2 at = vec2(UV2.x - 2.0, UV2.y);
			vec4 k = texture(face_mask, at);
			vec4 p = texture(face_paint, at);
			vec3 locks = hair * 0.73;
			float brow = step(abs(at.x - 0.5), 0.24) * step(0.21, at.y);
			k.r *= mix(scalp, 1.0, brow);
			// broad brushwork: golden brow, ruddy middle of the face, cooler jaw
			float brush = grain(at * vec2(46.0, 26.0)) * 0.6 + grain(at * vec2(110.0, 60.0)) * 0.4;
			float mid = smoothstep(0.34, 0.46, at.y) * (1.0 - smoothstep(0.56, 0.70, at.y));
			float low = smoothstep(0.22, 0.30, at.y) * (1.0 - smoothstep(0.30, 0.44, at.y));
			brush = mix(0.55, brush, smoothstep(0.16, 0.28, at.y));
			c = tone * mix(vec3(0.93), vec3(1.05), brush);
			c *= mix(vec3(1.0), vec3(0.93, 0.95, 0.97), low);
			c = mix(c, flush, clamp(p.g * 1.15 + 0.08 * mid * brush, 0.0, 0.85));
			c = mix(c, tone * vec3(0.86, 0.36, 0.33), k.a * 0.85);
			c = mix(c, locks * 0.8 + tone * 0.1, p.b * stubble);
			c = mix(c, tone * vec3(1.12, 0.80, 0.74), 0.8 * dot(texture(face_scars, at), face_scar_pick));
			c = mix(c, ink + tone * 0.08, 0.88 * dot(texture(face_ink, at), face_ink_pick));
			// the hairline fades in, with a soft shadow under the hair, and pale brows are drawn darker so they still read
			float near_hair = textureLod(face_mask, at, 5.0).r * step(0.62, at.y) * (1.0 - k.r);
			c = mix(c, locks * 0.6 + tone * 0.25, clamp(near_hair * 1.3, 0.0, 0.55) * scalp);
			c = mix(c, mix(locks, min(locks, tone * vec3(0.42, 0.30, 0.20)), brow * 0.8), k.r);
			c = mix(c, vec3(0.56, 0.52, 0.48), k.b);
			c = mix(c, eyes * 0.73, k.g);
			// the painted shadows are warm too, and a little deeper, so the features read from further off
			float dark = clamp(p.r * 1.25, 0.0, 1.25);
			vec3 deep = pow(vec3(dark), mix(vec3(1.15, 1.75, 1.9), vec3(1.0), max(k.g + k.b, k.r)));
			c = mix(c * deep, vec3(1.0), p.a);
			skin_here = 1.0 - max(k.g + k.b, k.r);
			rough = mix(rough, 0.55, max(k.g + k.b, k.a * 0.6));
		} else {
			vec2 at = vec2(UV2.x - 3.0, UV2.y);
			vec4 p = texture(body_paint, at);
			float brush = grain(at * 60.0) * 0.6 + grain(at * 150.0) * 0.4;
			c = tone * mix(vec3(0.93), vec3(1.05), brush);
			c = mix(c, flush, clamp(p.g * 0.8, 0.0, 0.6));
			c = mix(c, ink + tone * 0.08, 0.88 * dot(texture(body_ink, at), body_ink_pick));
			// the hem is drawn from the distance to it, so it stays a clean line however close the camera is
			float soft_hem = max(fwidth(p.b), 0.02);
			float linen = smoothstep(0.5 - soft_hem, 0.5 + soft_hem, p.b);
			c *= 1.0 - 0.16 * smoothstep(0.22, 0.5, p.b) * (1.0 - linen);
			c = mix(c, vec3(0.30, 0.24, 0.17), linen);
			c *= pow(vec3(clamp(p.r * 1.25, 0.0, 1.25)), vec3(1.15, 1.7, 1.85));
			skin_here = 1.0 - linen;
			rough = 0.8;
		}
	} else if (UV2.x > 5.0) {
		if (UV2.x > 11.9) {
			c *= quilt(vec2(UV2.x - 12.0, 1.0 - UV2.y) * 100.0);
		} else if (UV2.x > 9.0) {
			c *= mail(vec2(UV2.x - 10.0, 1.0 - UV2.y) * 100.0).x;
		}
		if (UV2.x < 5.8) {   // crystals, runes and embers shine by themselves
			met = 0.0;
			rough = 1.0;
			EMISSION = c * 0.7;
		} else if (UV2.x < 7.0) {   // old bronze: green patches, colour cloth3
			c = mix(c, b * cloth3, 0.75 * smoothstep(0.60, 0.86, COLOR.b));
		}
		if (UV2.x > 7.2 && UV2.x < 7.8) {   // hair worn under a hat, as dark as the real hair
			c = hair * 0.73;
		}
		float plain = step(UV2.x, 9.0) * step(5.8, UV2.x);   // not rings, not a light
		float used = floor(at_rest.w);   // 0 armour, 1 woven clothes, 2 clothes worked in
		float bare = used > 0.5 ? pick(texture(skin_eye_hair_mask, UV).r) : 0.0;   // hands and forearms are part of these suits
		plain *= 1.0 - bare;
		c *= mix(1.0, 0.80, bare);   // as light as the painted face
		vec4 rest = vec4(at_rest.xyz, fract(at_rest.w));
		float stroke = strokes(rest);
		if (met > 0.0) {
			vec3 up_to = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
			float shine = mirrored(up_to, stroke);
			c *= mix(1.0, 0.90 + 0.20 * rest.w, plain);
			c = mix(c, c * (0.50 + 0.95 * shine) + vec3(0.030, 0.032, 0.036) * shine, plain);
			c *= mix(1.0, 0.88 + 0.24 * stroke, plain);
			float worn = clamp(COLOR.g * (0.7 + 0.9 * stroke), 0.0, 1.0);
			c = mix(c, c * 1.8 + vec3(0.09), worn);
		} else if (rough > 0.65 && rough < 0.75) {   // leather: blotched, darker in the folds, rubbed pale along the edges
			c *= mix(1.0, 0.72 + 0.50 * stroke, plain);
			c = mix(c, c * 1.55 + vec3(0.035, 0.022, 0.012), COLOR.g * 0.8 * plain);
			if (used > 0.5) {   // pebbled up close, unevenly tanned, scuffed by the day's work
				vec2 hide = vec2(rest.x + rest.z, rest.y + 0.35 * (rest.x - rest.z)) * 190.0;
				float close = clamp(1.5 - 1.6 * max(fwidth(hide.x), fwidth(hide.y)), 0.0, 1.0);
				c *= mix(1.0, 0.80 + 0.40 * grain(hide), close * plain);
				c *= mix(1.0, 0.84 + 0.32 * grain(vec2(turn_of(rest) * 1.5 + rest.w * 30.0, rest.y * 7.0)), plain);
				c = mix(c, c * 1.45 + vec3(0.030, 0.022, 0.014), smoothstep(0.62, 0.90, stroke) * 0.30 * used * plain);
			}
		} else {   // cloth: dyed by hand, deeper towards the hem, thread showing up close
			float hem = smoothstep(0.15, 1.25, at_rest.y);
			c = c * mix(1.0, (0.80 + 0.36 * stroke) * mix(0.74, 1.08, hem), plain) + vec3(0.006, 0.005, 0.006) * stroke * plain;
			c = mix(c, c * 1.35 + vec3(0.02), COLOR.g * 0.5 * plain);
			if (used > 0.5) {
				c *= mix(1.0, 0.80 * weave(rest.xyz), plain);
				// soft folds hanging down, and every piece from another bolt of cloth
				float fold = grain(vec2(turn_of(rest) * 1.25 + rest.w * 30.0, rest.y * 1.8));
				c *= mix(1.0, (0.80 + 0.40 * fold) * (0.93 + 0.14 * rest.w), plain);
				// bleached by the sun on the shoulders
				c = mix(c, vec3(dot(c, vec3(0.3, 0.6, 0.1))) * 1.25, 0.10 * used * smoothstep(1.15, 1.5, rest.y) * stroke * plain);
			}
			if (used > 1.5) {   // earth on the hem and knees, stains on the lap
				float blot = grain(vec2(turn_of(rest), rest.y * 14.0) + rest.w * 11.0);
				float soil = smoothstep(0.75, 0.10, rest.y + (blot - 0.5) * 0.5) * 0.55 + smoothstep(0.66, 0.85, blot) * 0.14;
				c = mix(c, vec3(0.085, 0.058, 0.036) * (0.7 + 0.6 * stroke), soil * plain);
			}
		}
		c *= mix(0.22, 1.06, COLOR.r) * mix(0.90, 1.05, COLOR.b);
		// embers between the plates, breathing slowly
		float gap = smoothstep(0.55, 0.15, COLOR.r) * step(5.8, UV2.x) * step(0.01, met);
		EMISSION += seam_light * gap * (0.20 + 0.85 * stroke) * (0.75 + 0.25 * sin(TIME * 1.7 + at_rest.y * 5.0));
	}
	if (wood && ((UV2.x > 1.9 && UV2.x < 4.5) || pick(texture(skin_eye_hair_mask, UV).r) > 0.5 && UV2.x < 5.0)) {
		vec2 w = planed((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
		c = skin * 0.73 * w.x * mix(vec3(1.0), vec3(0.62, 0.52, 0.44), w.y * 0.75);
		skin_here = 0.0;
		met = 0.0;
		rough = 0.7;
	}
	ALBEDO = crypt_tone(c, INV_VIEW_MATRIX[3].y);
	// Matte like the other packs: no mirror-smooth parts, metal only half as shiny.
	ROUGHNESS = max(rough, 0.55);
	METALLIC = met * 0.5;
	EMISSION += half_light(ALBEDO, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz) * below(INV_VIEW_MATRIX[3].y);
}

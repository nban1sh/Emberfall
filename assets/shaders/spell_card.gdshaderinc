// A card that stands on its foot and turns about its own height to face the viewer. Use it in vertex().
vec3 stand(vec3 v, mat4 model, vec3 cam) {
	vec3 pos = model[3].xyz;
	vec2 z = cam.xz - pos.xz;
	z = length(z) > 1e-4 ? normalize(z) : vec2(0.0, 1.0);
	vec3 w = pos + vec3(z.y, 0.0, -z.x) * v.x * length(model[0].xyz) + vec3(0.0, v.y * length(model[1].xyz), 0.0);
	return (inverse(model) * vec4(w, 1.0)).xyz;
}

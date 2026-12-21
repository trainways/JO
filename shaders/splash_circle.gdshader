shader_type canvas_item;

// Circular clip for the splash image: alpha falls off past the inscribed
// circle. COLOR's input already holds texture * modulate (Godot 4 bundles
// modulate into COLOR), so build on it — overwriting it with the raw texture
// would drop the modulate and break the splash fade.
void fragment() {
	float d = distance(UV, vec2(0.5, 0.5));
	float aa = 0.02;
	COLOR = COLOR * (1.0 - smoothstep(0.5 - aa, 0.5, d));
}

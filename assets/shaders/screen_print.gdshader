shader_type canvas_item;

// Subtle screen-printed paper grain overlay.
// Follows Loser Buys Pizza art direction: flat inks, subtle print grain, no glow/blur/gloss.
uniform float grain_strength : hint_range(0.0, 0.12) = 0.032;
uniform float grain_scale : hint_range(0.5, 4.0) = 1.5;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 cell = floor(FRAGCOORD.xy / grain_scale);
	float n = hash21(cell) - 0.5;
	// Slight warm/cool ink fleck without washing out crisp navy lines
	vec3 fleck = n > 0.0 ? vec3(0.984, 0.957, 0.882) : vec3(0.129, 0.184, 0.235);
	COLOR = vec4(fleck, abs(n) * grain_strength * 2.0);
}

shader_type spatial;

group_uniforms fabric;
uniform vec4 color : source_color = vec4(0.02, 0.416, 0.682, 1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D smoothness_tex : filter_linear_mipmap, repeat_enable;
uniform vec2 smoothness_range = vec2(0.1, 0.5);
uniform vec2 texture_tiling = vec2(2.0, 2.0);
uniform vec2 texture_offset = vec2(0.0, 0.05);

group_uniforms logo;
uniform sampler2D logo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 logo_color : source_color = vec4(1.0);
uniform float logo_normal_strength : hint_range(0.0, 10.0, 0.01) = 5.0;
uniform vec2 logo_scale = vec2(2.0, 2.13);
uniform vec2 logo_offset = vec2(0.0, 0.05);

void fragment() {
	vec2 tiled_uv = UV * texture_tiling + texture_offset;
	vec3 fabric = texture(albedo_tex, tiled_uv).rgb * color.rgb;

	// Logo (UV2, clamped to 0-1 to prevent edge bleeding)
	vec2 logo_uv = (UV2 - 0.5) * logo_scale + 0.5 + logo_offset;
	float logo_bounds = step(0.0, logo_uv.x) * step(logo_uv.x, 1.0)
	                  * step(0.0, logo_uv.y) * step(logo_uv.y, 1.0);
	vec4 logo = texture(logo_tex, logo_uv) * logo_bounds;
	float logo_a = logo.a;

	ALBEDO = fabric + logo.rgb * logo_a * logo_color.rgb;

	// Normals: fabric map + logo emboss via height-derived normal
	vec3 fabric_n = texture(normal_tex, tiled_uv).rgb * 2.0 - 1.0;
	vec2 texel = 1.0 / vec2(textureSize(logo_tex, 0));
	float h_r = texture(logo_tex, logo_uv + vec2(texel.x, 0.0)).a * logo_bounds;
	float h_u = texture(logo_tex, logo_uv + vec2(0.0, texel.y)).a * logo_bounds;
	vec3 logo_n = normalize(vec3(
		(logo_a - h_r) * -logo_normal_strength,
		(logo_a - h_u) * -logo_normal_strength,
		1.0
	));
	vec3 blended_n = normalize(vec3(fabric_n.xy + logo_n.xy, fabric_n.z));
	NORMAL_MAP = mix(fabric_n, blended_n, logo_a) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;

	// Smoothness → roughness; logo area forced rough
	float smoothness = mix(smoothness_range.x, smoothness_range.y,
	                       texture(smoothness_tex, tiled_uv).r);
	ROUGHNESS = 1.0 - smoothness * (1.0 - logo_a);
	METALLIC = 0.0;
}

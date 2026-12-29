#version 320 es

// UI-002 feasibility spike (preview harness only, not production-wired):
// a rounded card with procedural specular edge light. Flutter fragment
// shaders receive no texture of the scene behind the widget, so they
// cannot refract a backdrop the way LiquidDroid's lens shader does —
// this shader can only light its own edge. See the UI-002 report.

#include <flutter/runtime_effect.glsl>

uniform vec2 u_size;
uniform float u_radius;
uniform float u_strength;
uniform vec4 u_base; // premultiplied
uniform vec4 u_edge; // premultiplied

layout(location = 0) out vec4 frag_color;

float rounded_rect_sdf(vec2 p, vec2 half_size, float radius) {
  vec2 q = abs(p) - half_size + radius;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

void main() {
  vec2 pos = FlutterFragCoord();
  vec2 center = u_size * 0.5;
  float dist = rounded_rect_sdf(pos - center, center, u_radius);
  float coverage = 1.0 - smoothstep(-1.0, 0.0, dist);

  // Lit rim, brightest where the edge faces the top-left light.
  float rim = 1.0 - smoothstep(0.0, 14.0, abs(dist));
  vec2 dir = normalize((pos - center) + vec2(0.0001));
  float facing = clamp(dot(dir, normalize(vec2(-0.6, -0.8))) * 0.5 + 0.7,
                         0.25, 1.15);

  // Soft diagonal sheen band across the upper-left of the card.
  float streak = pow(
      clamp(1.0 - abs(pos.x - pos.y * 0.35) / max(u_size.x, 1.0), 0.0, 1.0),
      3.0) * 0.10;

  vec3 lit = mix(u_base.rgb, u_edge.rgb,
                 clamp(rim * facing * u_strength, 0.0, 1.0));
  lit += u_edge.rgb * streak * u_strength;

  frag_color = vec4(lit * coverage, coverage);
}

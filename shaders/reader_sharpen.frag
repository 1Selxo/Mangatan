#include <flutter/runtime_effect.glsl>
uniform vec2 uSize;
uniform sampler2D inputImage;
out vec4 color;
void main(){
  vec2 uv = FlutterFragCoord().xy / uSize;
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  vec2 dx = vec2(1.0 / uSize.x,0.0);
  vec2 dy = vec2(0.0,1.0 / uSize.y);
  vec4 p = texture(inputImage, uv);
  vec3 around = (texture(inputImage,uv-dx).rgb+texture(inputImage,uv+dx).rgb+
                 texture(inputImage,uv-dy).rgb+texture(inputImage,uv+dy).rgb)*.25;
  color = vec4(clamp(p.rgb+.55*(p.rgb-around),vec3(0.0),vec3(p.a)),p.a);
}

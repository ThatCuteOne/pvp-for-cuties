#version 330
#extension GL_ARB_separate_shader_objects : require

#ifdef GLINT
#include <minecraft:globals.glsl>
#endif
#include <minecraft:fog.glsl>
#include <minecraft:dynamictransforms.glsl>
#include <minecraft:oit.glsl>

uniform sampler2D Sampler0;

#ifdef DISSOLVE
uniform sampler2D DissolveMaskSampler;
#endif

#ifdef GLINT
uniform sampler2D GlintSampler;
#endif

layout(location = 0) in float sphericalVertexDistance;
layout(location = 1) in float cylindricalVertexDistance;
#ifdef PER_FACE_LIGHTING
layout(location = 2) in vec4 vertexPerFaceColorBack;
layout(location = 3) in vec4 vertexPerFaceColorFront;
#else
layout(location = 2) in vec4 vertexColor;
#endif

#ifndef EMISSIVE
layout(location = 4) in vec4 lightMapColor;
#endif

#ifndef NO_OVERLAY
layout(location = 5) in vec4 overlayColor;
#endif

layout(location = 6) in vec2 texCoord0;
#ifdef GLINT
layout(location = 7) in vec2 texCoordGlint;
#endif

#ifndef OIT_ALPHA_ONLY
layout(location = 0) out vec4 fragColor;
#endif


// Glow parameters
const float GLOW_THRESHOLD = 0.2;
const float GLOW_INTENSITY = 0.8;
const float GLOW_BOOST = 0.6;


bool isTrim() {
	vec2 texSize = textureSize(Sampler0, 0);
	vec4 colorTemp = texture(Sampler0, vec2(64.0/texSize.x, 0.0/texSize.y));
	bool isTrimAtlas = (texture(Sampler0, vec2(0.0/texSize.x, 0.0/texSize.y)).rgb == vec3(0, 0, 0));
	return texSize.x == 512 && mod(texSize.y, 512) == 0 && isTrimAtlas;
}

vec4 calculateFinalColor(vec4 color) {

    #ifndef NO_OVERLAY
        vec4 newOverlayColor = overlayColor;
        if (all(lessThan(abs(overlayColor.rgb - vec3(1.0, 0.0, 0.0)), vec3(1.0/255.0)))) {
            newOverlayColor = vec4(163.0/255.0, 1.0/255.0, 160.0/255.0, overlayColor.a);
        }
        color.rgb = mix(newOverlayColor.rgb, color.rgb, newOverlayColor.a);
    #endif
    
    #ifdef GLINT
        vec4 glintColor = GlintAlpha * texture(GlintSampler, texCoordGlint);
        // Matches BlendFuntion.GLINT
        color.rgb += glintColor.rgb * glintColor.rgb;
    #endif

    #ifdef OIT_ACCUMULATE
        color = sampleColorForAccumulation(color);
        vec4 fogColor = vec4(FogColor.rgb * color.a, FogColor.a);
    #else
        vec4 fogColor = FogColor;
    #endif

    #ifndef EMISSIVE
    if (isTrim()) {
        float brightness = dot(color.rgb, vec3(0.299, 0.587, 0.114));
        float glowFactor = smoothstep(GLOW_THRESHOLD, 0.8, brightness);

        vec3 glow = color.rgb * GLOW_INTENSITY * glowFactor;
        color.rgb += glow;

        color.rgb *= (1.0 + GLOW_BOOST * glowFactor);

        float maxComponent = max(color.r, max(color.g, color.b));
        if (maxComponent > 1.5) color.rgb *= 1.5 / maxComponent;
	} else {
		color *= lightMapColor;
	}
    #endif

    return apply_fog(color, sphericalVertexDistance, cylindricalVertexDistance, FogEnvironmentalStart, FogEnvironmentalEnd, FogRenderDistanceStart, FogRenderDistanceEnd, fogColor);
}

void main() {
    vec4 color = texture(Sampler0, texCoord0);

    #ifdef OIT_ADDITIVE
    color.a = min(0.99, color.a);
    #endif

    #ifdef ALPHA_CUTOUT
    if (color.a < ALPHA_CUTOUT) {
        discard;
    }
    #endif

    #ifdef PER_FACE_LIGHTING
    vec4 faceVertexColor = gl_FrontFacing ? vertexPerFaceColorFront : vertexPerFaceColorBack;
    #else
    vec4 faceVertexColor = vertexColor;
    #endif

    #ifdef DISSOLVE
    if (faceVertexColor.a < texture(DissolveMaskSampler, texCoord0).a) {
        discard;
    }
    // The dissolve effect entirely replaces translucency
    faceVertexColor.a = 1.0;
    #endif

    color *= faceVertexColor * ColorModulator;

    #ifdef GLINT
    color.a = max(color.a, GlintAlpha);
    #endif

    #ifdef OIT_ALPHA_ONLY
    executeAlphaOnlyPhase(gl_FragCoord.z, color.a);
    #else
    fragColor = calculateFinalColor(color);
    #endif
}

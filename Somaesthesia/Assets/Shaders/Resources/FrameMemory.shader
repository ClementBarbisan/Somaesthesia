// Remanence plein ecran : melange l'image courante avec la memoire des frames precedentes.
// Utilise par FrameMemory.cs (passe RenderGraph URP).
Shader "Hidden/Somaesthesia/FrameMemory"
{
    SubShader
    {
        Tags { "RenderType" = "Opaque" "RenderPipeline" = "UniversalPipeline" }
        ZWrite Off
        ZTest Always
        Cull Off
        Blend Off

        Pass
        {
            Name "FrameMemory"

            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.core/Runtime/Utilities/Blit.hlsl"

            TEXTURE2D_X(_HistoryTex);
            float _Persistence; // part de la memoire gardee a chaque frame (0..1)
            float _Lighten;     // 0 = fondu (pose longue), 1 = remanence lumineuse (max)

            half4 Frag(Varyings input) : SV_Target
            {
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);
                float2 uv = input.texcoord;

                half4 current = SAMPLE_TEXTURE2D_X(_BlitTexture, sampler_LinearClamp, uv);
                half4 history = SAMPLE_TEXTURE2D_X(_HistoryTex, sampler_LinearClamp, uv);

                half4 exposure = lerp(current, history, _Persistence);
                half4 afterglow = max(current, history * _Persistence);
                return lerp(exposure, afterglow, _Lighten);
            }
            ENDHLSL
        }
    }
    Fallback Off
}

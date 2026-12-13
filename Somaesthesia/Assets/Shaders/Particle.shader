// Upgrade NOTE: replaced '_World2Object' with 'unity_WorldToObject'
// Upgrade NOTE: replaced 'mul(UNITY_MATRIX_MVP,*)' with 'UnityObjectToClipPos(*)'


Shader "Particle"
{
    Properties
    {
        _MainTex ("Texture Mix", 2D) = "white" {}
        _ParticleTex ("PointTex", 2D) = "white" {}
        _RadiusParticles ("Size particles", Range(0, 1)) = 0.05
        _Radius ("Size Strokes", Range(0, 20)) = 12
        _Offset ("Offset Surround", Range(0, 50)) = 5
        _SizeCube ("Size cubes skeleton", Range(0, 2)) = 0.25
        _Hue ("Hue", Range(0, 2)) = 0.5 
        _Sat ("Saturation", Range(0, 1)) = 0.5 
        _Bri ("Brightness", Range(0, 1)) = 0.5 
        _Con ("Contrast", Range(0, 20)) = 0.5 
        [Header(Kandinsky dancer skeleton)]
        _StrokeWidth ("Stroke width (fraction of screen height)", Range(0, 0.05)) = 0.012
        _Wobble ("Joint tremor (grows with skeleton size)", Range(0, 0.1)) = 0.03
        _Deform ("Stroke wobble (grows with skeleton size)", Range(0, 0.6)) = 0.3
        _DeformFreq ("Stroke deformation frequency", Range(0.5, 10)) = 3
        _InkColor ("Ink color", Color) = (1, 1, 1, 1)
    }

    SubShader
    {
        Pass
        {
            Tags
            {
                "Queue"="Transparent" "IgnoreProjector"="True" "RenderType"="Transparent"
            }
            ZWrite Off
            Blend SrcAlpha OneMinusSrcAlpha
            Cull back
            LOD 100
            CGPROGRAM
            #pragma target 4.6

            #pragma vertex vert
            #pragma geometry geom
            #pragma fragment frag multi_compile_instancing
            #include "Packages/jp.keijiro.noiseshader/Shader/Common.hlsl"
            #include "Packages/jp.keijiro.noiseshader/Shader/ClassicNoise3D.hlsl"
            #include "UnityCG.cginc"

            // Pixel shader input
            struct PS_INPUT
            {
                float4 position : SV_POSITION;
                uint instance : SV_InstanceID;
                float2 keep : TEXCOORD0;
                float2 uv : TEXCOORD1;
            };

            // Particle's data, shared with the compute shader
            Buffer<float> particleBuffer;
            Buffer<int> segmentBuffer;
            #ifdef SHADER_API_D3D11
            struct Joints
            {
                float3 Pos;
                float3x3 Matrice;
                float Size;
            };

            StructuredBuffer<Joints> _Skeleton;
            #endif
            float _SkeletonSize;

            // Properties variables
            uniform sampler2D _MainTex;
            uniform  sampler2D _ParticleTex;
            uniform sampler2D _MixTex;
            uniform float4 _MainTex_ST;
            uniform int _Width;
            uniform int _WidthTex;
            uniform int _Height;
            uniform int _HeightTex;
            uniform float3 _CamPos;
            uniform float _Rotation;
            float _Radius;
            float _RadiusParticles;
            uint _MaxFrame;
            int _CurrentFrame;
            float3 _SpherePosition;

            float rand(in float2 uv)
            {
                float2 noise = (frac(sin(dot(uv, float2(12.9898, 78.233) * 2.0)) * 43758.5453));
                return abs(noise.x + noise.y) * 0.5;
            }

            PS_INPUT vert(uint instance_id : SV_instanceID)
            {
                PS_INPUT o = (PS_INPUT)0;
                uint index = 0;
                for (uint j = _CurrentFrame; index < _MaxFrame; j = j == 0 ? _MaxFrame - 1 : j - 1)
                {
                    if (segmentBuffer[_Width * _Height * j + instance_id] != 1 || instance_id % (30 * int(index + 1)) == 1)
                    {
                        o.keep.y = 0;
                    }
                    else
                    {
                        o.keep.y = index + 1;
                        break;
                    }
                    index++;
                }
                if (o.keep.y == 0)
                {
                    o.keep.x = 0;
                    return (o);
                }
                o.instance = int(instance_id);
                o.position = float4((_CamPos.x + _Width / 2.0) / 200.0 - instance_id % _Width / 200.0,
                                    (_CamPos.y + _Height / 2.0) / 200.0 - instance_id / _Width / 200.0,
                                    _CamPos.z - particleBuffer[_Width * _Height * o.keep.y + instance_id] / 3000.0 - 2.0, 1.0f);
                float3 pos = UnityObjectToClipPos(o.position);
                float3 posSphere = UnityObjectToClipPos(_SpherePosition);
                for (uint i = 0; i < 18; i++)
                {
                    float3 posSkelet = UnityObjectToClipPos(_Skeleton[i].Pos);
                    float dist = distance(posSkelet, pos);
                    if (o.keep.y > 0 && dist < _SkeletonSize)
                    {
                        o.keep.x = saturate(dist * (_SkeletonSize / 2));
                       
                        break;
                    }
                    else
                    {
                        o.keep.x = 0;
                    }
                }
                if (o.keep.x == 0)
                {
                    return o;
                }
              
                if (distance(posSphere, o.position) < _SkeletonSize / 2)
                {
                    o.position.xyz = posSphere +  normalize(o.position - posSphere) * (_SkeletonSize / 1.5);
                }
                o.keep.y = index;
                return o;
            }
            
            inline float3 applyHue(float3 aColor, float aHue)
            {
                float angle = radians(aHue);
                float3 k = float3(0.57735, 0.57735, 0.57735);
                float cosAngle = cos(angle);
                //Rodrigues' rotation formula
                return aColor * cosAngle + cross(k, aColor) * sin(angle) + k * dot(k, aColor) * (1 - cosAngle);
            }
             
             
            inline float4 applyHSBEffect(float4 startColor, fixed4 hsbc)
            {
                float _Hue = 360 * hsbc.r;
                float _Brightness = hsbc.g * 2 - 1;
                float _Contrast = hsbc.b * 2;
                float _Saturation = hsbc.a * 2;
             
                float4 outputColor = startColor;
                outputColor.rgb = applyHue(outputColor.rgb, _Hue);
                outputColor.rgb = (outputColor.rgb - 0.5f) * (_Contrast) + 0.5f;
                outputColor.rgb = outputColor.rgb + _Brightness;        
                float3 intensity = dot(outputColor.rgb, float3(0.299,0.587,0.114));
                outputColor.rgb = lerp(intensity, outputColor.rgb, _Saturation);
             
                return outputColor;
            }

            [maxvertexcount(4)]
            void geom(point PS_INPUT p[1], inout TriangleStream<PS_INPUT> triStream)
            {
                PS_INPUT o;
                o.instance = p[0].instance;
                if (p[0].keep.x == 0)
                {
                    return;
                }
                o.keep.x = p[0].keep.x;
                o.keep.y = p[0].keep.y;
                float4 position = float4(p[0].position.x, p[0].position.y, p[0].position.z, p[0].position.w) + ClassicNoise(p[0].position.xyz) * (_SkeletonSize / 10);
                float size = _RadiusParticles * (rand(position.xyz) * 0.25 + 0.75) / (1 + (float)o.keep.y / 20);
                float3 up = float3(0, 1, 0);
                float3 look = _WorldSpaceCameraPos - p[0].position;
                look.y = 0;
                look = normalize(look);
                float3 right = cross(up, look);
                float halfS = 0.5f * size;
                float4 v[4];
                v[0] = float4(position + halfS * right * rand(position.xy) * 1.5 - halfS * up * rand(position.yz) * 1.5, 1.0f);
                v[1] = float4(position + halfS * right * rand(position.zx) * 1.5 + halfS * up * rand(position.xz) * 1.5, 1.0f);
                v[2] = float4(position - halfS * right * rand(position.zy) * 1.5 - halfS * up * rand(position.yx) * 1.5, 1.0f);
                v[3] = float4(position - halfS * right * rand(position.xz) * 1.5 + halfS * up * rand(position.zy) * 1.5, 1.0f);

                o.position = UnityObjectToClipPos(v[0]);
                o.uv = float2(1.0f, 0.0f);
                triStream.Append(o);

                o.position = UnityObjectToClipPos(v[1]);
                o.uv = float2(1.0f, 1.0f);
                triStream.Append(o);

                o.position = UnityObjectToClipPos(v[2]);
                o.uv = float2(0.0f, 0.0f);
                triStream.Append(o);

                o.position = UnityObjectToClipPos(v[3]);
                o.uv = float2(0.0f, 1.0f);
                triStream.Append(o);
            }

            half3 AdjustContrastCurve(half3 color, half contrast)
            {
                return pow(abs(color * 2 - 1), 1 / max(contrast, 0.0001)) * sign(color - 0.5) + 0.5;
            }


            float CalcLuminance(float3 color)
            {
                return dot(color, float3(0.299f, 0.587f, 0.114f)) * 3;
            }

            struct region
            {
                int x1, y1, x2, y2;
            };

            float _Hue;
            float _Sat;
            float _Bri;
            float _Con;

            float4 frag(PS_INPUT i) : COLOR
            {
                if (i.keep.x == 0)
                {
                    discard;
                }
                float2 uv = float2(float(i.instance % _WidthTex) / (float)_WidthTex,
                                   float(i.instance / _WidthTex) / (float)_HeightTex); //i.uv;
                float4 tex = tex2D(_ParticleTex, i.uv);// * tex2D(_MainTex, (uv * _MainTex_ST.xy + _SinTime.yz)));
                // tex.w /=  1 + i.keep.y / 20;
                 if (tex.w == 0)
                {
                    discard;
                }
                float n = float((_Radius + 1) * (_Radius + 1));
                float4 col = tex2D(_MixTex, uv);
                // col.b = 0;
                const float4 colTint = col * applyHSBEffect(tex2D(_MainTex, (uv * _MainTex_ST.xy + _SinTime.yz)),
                    float4(_Hue, _Sat, _Bri, _Con));
                float3 m[4];
                float3 s[4];

                for (int j = 0; j < 4; ++j)
                {
                    m[j] = float3(0, 0, 0);
                    s[j] = float3(0, 0, 0);
                }

                region R[4] = {
                    {-_Radius, -_Radius, 0, 0},
                    {0, -_Radius, _Radius, 0},
                    {0, 0, _Radius, _Radius},
                    {-_Radius, 0, 0, _Radius}
                };

                for (int k = 0; k < 4; ++k)
                {
                    for (int j = R[k].y1; j <= R[k].y2; ++j)
                    {
                        for (int l = R[k].x1; l <= R[k].x2; ++l)
                        {
                            float3 c = tex2D(
                                    _MixTex,
                                    uv + (float2(l * (1.0 / (float)_WidthTex), j * (1.0 / (float)_HeightTex)))).
                                rgb;
                            m[k] += c;
                            s[k] += c * c;
                        }
                    }
                }

                float min = 1e+2;
                float s2;
                for (int l = 0; l < 4; ++l)
                {
                    m[l] /= n;
                    s[l] = abs(s[l] / n - m[l] * m[l]);

                    s2 = s[l].r + s[l].g + s[l].b;
                    if (s2 < min)
                    {
                        min = s2;
                        col.rgb = m[l].rgb;
                    }
                }
                col.w = i.keep.x * tex.w;
                if (col.w == 0)
                {
                    discard;
                }
                col = applyHSBEffect(col, float4(_Hue, _Sat, _Bri, _Con)) * (colTint.xyzw + 0.25);
                col *= pow(tex, 2);
                col.xyzw *= 1.25;
                col = saturate(col);
                return (col.zyxw);
            }
            ENDCG
        }
        Pass
        {
            // Skeleton as "Kandinsky dancer" strokes (after the 1926 Palucca dance-curve drawings):
            // each limb chain becomes one tapered, calligraphic curve, plus a few long thin
            // construction diagonals crossing the figure.
            Tags
            {
                "Queue"="Transparent" "IgnoreProjector"="True" "RenderType"="Transparent"
            }
            ZWrite Off
            Blend SrcAlpha OneMinusSrcAlpha
            Cull Off
            LOD 100
            CGPROGRAM
            #pragma target 4.6

            #pragma vertex vert
            #pragma geometry geom
            #pragma fragment frag
            #include "Packages/jp.keijiro.noiseshader/Shader/Common.hlsl"
            #include "Packages/jp.keijiro.noiseshader/Shader/ClassicNoise3D.hlsl"
            #include "UnityCG.cginc"

            struct Joints
            {
                float3 Pos;
                float3x3 Matrice;
                float Size;
            };

            StructuredBuffer<Joints> _Skeleton;
            float _SkeletonSize;
            float _StrokeWidth;
            float _Wobble;
            float _Deform;
            float _DeformFreq;
            float4 _InkColor;

            // Joint indices (see SendSkeletonToShader._jointsInfo)
            #define J_HEAD 0
            #define J_NECK 1
            #define J_RCOLLAR 5
            #define J_LSHOULDER 2
            #define J_LELBOW 3
            #define J_LWRIST 4
            #define J_RSHOULDER 6
            #define J_RELBOW 7
            #define J_RWRIST 8
            #define J_WAIST 9
            #define J_LHIP 10
            #define J_LKNEE 11
            #define J_LANKLE 12
            #define J_LFOOT 13
            #define J_RHIP 14
            #define J_RKNEE 15
            #define J_RANKLE 16
            #define J_RFOOT 17

            #define SEG 20

            struct v2g
            {
                float4 position : POSITION;
                uint id : TEXCOORD0;
            };

            struct g2f
            {
                float4 position : SV_POSITION;
                float3 uvw : TEXCOORD0; // x: along stroke 0..1, y: across -1..1, z: stroke opacity
            };

            v2g vert(uint instance_id : SV_instanceID)
            {
                v2g o;
                o.position = float4(_Skeleton[instance_id].Pos, 1.0);
                o.id = instance_id;
                return o;
            }

            // 0 when the skeleton is small, 1 when the strokes are about to fade out
            float Growth()
            {
                return pow(saturate(_SkeletonSize / 3.5), 0.8);
            }

            float3 J(uint i)
            {
                float3 p = _Skeleton[i].Pos;
                // joint tremor: none at rest, stronger as the skeleton grows
                float amp = _Wobble * Growth();
                return p + amp * float3(ClassicNoise(p * 2.0 + _Time.y * 0.25),
                                        ClassicNoise(p * 2.0 + 17.3 + _Time.y * 0.25),
                                        0);
            }

            float3 Bezier(float3 a, float3 c, float3 b, float t)
            {
                float u = 1.0 - t;
                return u * u * a + 2.0 * u * t * c + t * t * b;
            }

            // Point on the curve, bent by a flowing noise field that grows with _SkeletonSize:
            // the strokes start clean and ripple, bulge and twist as the skeleton grows.
            float3 CurvePoint(float3 a, float3 c, float3 b, float t)
            {
                float3 p = Bezier(a, c, b, t);
                float g = Growth();
                if (g <= 0.0)
                {
                    return p;
                }
                float freq = _DeformFreq * (1.0 + g);
                float3 q = p * freq + _Time.y * (0.4 + 2.0 * g);
                // broad bends plus a finer, faster ripple on top
                float3 n = float3(ClassicNoise(q), ClassicNoise(q + 31.7), ClassicNoise(q + 63.1));
                float3 q2 = q * 3.1 + _Time.y * 1.7;
                n += 0.4 * float3(ClassicNoise(q2 + 11.3), ClassicNoise(q2 + 47.9), ClassicNoise(q2 + 83.5));
                float envelope = lerp(0.35, 1.0, sin(UNITY_PI * t));
                return p + n * _Deform * g * envelope;
            }

            // Quadratic curve from a to b passing through m, drawn as a screen-space ribbon.
            // taper = 1: brush stroke, thick in the middle, pointed ends, heavier at the start.
            void Stroke(float3 a, float3 m, float3 b, float width, float alpha, float taper,
                        inout TriangleStream<g2f> s)
            {
                float3 c = 2.0 * m - 0.5 * (a + b);
                width *= 1.0 + 0.5 * Growth();
                g2f o;
                [loop]
                for (int i = 0; i <= SEG; i++)
                {
                    float t = i / (float)SEG;
                    float4 cp = UnityObjectToClipPos(CurvePoint(a, c, b, t));
                    float4 cn = UnityObjectToClipPos(CurvePoint(a, c, b, saturate(t + 0.02)));
                    float4 cb = UnityObjectToClipPos(CurvePoint(a, c, b, saturate(t - 0.02)));
                    float2 dir = (cn.xy / cn.w - cb.xy / cb.w) * _ScreenParams.xy;
                    float len = length(dir);
                    float2 nrm = len > 1e-5 ? float2(-dir.y, dir.x) / len : float2(0, 1);

                    float brush = pow(saturate(sin(UNITY_PI * t)), 0.6) * lerp(1.0, 0.55, t);
                    float prof = max(lerp(1.0, brush, taper), 0.06);
                    float halfPx = 0.5 * width * prof * _ScreenParams.y;
                    float2 off = nrm * halfPx * 2.0 / _ScreenParams.xy * cp.w;

                    o.position = cp + float4(off, 0, 0);
                    o.uvw = float3(t, 1.0, alpha);
                    s.Append(o);
                    o.position = cp - float4(off, 0, 0);
                    o.uvw = float3(t, -1.0, alpha);
                    s.Append(o);
                }
                s.RestartStrip();
            }

            [maxvertexcount(42)]
            void geom(point v2g p[1], inout TriangleStream<g2f> s)
            {
                // pick this joint's stroke, then draw it with a single Stroke call
                // (one call keeps the geometry shader small and fast to compile)
                uint id = p[0].id;
                float w = _StrokeWidth;
                float3 a = 0, m = 0, b = 0;
                float width = 0, alpha = 1.0, taper = 1.0;
                if (id == J_HEAD)          // spine: one big sweeping curve head -> neck -> waist
                {
                    a = J(J_HEAD); m = J(J_NECK); b = J(J_WAIST); width = w * 1.3;
                }
                else if (id == J_LELBOW)   // arms: shoulder -> elbow -> wrist
                {
                    a = J(J_LSHOULDER); m = J(J_LELBOW); b = J(J_LWRIST); width = w;
                }
                else if (id == J_RELBOW)
                {
                    a = J(J_RSHOULDER); m = J(J_RELBOW); b = J(J_RWRIST); width = w;
                }
                else if (id == J_LKNEE)    // legs: hip -> knee -> foot
                {
                    a = J(J_LHIP); m = J(J_LKNEE); b = J(J_LFOOT); width = w * 1.1;
                }
                else if (id == J_RKNEE)
                {
                    a = J(J_RHIP); m = J(J_RKNEE); b = J(J_RFOOT); width = w * 1.1;
                }
                else if (id == J_LWRIST)   // great arc from hand to hand through the neck
                {
                    a = J(J_LWRIST); m = J(J_NECK); b = J(J_RWRIST); width = w * 0.3; alpha = 0.75;
                }
                else if (id == J_NECK)     // shoulder bar
                {
                    a = J(J_LSHOULDER); m = J(J_NECK); b = J(J_RSHOULDER); width = w * 0.6;
                }
                else if (id == J_WAIST)    // pelvis bowl, bending downwards
                {
                    a = J(J_LHIP); b = J(J_RHIP);
                    m = 1.5 * (0.5 * (a + b)) - 0.5 * J(J_WAIST); width = w * 0.7;
                }
                else if (id == J_LFOOT || id == J_RFOOT)   // construction diagonals crossing the figure
                {
                    float3 from = id == J_LFOOT ? J(J_LFOOT) : J(J_RFOOT);
                    float3 to = id == J_LFOOT ? J(J_RWRIST) : J(J_LWRIST);
                    float3 d = to - from;
                    a = from - d * 0.3; b = to + d * 0.3; m = 0.5 * (a + b);
                    width = w * 0.12; alpha = 0.55; taper = 0.15;
                }
                // force lines: thin straight lines carrying the movement beyond the body
                else if (id == J_LSHOULDER || id == J_RWRIST)   // forearm thrust out of the hand
                {
                    float3 from = id == J_LSHOULDER ? J(J_LELBOW) : J(J_RELBOW);
                    float3 to = id == J_LSHOULDER ? J(J_LWRIST) : J(J_RWRIST);
                    a = from; b = to + (to - from) * 1.2; m = 0.5 * (a + b);
                    width = w * 0.15; alpha = 0.6; taper = 0.6;
                }
                else if (id == J_LANKLE || id == J_RANKLE)      // shin thrust out of the foot
                {
                    float3 from = id == J_LANKLE ? J(J_LKNEE) : J(J_RKNEE);
                    float3 to = id == J_LANKLE ? J(J_LFOOT) : J(J_RFOOT);
                    a = from; b = to + (to - from) * 0.8; m = 0.5 * (a + b);
                    width = w * 0.15; alpha = 0.6; taper = 0.6;
                }
                else if (id == J_RCOLLAR || id == J_LHIP || id == J_RSHOULDER)
                {
                    // shoulder axis, hip axis and hand-to-hand chord, extended on both sides
                    float3 from, to; float ext;
                    if (id == J_RCOLLAR) { from = J(J_LSHOULDER); to = J(J_RSHOULDER); ext = 0.9; }
                    else if (id == J_LHIP) { from = J(J_LHIP); to = J(J_RHIP); ext = 1.4; }
                    else { from = J(J_LWRIST); to = J(J_RWRIST); ext = 0.35; }
                    float3 d = to - from;
                    a = from - d * ext; b = to + d * ext; m = 0.5 * (a + b);
                    width = w * 0.1; alpha = 0.5; taper = 0.15;
                }
                else if (id == J_RHIP)     // body axis: head down to between the feet
                {
                    float3 from = J(J_HEAD);
                    float3 to = 0.5 * (J(J_LFOOT) + J(J_RFOOT));
                    float3 d = to - from;
                    a = from - d * 0.25; b = to + d * 0.25; m = 0.5 * (a + b);
                    width = w * 0.1; alpha = 0.45; taper = 0.15;
                }
                else
                {
                    return;
                }
                Stroke(a, m, b, width, alpha, taper, s);
            }

            float4 frag(g2f i) : SV_Target
            {
                float fade = 1.0 - _SkeletonSize / 3.5;
                if (fade < 0.01)
                {
                    discard;
                }
                float across = abs(i.uvw.y);
                float edge = 1.0 - smoothstep(0.65, 1.0, across);
                // dry-brush streaks appearing toward the tail of the stroke
                float lane = floor((i.uvw.y * 0.5 + 0.5) * 9.0);
                float streak = frac(sin(lane * 91.7 + 3.1) * 43758.5453);
                float dry = smoothstep(0.7, 1.0, i.uvw.x) * step(streak, 0.4);
                float a = edge * (1.0 - dry) * i.uvw.z * fade * _InkColor.a;
                if (a < 0.003)
                {
                    discard;
                }
                return float4(_InkColor.rgb, a);
            }
            ENDCG
        }
        Pass
        {
            Tags
            {
                "Queue"="Transparent" "IgnoreProjector"="True" "RenderType"="Transparent"
            }
            ZWrite Off
            Blend SrcAlpha OneMinusSrcAlpha
            Cull front
            LOD 100
            CGPROGRAM
            #pragma target 4.6

            #pragma vertex vert
            #pragma geometry geom
            #pragma fragment frag multi_compile_instancing
            #include "Packages/jp.keijiro.noiseshader/Shader/Common.hlsl"
            #include "Packages/jp.keijiro.noiseshader/Shader/ClassicNoise3D.hlsl"
            #include "UnityCG.cginc"

           	struct PS_INPUT
			{
				float4 position : SV_POSITION;
				uint instance : SV_InstanceID;
				float2 keep : TEXCOORD0;
			};
            float _SkeletonSize;

		    Buffer<float> particleBuffer;
		    Buffer<int> segmentBuffer;
            float rand(in float2 uv)
            {
                float2 noise = (frac(sin(dot(uv, float2(12.9898, 78.233) * 2.0)) * 43758.5453));
                return abs(noise.x + noise.y) * 0.5;
            }

            uniform uint _Width;
            uniform uint _WidthTex;
            uniform uint _Height;
            uniform uint _HeightTex;
            uniform float3 _CamPos;
            uint _Offset;
            float _MaxSize;
            
            PS_INPUT vert(uint instance_id : SV_instanceID)
            {
                PS_INPUT o = (PS_INPUT)0;
                // const uint initPoint = _Width * _Height * _CurrentFrame;
                o.position = float4((_CamPos.x + _Width / 2.0) / 200.0 - instance_id % _Width / 200.0,
                                    (_CamPos.y + _Height / 2.0) / 200.0 - instance_id / _Width / 200.0,
                                    1, 1.0f);
                // instance_id = instance_id / 2;
                o.instance = int(instance_id);
                
                if (segmentBuffer[instance_id] > 0)
                {
                    o.keep = float2(-1, 0);
                }
                else if ((instance_id % _Offset == 0 || instance_id % (_WidthTex * _Offset) == 0) && (instance_id + _Offset)
                    < (_WidthTex * _HeightTex) && ((int)instance_id - (int)_Offset) >= 0 &&(instance_id + _WidthTex * _Offset) <
                    (_WidthTex * _HeightTex) && ((int)instance_id - _WidthTex * (int)_Offset) >= 0)
                {
                    o.keep = float2(-1, 0);
                    if (segmentBuffer[(instance_id - _Offset)] == 0 && segmentBuffer[(instance_id + _Offset)] > 0 &&
                        ((instance_id - _Offset) % _Width < _Width - _Offset && (instance_id + _Offset) % _Width > _Offset))
                    {
                        o.keep.y = (float)(instance_id - _Offset);
                        // o.keep.x = initPoint;
                        o.keep.x = 0;
                    }
                    else if (segmentBuffer[(instance_id + _Offset)] == 0 && segmentBuffer[(instance_id - _Offset)] > 0 &&
                        ((instance_id - _Offset) % _Width < _Width - _Offset && (instance_id + _Offset) % _Width > _Offset))
                    {
                        o.keep.y = (float)(instance_id + _Offset);
                        // o.keep.x = initPoint;
                        o.keep.x = 0;
                    }
                    else if (segmentBuffer[(instance_id - _WidthTex * _Offset)] == 0 && segmentBuffer[(instance_id + _WidthTex * _Offset)] > 0)
                    {
                        o.keep.y = (float)(instance_id - _WidthTex * _Offset);
                         // o.keep.x = initPoint;
                        o.keep.x = 0;
                    }
                    else if (segmentBuffer[(instance_id + _WidthTex * _Offset)] == 0 && segmentBuffer[(instance_id - _WidthTex * _Offset)] > 0)
                    {
                        o.keep.y = (float)(instance_id + _WidthTex * _Offset);
                        // o.keep.x = initPoint;
                        o.keep.x = 0;
                    }
                }
                else
                {
                    o.keep = float2(-1, 0);
                }
                return o;
            }
            
            void AddLine(point PS_INPUT o, inout LineStream<PS_INPUT> lineStream, float4 pos1, float4 pos2,
                           int nbVertex)
            {
                float4 x = pos1;
                float4 y = pos2;
                o.position = x;
                lineStream.Append(o);
                float4 dir = y - x;
                for (int i = 1; i < nbVertex; i++)
                {
                    float4 p = x + dir * ((float)i / (float)nbVertex);
                    o.position = p;
                    lineStream.Append(o);
                }
                o.position = y;
                lineStream.Append(o);
                lineStream.RestartStrip();
            }
            
            [maxvertexcount(12)]
            void geom(point PS_INPUT p[1], inout LineStream<PS_INPUT> lineStream)
            {
                PS_INPUT o;
                o.keep = p[0].keep;
                if (o.keep.x == -1)
                {
                    return;
                }
                o.instance = p[0].instance;
                float4 pos2 = float4((_CamPos.x + _Width / 2.0) / 200.0 - o.keep.y % _Width / 200.0,
                                    (_CamPos.y + _Height / 2.0) / 200.0 - o.keep.y / _Width / 200.0,
                                    1, 1.0f);
                const int nbVertex = clamp(_SkeletonSize, 0, 10);
                float4 pos1 = UnityObjectToClipPos(p[0].position);
                float4 pos2Clip = UnityObjectToClipPos(pos2);
                AddLine(o, lineStream,  pos1,pos2Clip, nbVertex);
            }

            float CalcLuminance(float3 color)
            {
                return dot(color, float3(0.299f, 0.587f, 0.114f)) * 3;
            }

            struct region
            {
                int x1, y1, x2, y2;
            };

            float4 frag(PS_INPUT i) : COLOR
            {
                if (i.keep.x == -1)
                {
                    discard;
                    return (float4(0,0,0,0));
                }
                // float2 uv = float2(float(i.instance % _WidthTex) / (float)_WidthTex,
                //                    float(i.instance / _WidthTex) / (float)_HeightTex);
                // float4 col = tex2D(_MainTex, uv);
                // col = saturate(col) * CalcLuminance(col);
                // col.xyz = max(col.x, max(col.y, col.z));
                return (float4(1,1,1,(1 - _SkeletonSize / _MaxSize)));
            }
            ENDCG
        }
         Pass
        {
            Tags
            {
                "Queue"="Transparent" "IgnoreProjector"="True" "RenderType"="Transparent"
            }
            ZWrite Off
            Blend SrcAlpha OneMinusSrcAlpha
            Cull back
            LOD 100
            CGPROGRAM
            #pragma target 4.6

            #pragma vertex vert
            #pragma geometry geom
            #pragma fragment frag multi_compile_instancing
            #include "Packages/jp.keijiro.noiseshader/Shader/Common.hlsl"
            #include "Packages/jp.keijiro.noiseshader/Shader/ClassicNoise3D.hlsl"
            #include "UnityCG.cginc"

            // Pixel shader input
            struct PS_INPUT
            {
                float4 position : SV_POSITION;
                uint instance : SV_InstanceID;
                float2 keep : TEXCOORD0;
                float2 alpha : TEXCOORD1;
            };

            // Particle's data, shared with the compute shader
            Buffer<float> particleBuffer;
            Buffer<int> segmentBuffer;
            RWBuffer<float3> oldParticles;
            #ifdef SHADER_API_D3D11
            struct Joints
            {
                float3 Pos;
                float3x3 Matrice;
                float Size;
            };

            StructuredBuffer<Joints> _Skeleton;
            #endif
            float _SkeletonSize;

            // Properties variables
            uniform int _Width;
            uniform int _Height;
            uniform float3 _CamPos;
            uniform float _Rotation;
            float _Radius;
            float _RadiusParticles;
            uint _MaxFrame;
            int _CurrentFrame;

            float rand(in float2 uv)
            {
                float2 noise = (frac(sin(dot(uv, float2(12.9898, 78.233) * 2.0)) * 43758.5453));
                return abs(noise.x + noise.y) * 0.5;
            }

            PS_INPUT vert(uint instance_id : SV_instanceID)
            {
                PS_INPUT o = (PS_INPUT)0;
                uint index = 0;
                for (uint j = _CurrentFrame; index < _MaxFrame; j = j == 0 ? _MaxFrame - 1 : j - 1)
                {
                    if (segmentBuffer[_Width * _Height * j + instance_id] != 1 || instance_id % (30 * int(index + 1)) > 0)
                    {
                        o.keep.y = 0;
                    }
                    else
                    {
                        o.keep.y = index + 1;
                        break;
                    }
                    index++;
                }
                if (o.keep.y == 0)
                {
                    o.keep.x = 0;
                    return (o);
                }
                o.instance = int(instance_id);
                o.position = float4((_CamPos.x + _Width / 2.0) / 200.0 - instance_id % _Width / 200.0,
                                    (_CamPos.y + _Height / 2.0) / 200.0 - instance_id / _Width / 200.0,
                                    _CamPos.z - particleBuffer[_Width * _Height * o.keep.y + instance_id] / 1500.0, 1.0f);
                float3 pos = UnityObjectToClipPos(o.position);

                for (uint i = 0; i < 18; i++)
                {
                    float3 posSkelet = UnityObjectToClipPos(_Skeleton[i].Pos);
                    float dist = distance(posSkelet, pos);
                    if (o.keep.y > 0 && dist < _SkeletonSize)
                    {
                        o.keep.x = saturate(dist * (_SkeletonSize / 2));
                       
                        break;
                    }
                    else
                    {
                        o.keep.x = 0;
                    }
                }
                if (o.keep.x == 0)
                {
                    return o;
                }
             
                o.keep.y = index;
                return o;
            }

            void AddLine(point PS_INPUT o, inout LineStream<PS_INPUT> lineStream, float4 pos, int index, int nbVertex, int stride)
            {
                o.position = pos;
                o.alpha.x = 0.5;
                lineStream.Append(o);
                for (int i = 1; i < nbVertex; i++)
                {
                    o.alpha.x -= o.alpha.x / nbVertex;
                    float3 x = UnityObjectToClipPos(_Skeleton[index + stride * (i)].Pos).xyz;
                    float3 y = UnityObjectToClipPos(_Skeleton[index + stride * (i - 1)].Pos).xyz;
                    if (distance(x, y) > 0.2 || distance(x, y) < 0.05)
                    {
                        break;
                    }
                    pos.xyz += (x - y);
                    o.position = pos;
                    lineStream.Append(o);
                }
                // lineStream.RestartStrip();
            }
            
            [maxvertexcount(30)]
            void geom(point PS_INPUT p[1], inout LineStream<PS_INPUT> lineStream)
            {
                PS_INPUT o;
                o.instance = p[0].instance;
                if (p[0].keep.x == 0)
                {
                    return;
                }
                o.keep.x = p[0].keep.x;
                o.keep.y = p[0].keep.y;
                float4 position = UnityObjectToClipPos(float4(p[0].position.x, p[0].position.y, p[0].position.z, p[0].position.w));
                int index = 0;
                float distTotal = 5;
                for (int i = 0; i < 18; i++)
                {
                    float3 posSkelet = UnityObjectToClipPos(_Skeleton[i].Pos);
                    float dist = distance(posSkelet, position);
                    if (dist < distTotal)
                    {
                        index = i;
                        distTotal = dist;
                    }
                }
                o.alpha.y = 0;
                AddLine(o, lineStream, position, index, _MaxFrame, 18);
            }
            

            float4 frag(PS_INPUT i) : COLOR
            {
                if (i.keep.x == 0 || i.alpha.x == 0)
                {
                    discard;
                }
                return (float4(1, 1, 1, i.alpha.x));
            }
            ENDCG
        }
           Pass
        {
            Tags
            {
                "Queue"="Transparent" "IgnoreProjector"="True" "RenderType"="Transparent"
            }
            ZWrite Off
            Blend SrcAlpha OneMinusSrcAlpha
            Cull back
            LOD 100
            CGPROGRAM
            #pragma target 4.6

            #pragma vertex vert
            #pragma geometry geom
            #pragma fragment frag multi_compile_instancing
            #include "Packages/jp.keijiro.noiseshader/Shader/Common.hlsl"
            #include "Packages/jp.keijiro.noiseshader/Shader/ClassicNoise3D.hlsl"
            #include "UnityCG.cginc"

            // Pixel shader input
            struct PS_INPUT
            {
                float4 position : SV_POSITION;
                uint instance : SV_InstanceID;
                float2 keep : TEXCOORD0;
                float2 alpha : TEXCOORD1;
            };

            // Particle's data, shared with the compute shader
            Buffer<float> particleBuffer;
            Buffer<int> segmentBuffer;
            RWBuffer<float3> oldParticles;
            #ifdef SHADER_API_D3D11
            struct Joints
            {
                float3 Pos;
                float3x3 Matrice;
                float Size;
            };

            StructuredBuffer<Joints> _Skeleton;
            #endif
            float _SkeletonSize;

            // Properties variables
            uniform int _Width;
            uniform int _Height;
            uniform float3 _CamPos;
            uniform float _Rotation;
            float _Radius;
            float _RadiusParticles;
            uint _MaxFrame;
            int _CurrentFrame;

            float rand(in float2 uv)
            {
                float2 noise = (frac(sin(dot(uv, float2(12.9898, 78.233) * 2.0)) * 43758.5453));
                return abs(noise.x + noise.y) * 0.5;
            }

            PS_INPUT vert(uint instance_id : SV_instanceID)
            {
                PS_INPUT o = (PS_INPUT)0;
                uint index = 0;
                for (uint j = _CurrentFrame; index < _MaxFrame; j = j == 0 ? _MaxFrame - 1 : j - 1)
                {
                    if (segmentBuffer[_Width * _Height * j + instance_id] != 1 || instance_id % (30 * int(index + 1)) > 0)
                    {
                        o.keep.y = 0;
                    }
                    else
                    {
                        o.keep.y = index + 1;
                        break;
                    }
                    index++;
                }
                if (o.keep.y == 0)
                {
                    o.keep.x = 0;
                    return (o);
                }
                o.instance = int(instance_id);
                o.position = float4((_CamPos.x + _Width / 2.0) / 200.0 - instance_id % _Width / 200.0,
                                    (_CamPos.y + _Height / 2.0) / 200.0 - instance_id / _Width / 200.0,
                                    _CamPos.z - particleBuffer[_Width * _Height * o.keep.y + instance_id] / 3000.0 - 2.0, 1.0f);
                float3 pos = UnityObjectToClipPos(o.position);

                for (uint i = 0; i < 18; i++)
                {
                    float3 posSkelet = UnityObjectToClipPos(_Skeleton[i].Pos);
                    float dist = distance(posSkelet, pos);
                    if (o.keep.y > 0 && dist < _SkeletonSize)
                    {
                        o.keep.x = saturate(dist * (_SkeletonSize / 2));
                       
                        break;
                    }
                    else
                    {
                        o.keep.x = 0;
                    }
                }
                if (o.keep.x == 0)
                {
                    return o;
                }
             
                o.keep.y = index;
                return o;
            }

            void AddLine(point PS_INPUT o, inout LineStream<PS_INPUT> lineStream, float4 pos, int index, int nbVertex, int stride)
            {
                o.position = pos;
                o.alpha.x = 0.5;
                lineStream.Append(o);
                for (int i = 1; i < nbVertex; i++)
                {
                    o.alpha.x -= o.alpha.x / nbVertex;
                    float3 x = UnityObjectToClipPos(_Skeleton[index + stride * (i)].Pos).xyz;
                    float3 y = UnityObjectToClipPos(_Skeleton[index + stride * (i - 1)].Pos).xyz;
                    if (distance(x, y) > 0.2 || distance(x, y) < 0.05)
                    {
                        break;
                    }
                    pos.xyz += (x - y);
                    o.position = pos;
                    lineStream.Append(o);
                }
                // lineStream.RestartStrip();
            }
            
            [maxvertexcount(30)]
            void geom(point PS_INPUT p[1], inout LineStream<PS_INPUT> lineStream)
            {
                PS_INPUT o;
                o.instance = p[0].instance;
                if (p[0].keep.x == 0)
                {
                    return;
                }
                o.keep.x = p[0].keep.x;
                o.keep.y = p[0].keep.y;
                float4 position = UnityObjectToClipPos(float4(p[0].position.x, p[0].position.y, p[0].position.z, p[0].position.w));
                int index = 0;
                float distTotal = 5;
                for (int i = 0; i < 18; i++)
                {
                    float3 posSkelet = UnityObjectToClipPos(_Skeleton[i].Pos);
                    float dist = distance(posSkelet, position);
                    if (dist < distTotal)
                    {
                        index = i;
                        distTotal = dist;
                    }
                }
                o.alpha.y = 0;
                AddLine(o, lineStream, position, index, _MaxFrame, 18);
            }
            

            float4 frag(PS_INPUT i) : COLOR
            {
                if (i.keep.x == 0 || i.alpha.x == 0)
                {
                    discard;
                }
                return (float4(1, 1, 1, i.alpha.x));
            }
            ENDCG
        }
        Pass
        {
            // Kandinsky "points": the head is an open ink circle,
            // hands, feet and bends of the limbs are round ink dots.
            Tags
            {
                "Queue"="Transparent" "IgnoreProjector"="True" "RenderType"="Transparent"
            }
            ZWrite Off
            Blend SrcAlpha OneMinusSrcAlpha
            Cull Off
            LOD 100
            CGPROGRAM
            #pragma target 4.6

            #pragma vertex vert
            #pragma geometry geom
            #pragma fragment frag
            #include "UnityCG.cginc"

            struct Joints
            {
                float3 Pos;
                float3x3 Matrice;
                float Size;
            };

            StructuredBuffer<Joints> _Skeleton;
            float _SkeletonSize;
            float _RadiusParticles;
            float4 _InkColor;

            // quad scale per joint (0 = no dot), order of SendSkeletonToShader._jointsInfo
            static const float kDotScale[18] =
            {
                3.0,            // head
                0.0, 0.0,       // left collar, left shoulder
                0.35, 0.7,      // left elbow, left wrist
                0.0, 0.0,       // right collar, right shoulder
                0.35, 0.7,      // right elbow, right wrist
                0.5,            // waist
                0.0, 0.35,      // left hip, left knee
                0.0, 0.7,       // left ankle, left foot
                0.0, 0.35,      // right hip, right knee
                0.0, 0.7        // right ankle, right foot
            };

            struct v2g
            {
                float4 position : POSITION;
                uint id : TEXCOORD0;
            };

            struct g2f
            {
                float4 position : SV_POSITION;
                float3 uvk : TEXCOORD0; // xy: quad uv, z: 1 for the head
            };

            v2g vert(uint instance_id : SV_instanceID)
            {
                v2g o;
                o.position = float4(_Skeleton[instance_id].Pos, 1.0);
                o.id = instance_id;
                return o;
            }

            [maxvertexcount(4)]
            void geom(point v2g p[1], inout TriangleStream<g2f> triStream)
            {
                float scale = kDotScale[p[0].id];
                if (scale <= 0.0)
                {
                    return;
                }
                g2f o;
                o.uvk.z = p[0].id == 0 ? 1.0 : 0.0;
                float3 position = p[0].position.xyz;
                float3 up = float3(0, 1, 0);
                float3 look = _WorldSpaceCameraPos - position;
                look.y = 0;
                look = normalize(look);
                float3 right = cross(up, look);
                float halfS = 0.5f * _RadiusParticles * scale;

                o.position = UnityObjectToClipPos(position + halfS * right - halfS * up);
                o.uvk.xy = float2(1.0f, 0.0f);
                triStream.Append(o);
                o.position = UnityObjectToClipPos(position + halfS * right + halfS * up);
                o.uvk.xy = float2(1.0f, 1.0f);
                triStream.Append(o);
                o.position = UnityObjectToClipPos(position - halfS * right - halfS * up);
                o.uvk.xy = float2(0.0f, 0.0f);
                triStream.Append(o);
                o.position = UnityObjectToClipPos(position - halfS * right + halfS * up);
                o.uvk.xy = float2(0.0f, 1.0f);
                triStream.Append(o);
            }

            float4 frag(g2f i) : SV_Target
            {
                float fade = 1.0 - _SkeletonSize / 3.5;
                if (fade < 0.01)
                {
                    discard;
                }
                float r = length(i.uvk.xy * 2.0 - 1.0);
                float aa = max(fwidth(r), 1e-4);
                float4 col;
                if (i.uvk.z > 0.5)
                {
                    // head: thin open ink circle
                    float ring = 1.0 - smoothstep(0.05 - aa, 0.05 + aa, abs(r - 0.85));
                    col = float4(_InkColor.rgb, ring * _InkColor.a);
                }
                else
                {
                    float disc = 1.0 - smoothstep(0.9 - aa, 0.9 + aa, r);
                    col = float4(_InkColor.rgb, disc * _InkColor.a);
                }
                col.a *= fade;
                if (col.a < 0.003)
                {
                    discard;
                }
                return col;
            }
            ENDCG
        }
        Pass
        {
            // Wire cubes at each joint (drawn by SendSkeletonToShader as pass 6)
            Tags
            {
                "Queue"="Transparent" "IgnoreProjector"="True" "RenderType"="Transparent"
            }
            ZWrite Off
            Blend SrcAlpha OneMinusSrcAlpha
            Cull front
            LOD 100
            CGPROGRAM
            #pragma target 4.6

            #pragma vertex vert
            #pragma geometry geom
            #pragma fragment frag multi_compile_instancing
            #include "Packages/jp.keijiro.noiseshader/Shader/Common.hlsl"
            #include "Packages/jp.keijiro.noiseshader/Shader/ClassicNoise3D.hlsl"
            #include "UnityCG.cginc"

            // Pixel shader input
            struct PS_INPUT
            {
                float4 position : SV_POSITION;
                uint instance : SV_InstanceID;
            };

            struct Joints
            {
                float3 Pos;
                float3x3 Matrice;
                float Size;
            };

            StructuredBuffer<Joints> _Skeleton;
            float _SkeletonSize;
            float  _SizeCube;

            float rand(in float2 uv)
            {
                float2 noise = (frac(sin(dot(uv, float2(12.9898, 78.233) * 2.0)) * 43758.5453));
                return abs(noise.x + noise.y) * 0.5;
            }

            // Vertex shader
            PS_INPUT vert(uint instance_id : SV_instanceID)
            {
                PS_INPUT o;
                // Position
                o.position = float4(_Skeleton[instance_id].Pos, 1.0);
                o.instance = int(instance_id);
                return o;
            }

            float map(float value, float min1, float max1, float min2, float max2)
            {
                // Convert the current value to a percentage
                // 0% - min1, 100% - max1
                float perc = (value - min1) / (max1 - min1);

                // Do the same operation backwards with min2 and max2
                float val = perc * (max2 - min2) + min2;
                return (val);
            }


            void AddLine(point PS_INPUT o, inout LineStream<PS_INPUT> lineStream, float4 pos1, float4 pos2,
                           int nbVertex)
            {
                float4 x = pos1;
                float4 y = pos2;
                o.position = x;
                lineStream.Append(o);
                float4 dir = y - x;
                int cNb = clamp(nbVertex, 0, 12);
                for (int i = 1; i < cNb; i++)
                {
                    float4 p = x + dir * ((float)i / (float)cNb);
                    o.position = p + PeriodicNoise(float3(rand(p.xy), rand(p.yz), rand(p.xz)),
                                                   sin(_Time.xxx / 1000) * 20) / 15;
                    lineStream.Append(o);
                }
                o.position = y;
                lineStream.Append(o);
                lineStream.RestartStrip();
            }

            [maxvertexcount(156)]
            void geom(point PS_INPUT p[1], inout LineStream<PS_INPUT> lineStream)
            {
                PS_INPUT o;
                o.instance = p[0].instance;
                const int nbVertex = clamp(_SkeletonSize * 10, 0, 20);
                const float size = _SizeCube;
                float3 top = size / 2;
                float3 bottom = -size / 2;
                float4 pos = p[0].position;
                float3x3 mat = _Skeleton[p[0].instance].Matrice;
                const float4 A = UnityObjectToClipPos(mul(mat, float3(bottom.x, top.y, top.z)) + pos); // + noise1;
                const float4 B = UnityObjectToClipPos(mul(mat, float3(top.x, top.y, top.z)) + pos); // + noise1;
                const float4 C = UnityObjectToClipPos(mul(mat, float3(bottom.x, top.y, bottom.z)) + pos); // + noise1;
                const float4 D = UnityObjectToClipPos(mul(mat, float3(top.x, top.y, bottom.z)) + pos); // + noise1;
                const float4 E = UnityObjectToClipPos(mul(mat, float3(top.x, bottom.y, bottom.z)) + pos); // + noise2;
                const float4 F = UnityObjectToClipPos(mul(mat, float3(top.x, bottom.y, top.z)) + pos); // + noise2;
                const float4 G = UnityObjectToClipPos(mul(mat, float3(bottom.x, bottom.y, top.z)) + pos); // + noise2;
                const float4 H = UnityObjectToClipPos(mul(mat, float3(bottom.x, bottom.y, bottom.z)) + pos);
                AddLine(o, lineStream, A, G, nbVertex);
                AddLine(o, lineStream, G, F, nbVertex);
                AddLine(o, lineStream, F, B, nbVertex);
                AddLine(o, lineStream, B, A, nbVertex);
                AddLine(o, lineStream, C, H, nbVertex);
                AddLine(o, lineStream, H, E, nbVertex);
                AddLine(o, lineStream, E, D, nbVertex);
                AddLine(o, lineStream, D, C, nbVertex);
                AddLine(o, lineStream, A, C, nbVertex);
                AddLine(o, lineStream, G, H, nbVertex);
                AddLine(o, lineStream, F, E, nbVertex);
                AddLine(o, lineStream, B, D, nbVertex);

                
            }

            // Pixel shader
            float4 frag(PS_INPUT i) : COLOR
            {
                float w = 1.0 - _SkeletonSize / 3.5;
                if (w < 0.01)
                {
                    discard;
                }
                return (float4(1.0, 1.0, 1.0, w));
            }
            ENDCG
        }
    }
    Fallback Off
}
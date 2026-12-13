using System.Collections.Generic;
using UnityEngine;
using UnityEngine.Experimental.Rendering;
using UnityEngine.Rendering;
using UnityEngine.Rendering.RenderGraphModule;
using UnityEngine.Rendering.RenderGraphModule.Util;
using UnityEngine.Rendering.Universal;

/// <summary>
/// Remanence plein ecran : la camera garde en memoire les anciennes frames.
/// Pilote par <see cref="Persistence"/> (0 = aucune memoire). Aucune configuration de scene
/// ni de Renderer n'est necessaire : la passe est injectee sur chaque camera de jeu "Base".
/// </summary>
public static class FrameMemory
{
    /// <summary>Part de l'image precedente gardee a chaque frame (0 = off, proche de 1 = memoire tres longue).</summary>
    public static float Persistence;

    /// <summary>0 = fondu type pose longue, 1 = remanence lumineuse (les zones claires persistent).</summary>
    public static float Lighten = 0.5f;

    const string k_ShaderName = "Hidden/Somaesthesia/FrameMemory";

    static Material s_Material;
    static bool s_Registered;
    static bool s_MissingShaderLogged;
    static readonly Dictionary<Camera, FrameMemoryPass> s_Passes = new Dictionary<Camera, FrameMemoryPass>();

    [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.SubsystemRegistration)]
    static void Init()
    {
        ReleaseAll();
        Persistence = 0f;
        if (s_Registered)
            return;
        RenderPipelineManager.beginCameraRendering += OnBeginCameraRendering;
        Application.quitting += ReleaseAll;
        s_Registered = true;
    }

    static void OnBeginCameraRendering(ScriptableRenderContext context, Camera camera)
    {
        if (!Application.isPlaying || camera.cameraType != CameraType.Game)
            return;

        var cameraData = camera.GetUniversalAdditionalCameraData();
        if (cameraData == null || cameraData.renderType != CameraRenderType.Base)
            return;

        s_Passes.TryGetValue(camera, out var pass);

        if (Persistence <= 0.0001f)
        {
            // Plus de memoire : on libere l'historique pour repartir d'une image propre.
            pass?.Release();
            return;
        }

        if (s_Material == null)
        {
            var shader = Shader.Find(k_ShaderName);
            if (shader == null)
            {
                if (!s_MissingShaderLogged)
                    Debug.LogWarning($"FrameMemory : shader '{k_ShaderName}' introuvable.");
                s_MissingShaderLogged = true;
                return;
            }
            s_Material = CoreUtils.CreateEngineMaterial(shader);
        }

        if (pass == null)
        {
            pass = new FrameMemoryPass(s_Material);
            s_Passes[camera] = pass;
        }

        pass.persistence = Mathf.Clamp01(Persistence);
        pass.lighten = Mathf.Clamp01(Lighten);
        cameraData.scriptableRenderer.EnqueuePass(pass);
    }

    static void ReleaseAll()
    {
        foreach (var pass in s_Passes.Values)
            pass.Release();
        s_Passes.Clear();
        CoreUtils.Destroy(s_Material);
        s_Material = null;
    }

    sealed class FrameMemoryPass : ScriptableRenderPass
    {
        static readonly int s_HistoryTex = Shader.PropertyToID("_HistoryTex");
        static readonly int s_Persistence = Shader.PropertyToID("_Persistence");
        static readonly int s_Lighten = Shader.PropertyToID("_Lighten");

        readonly Material _material;
        RTHandle _previous;
        RTHandle _next;
        bool _hasHistory;

        public float persistence;
        public float lighten;

        class PassData
        {
            public TextureHandle current;
            public RTHandle history;
            public Material material;
            public float persistence;
            public float lighten;
        }

        public FrameMemoryPass(Material material)
        {
            _material = material;
            renderPassEvent = RenderPassEvent.BeforeRenderingPostProcessing;
            requiresIntermediateTexture = true;
        }

        public void Release()
        {
            _previous?.Release();
            _next?.Release();
            _previous = null;
            _next = null;
            _hasHistory = false;
        }

        public override void RecordRenderGraph(RenderGraph renderGraph, ContextContainer frameData)
        {
            var resources = frameData.Get<UniversalResourceData>();
            if (resources.isActiveTargetBackBuffer)
                return;

            var cameraData = frameData.Get<UniversalCameraData>();
            var desc = cameraData.cameraTargetDescriptor;
            desc.depthBufferBits = 0;
            desc.depthStencilFormat = GraphicsFormat.None;
            desc.msaaSamples = 1;
            desc.useMipMap = false;

            bool reallocated = RenderingUtils.ReAllocateHandleIfNeeded(ref _previous, desc, FilterMode.Bilinear, TextureWrapMode.Clamp, name: "_FrameMemoryA");
            reallocated |= RenderingUtils.ReAllocateHandleIfNeeded(ref _next, desc, FilterMode.Bilinear, TextureWrapMode.Clamp, name: "_FrameMemoryB");
            if (reallocated)
                _hasHistory = false;

            TextureHandle current = resources.activeColorTexture;
            TextureHandle previous = renderGraph.ImportTexture(_previous);
            TextureHandle next = renderGraph.ImportTexture(_next);

            // Premiere frame : la memoire demarre sur l'image courante (pas de fondu depuis le noir).
            if (!_hasHistory)
            {
                renderGraph.AddBlitPass(current, previous, Vector2.one, Vector2.zero, passName: "Frame Memory (init)");
                _hasHistory = true;
            }

            using (var builder = renderGraph.AddRasterRenderPass<PassData>("Frame Memory", out var data))
            {
                data.current = current;
                data.history = _previous;
                data.material = _material;
                data.persistence = persistence;
                data.lighten = lighten;

                builder.UseTexture(current, AccessFlags.Read);
                builder.UseTexture(previous, AccessFlags.Read);
                builder.SetRenderAttachment(next, 0, AccessFlags.Write);

                builder.SetRenderFunc((PassData d, RasterGraphContext ctx) =>
                {
                    d.material.SetTexture(s_HistoryTex, d.history);
                    d.material.SetFloat(s_Persistence, d.persistence);
                    d.material.SetFloat(s_Lighten, d.lighten);
                    Blitter.BlitTexture(ctx.cmd, d.current, new Vector4(1f, 1f, 0f, 0f), d.material, 0);
                });
            }

            // L'image avec memoire remplace l'image de la camera, puis devient l'historique.
            renderGraph.AddBlitPass(next, current, Vector2.one, Vector2.zero, passName: "Frame Memory (resolve)");
            (_previous, _next) = (_next, _previous);
        }
    }
}

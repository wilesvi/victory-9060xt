//! Native async reprojection: the vendor-neutral counterpart of the NGX
//! Reflex 2 Frame Warp path in [`super::record_warp`].
//!
//! The idea — decoupling look direction from the rendered frame rate by
//! reprojecting the finished 3D picture to the newest camera aim right
//! before display, as demonstrated by chazm's asynchronous-reprojection
//! mod for Cyberpunk 2077 — needs no vendor SDK: the look delta between
//! the rendered view and the predicted target view is a pure rotation
//! about the eye, and a pure rotation reprojects depth-independently (the
//! same clip-to-clip homography [`super::field`] already computes for the
//! DLSS-G distortion field). This module gathers the HUDless picture
//! through that homography with mirrored-edge bilinear sampling, into the
//! same UAV output the NGX kernel fills, so every caller of `record_warp`
//! (the direct present path and the frame-generation path alike) works
//! unchanged. The HUD is composited afterwards by the caller, as with NGX.
//!
//! Fallback only: where `nvngx_latewarp.dll` loads, NGX runs instead,
//! unless `BOGDY_FRAME_WARP_NATIVE=force`. `BOGDY_FRAME_WARP_NATIVE=0`
//! (or off/false/no) forbids the fallback. Any failure here records
//! nothing and the caller presents the unwarped frame.

use std::sync::{Arc, OnceLock};

use windows::Win32::Graphics::Direct3D12::*;
use windows::Win32::Graphics::Dxgi::Common::*;
use windows::core::s;

use super::{View, field};

/// How the native backend is selected (`BOGDY_FRAME_WARP_NATIVE`).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Pref {
    /// NGX where it loads, native where it does not (default).
    Auto,
    /// Always native, even where NGX is present (testing).
    Force,
    /// Never native; NGX or nothing.
    Never,
}

static PREF: OnceLock<Pref> = OnceLock::new();

pub(crate) fn pref() -> Pref {
    *PREF.get_or_init(|| match std::env::var("BOGDY_FRAME_WARP_NATIVE") {
        Ok(v) => match v.trim().to_ascii_lowercase().as_str() {
            "force" | "native" => Pref::Force,
            "0" | "off" | "false" | "no" | "disabled" => Pref::Never,
            _ => Pref::Auto,
        },
        Err(_) => Pref::Auto,
    })
}

/// Whether the native fallback may run at all.
pub(crate) fn available() -> bool {
    pref() != Pref::Never
}

const SLOTS: usize = 8;
const VIEWS: u32 = 2;

const SOURCE: &str = r#"
cbuffer Constants : register(b0) {
    row_major float4x4 target_to_rendered;
    uint2 size;
    uint2 src_size;
    uint srgb;
    uint padding;
};
Texture2D<float4> src : register(t0);
RWTexture2D<float4> dst : register(u0);

// Reflecting an out-of-range texel index about the edge (as the margin
// pass does for its padded copies): the warp exposes at most a few
// degrees beyond the rendered frame, and a reflected edge reads far
// better there than a smeared border texel.
int2 mirror_pixel(int2 p, int2 s) {
    return min(max(p, -1 - p), 2 * s - 1 - p);
}
float4 fetch(int2 p) {
    return src.Load(int3(mirror_pixel(p, int2(int(src_size.x), int(src_size.y))), 0));
}
float3 encode_srgb(float3 c) {
    // A sRGB SRV returns decoded linear values on Load; the output UAV is
    // the sRGB-stripped UNORM twin, so encode back (exact sRGB curve).
    float3 lo = clamp(c, 0.0, 1.0) * 12.92;
    float3 hi = 1.055 * pow(max(c, 0.0), 1.0 / 2.4) - 0.055;
    return lerp(hi, lo, step(c, float3(0.0031308, 0.0031308, 0.0031308)));
}

[numthreads(8, 8, 1)]
void main(uint3 id : SV_DispatchThreadID) {
    if (id.x >= size.x || id.y >= size.y) return;
    float2 uv = (float2(id.xy) + 0.5) / float2(size);
    float4 clip = float4(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, 0.0, 1.0);
    float4 sc = mul(clip, target_to_rendered);
    float2 suv = (sc.w > 1e-6) ? ((sc.xy / sc.w) * float2(0.5, -0.5) + 0.5) : uv;
    float2 p = suv * float2(src_size) - 0.5;
    int2 base = (int2)floor(p);
    float2 f = p - float2(base);
    float4 c = lerp(
        lerp(fetch(base), fetch(base + int2(1, 0)), f.x),
        lerp(fetch(base + int2(0, 1)), fetch(base + int2(1, 1)), f.x),
        f.y);
    if (srgb != 0u) c = float4(encode_srgb(c.rgb), c.a);
    dst[id.xy] = c;
}
"#;

#[repr(C)]
struct Constants {
    target_to_rendered: [f32; 16],
    size: [u32; 2],
    src_size: [u32; 2],
    srgb: u32,
    padding: u32,
}

const WORDS: u32 = (size_of::<Constants>() / 4) as u32;

/// The SRV format for the source picture and whether loads return
/// sRGB-decoded values the shader must re-encode for the UNORM output.
/// Mirrors the format mapping of the margin pass.
fn srv_format(format: DXGI_FORMAT) -> Option<(DXGI_FORMAT, bool)> {
    if format == DXGI_FORMAT_R8G8B8A8_TYPELESS || format == DXGI_FORMAT_R8G8B8A8_UNORM {
        Some((DXGI_FORMAT_R8G8B8A8_UNORM, false))
    } else if format == DXGI_FORMAT_R8G8B8A8_UNORM_SRGB {
        Some((DXGI_FORMAT_R8G8B8A8_UNORM_SRGB, true))
    } else if format == DXGI_FORMAT_B8G8R8A8_TYPELESS || format == DXGI_FORMAT_B8G8R8A8_UNORM {
        Some((DXGI_FORMAT_B8G8R8A8_UNORM, false))
    } else if format == DXGI_FORMAT_B8G8R8A8_UNORM_SRGB {
        Some((DXGI_FORMAT_B8G8R8A8_UNORM_SRGB, true))
    } else if format == DXGI_FORMAT_R10G10B10A2_TYPELESS || format == DXGI_FORMAT_R10G10B10A2_UNORM {
        Some((DXGI_FORMAT_R10G10B10A2_UNORM, false))
    } else if format == DXGI_FORMAT_R16G16B16A16_TYPELESS || format == DXGI_FORMAT_R16G16B16A16_FLOAT {
        Some((DXGI_FORMAT_R16G16B16A16_FLOAT, false))
    } else {
        None
    }
}

fn unorm_of(format: DXGI_FORMAT) -> DXGI_FORMAT {
    if format == DXGI_FORMAT_R8G8B8A8_UNORM_SRGB {
        DXGI_FORMAT_R8G8B8A8_UNORM
    } else if format == DXGI_FORMAT_B8G8R8A8_UNORM_SRGB {
        DXGI_FORMAT_B8G8R8A8_UNORM
    } else {
        format
    }
}

/// Rotation-only reprojection constants: the two views must share their
/// projection and translation row (a turn about the eye, possibly orbited
/// at zero radius by the caller), which is exactly when the homography in
/// `field::projection` is depth-independent.
fn gather_constants(
    rendered: &View,
    target: &View,
    size: [u32; 2],
    src_size: [u32; 2],
    srgb: bool,
) -> Option<Constants> {
    if rendered.to_world[3] != target.to_world[3]
        || rendered.to_clip != target.to_clip
        || rendered.from_clip != target.from_clip
    {
        return None;
    }
    Some(Constants {
        target_to_rendered: field::projection(target, rendered)?,
        size,
        src_size,
        srgb: u32::from(srgb),
        padding: 0,
    })
}

fn mirror_pixel(p: i32, s: i32) -> i32 {
    p.max(-1 - p).min(2 * s - 1 - p)
}

fn free_slot<T>(slots: &[Arc<T>]) -> Option<usize> {
    slots.iter().position(|s| Arc::strong_count(s) == 1)
}

struct Pass {
    root: ID3D12RootSignature,
    pipeline: ID3D12PipelineState,
    heap: ID3D12DescriptorHeap,
    slots: [Arc<()>; SLOTS],
}

impl Pass {
    fn new(device: &ID3D12Device) -> Result<Self, String> {
        let range = |kind, at| D3D12_DESCRIPTOR_RANGE {
            RangeType: kind,
            NumDescriptors: 1,
            OffsetInDescriptorsFromTableStart: at,
            ..Default::default()
        };
        let ranges = [
            range(D3D12_DESCRIPTOR_RANGE_TYPE_SRV, 0),
            range(D3D12_DESCRIPTOR_RANGE_TYPE_UAV, 1),
        ];
        let table = D3D12_ROOT_PARAMETER {
            ParameterType: D3D12_ROOT_PARAMETER_TYPE_DESCRIPTOR_TABLE,
            Anonymous: D3D12_ROOT_PARAMETER_0 {
                DescriptorTable: D3D12_ROOT_DESCRIPTOR_TABLE {
                    NumDescriptorRanges: ranges.len() as u32,
                    pDescriptorRanges: ranges.as_ptr(),
                },
            },
            ShaderVisibility: D3D12_SHADER_VISIBILITY_ALL,
        };
        let root = crate::host::root_signature_from_params(
            device,
            &[crate::host::root_param_constants(0, WORDS), table],
        )
        .map_err(|e| format!("native warp root signature: {e}"))?;
        let code = crate::host::compile(SOURCE, s!("main"), s!("cs_5_1"))
            .map_err(|e| format!("native warp shader: {e}"))?;
        let desc = D3D12_COMPUTE_PIPELINE_STATE_DESC {
            pRootSignature: std::mem::ManuallyDrop::new(Some(root.clone())),
            CS: D3D12_SHADER_BYTECODE {
                pShaderBytecode: code.as_ptr().cast(),
                BytecodeLength: code.len(),
            },
            ..Default::default()
        };
        // SAFETY: the shader and signature are live for the call.
        let pipeline = unsafe { device.CreateComputePipelineState(&desc) };
        drop(std::mem::ManuallyDrop::into_inner(desc.pRootSignature));
        let pipeline = pipeline.map_err(|e| format!("native warp pipeline: {e}"))?;
        // SAFETY: a private shader-visible heap for this pass's descriptors.
        let heap = unsafe {
            device
                .CreateDescriptorHeap(&D3D12_DESCRIPTOR_HEAP_DESC {
                    Type: D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV,
                    NumDescriptors: SLOTS as u32 * VIEWS,
                    Flags: D3D12_DESCRIPTOR_HEAP_FLAG_SHADER_VISIBLE,
                    NodeMask: 0,
                })
                .map_err(|e| format!("native warp descriptor heap: {e}"))?
        };
        Ok(Self {
            root,
            pipeline,
            heap,
            slots: std::array::from_fn(|_| Arc::new(())),
        })
    }
}

/// The calling list holds this through its completion fence, even if the
/// dispatch was recorded but the present later fell back. No reuse of a
/// live descriptor range (as `margin::Hold`).
#[must_use]
pub(crate) struct Hold {
    _slot: Arc<()>,
    _pass: Arc<Pass>,
    _resources: [ID3D12Resource; 2],
}

#[derive(Default)]
pub(super) struct Native {
    pass: Option<Arc<Pass>>,
    failed: bool,
}

impl Native {
    pub(super) fn before_resize(&mut self) {
        // Format/size refusals may be resize-dependent swapchain facts.
        self.failed = false;
    }

    fn disable(&mut self, why: impl std::fmt::Display) {
        // No retry this session; in-flight holds keep the pass alive.
        tracing::warn!("frame warp: native async reprojection unavailable ({why})");
        self.failed = true;
        self.pass = None;
    }

    /// Records the gather of `src` through the rendered-to-target rotation
    /// into `output`. The caller owns both textures' states: `src` enters
    /// in a shader-readable state and `output` in UAV, as around the NGX
    /// evaluate. `None` records nothing.
    #[allow(clippy::too_many_arguments)]
    pub(super) fn record(
        &mut self,
        device: &ID3D12Device,
        list: &ID3D12GraphicsCommandList,
        src: &ID3D12Resource,
        output: &ID3D12Resource,
        rendered: &View,
        target: &View,
    ) -> Option<Hold> {
        if self.failed {
            return None;
        }
        // SAFETY: the caller owns both textures for the recording.
        let (src_desc, out_desc) = unsafe { (src.GetDesc(), output.GetDesc()) };
        let plain = |d: &D3D12_RESOURCE_DESC| {
            d.Dimension == D3D12_RESOURCE_DIMENSION_TEXTURE2D
                && d.DepthOrArraySize == 1
                && d.MipLevels == 1
                && d.SampleDesc.Count == 1
        };
        let Ok(src_w) = u32::try_from(src_desc.Width) else {
            self.disable("source size out of range");
            return None;
        };
        let src_h = src_desc.Height;
        let Ok(out_w) = u32::try_from(out_desc.Width) else {
            self.disable("output size out of range");
            return None;
        };
        let out_h = out_desc.Height;
        if !plain(&src_desc) || !plain(&out_desc) || src_w == 0 || src_h == 0 || out_w == 0 || out_h == 0 {
            self.disable("source or output is not a plain single-mip texture");
            return None;
        }
        let Some((srv_fmt, srgb)) = srv_format(src_desc.Format) else {
            self.disable(format!("source format {:?}", src_desc.Format));
            return None;
        };
        if out_desc.Format != unorm_of(srv_fmt) {
            self.disable("output format is not the source's unorm twin");
            return None;
        }
        let constants = gather_constants(rendered, target, [out_w, out_h], [src_w, src_h], srgb)?;
        if self.pass.is_none() {
            match Pass::new(device) {
                Ok(pass) => {
                    tracing::info!("frame warp: native async reprojection ready");
                    self.pass = Some(Arc::new(pass));
                }
                Err(error) => {
                    self.disable(error);
                    return None;
                }
            }
        }
        let pass = self.pass.as_ref()?;
        let slot = free_slot(&pass.slots)?;
        let hold = Hold {
            _slot: pass.slots[slot].clone(),
            _pass: pass.clone(),
            _resources: [src.clone(), output.clone()],
        };
        // SAFETY: the slot is exclusively leased by the hold until its list
        // retires; `src` is bracketed readable and `output` is a UAV, both
        // by the caller, exactly as around the NGX evaluate.
        unsafe {
            let step =
                device.GetDescriptorHandleIncrementSize(D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV);
            let base = slot as u32 * VIEWS * step;
            let cpu = |i: u32| D3D12_CPU_DESCRIPTOR_HANDLE {
                ptr: pass.heap.GetCPUDescriptorHandleForHeapStart().ptr + (base + i * step) as usize,
            };
            let gpu = D3D12_GPU_DESCRIPTOR_HANDLE {
                ptr: pass.heap.GetGPUDescriptorHandleForHeapStart().ptr + u64::from(base),
            };
            let srv = D3D12_SHADER_RESOURCE_VIEW_DESC {
                Format: srv_fmt,
                ViewDimension: D3D12_SRV_DIMENSION_TEXTURE2D,
                Shader4ComponentMapping: D3D12_DEFAULT_SHADER_4_COMPONENT_MAPPING,
                Anonymous: D3D12_SHADER_RESOURCE_VIEW_DESC_0 {
                    Texture2D: D3D12_TEX2D_SRV {
                        MipLevels: 1,
                        ..Default::default()
                    },
                },
            };
            device.CreateShaderResourceView(src, Some(&srv), cpu(0));
            device.CreateUnorderedAccessView(output, None, None, cpu(1));
            list.SetDescriptorHeaps(&[Some(pass.heap.clone())]);
            list.SetComputeRootSignature(&pass.root);
            list.SetPipelineState(&pass.pipeline);
            list.SetComputeRoot32BitConstants(
                0,
                WORDS,
                std::ptr::addr_of!(constants).cast(),
                0,
            );
            list.SetComputeRootDescriptorTable(1, gpu);
            list.Dispatch(out_w.div_ceil(8), out_h.div_ceil(8), 1);
        }
        Some(hold)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::framewarp::tests::test_view;

    #[test]
    fn rotation_constants_accept_a_pure_turn_and_reject_translation() {
        let view = test_view([1.0, 2.0, 3.0], 0.03, -0.01);
        let target = super::super::orbit_view(&view, 0.05, -0.02, 0.0);
        let made = gather_constants(&view, &target, [1280, 720], [1280, 720], false)
            .expect("a pure rotation about the eye reprojects");
        assert!(made.target_to_rendered.iter().all(|v| v.is_finite()));

        let mut moved = view;
        moved.to_world[3][0] += 1.0;
        assert!(
            gather_constants(&moved, &target, [1280, 720], [1280, 720], false).is_none(),
            "a translated view needs depth and is refused"
        );
    }

    #[test]
    fn srv_formats_map_typeless_and_srgb_sources() {
        assert_eq!(
            srv_format(DXGI_FORMAT_B8G8R8A8_TYPELESS),
            Some((DXGI_FORMAT_B8G8R8A8_UNORM, false))
        );
        assert_eq!(
            srv_format(DXGI_FORMAT_R8G8B8A8_UNORM_SRGB),
            Some((DXGI_FORMAT_R8G8B8A8_UNORM_SRGB, true))
        );
        assert_eq!(srv_format(DXGI_FORMAT_R32_FLOAT), None);
        assert_eq!(
            unorm_of(DXGI_FORMAT_R8G8B8A8_UNORM_SRGB),
            DXGI_FORMAT_R8G8B8A8_UNORM
        );
    }

    #[test]
    fn native_shader_compiles() {
        crate::host::compile(SOURCE, s!("main"), s!("cs_5_1")).expect("warp gather shader");
    }

    #[test]
    fn mirror_pixel_reflects_about_both_edges() {
        assert_eq!(mirror_pixel(-1, 10), 0);
        assert_eq!(mirror_pixel(-2, 10), 1);
        assert_eq!(mirror_pixel(-3, 10), 2);
        assert_eq!(mirror_pixel(10, 10), 9);
        assert_eq!(mirror_pixel(11, 10), 8);
        assert_eq!(mirror_pixel(5, 10), 5);
    }
}

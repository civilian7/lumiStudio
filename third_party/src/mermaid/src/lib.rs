// lumimermaid.dll — merman(헤드리스 Rust mermaid) 위의 얇은 C ABI.
//
// mermaid 원문 한 덩이를 받아 **32bpp PBGRA 픽셀**(행 패딩 없음)로 돌려준다 — D2D 비트맵·WIC 의
// GUID_WICPixelFormat32bppPBGRA 와 같은 배치라 받는 쪽이 변환 없이 비트맵을 만든다.
//
// 주의: 브라우저·Node 를 띄우지 않는다. 배치·그리기·래스터화가 전부 이 DLL 안에서 끝난다.
// 주의: 스레드 안전: 전역 가변 상태가 없다(렌더러 캐시는 스레드마다 따로다). 여러 스레드에서 동시에 불러도 된다.
// 주의: 패닉은 경계를 넘기지 않는다 — 전부 잡아 오류 문구로 돌려준다(Rust 패닉이 FFI 를 넘으면 정의되지 않은 동작이다).

use std::cell::RefCell;
use std::ffi::{c_char, c_void, CString};
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::slice;
use std::sync::Arc;

use merman::svg::export::{RasterFitBox, RasterOptions};
use merman::svg::{
    DeterministicTextMeasurer, MeasurementProfileId, RootBackgroundPostprocessor, SvgEnvironment, SvgPipeline,
    TextMeasurementPolicy, TextMeasurementProfile, TextMeasurementProfileIdentity, TextMeasurer, TextMetrics,
    TextStyle,
};
use merman::{Engine, MermaidConfig, OperationControl, PngRequest, RenderOutput, RenderRequest, Renderer, SvgRequest};

/// 그렸다.
pub const LUMI_MERMAID_OK: i32 = 0;
/// 원문에 mermaid 다이어그램이 없다(빈 글·주석뿐).
pub const LUMI_MERMAID_NO_DIAGRAM: i32 = 1;
/// 해석·배치·그리기 실패 — `message` 에 까닭이 있다.
pub const LUMI_MERMAID_ERROR: i32 = 2;
/// 인자가 잘못됐다(널 포인터·UTF-8 이 아닌 글).
pub const LUMI_MERMAID_BAD_ARGS: i32 = -1;

/// 그린 결과. `lumi_mermaid_free` 로 돌려준다.
#[repr(C)]
pub struct LumiMermaidImage {
    /// 32bpp PBGRA, 행 패딩 없음. 실패면 널.
    pub pixels: *mut u8,
    /// `pixels` 의 바이트 수(= width * height * 4).
    pub len: usize,
    pub width: u32,
    pub height: u32,
    /// UTF-8 null 종단 오류 문구. 성공이면 널.
    pub message: *mut c_char,
}

/// 렌더 옵션(JSON). 빠진 칸은 기본값.
struct Options {
    /// mermaid 사이트 설정(theme·fontFamily·themeVariables …) — 원문 안의 설정이 이긴다.
    config: serde_json::Value,
    scale: f32,
    max_width: u32,
    max_height: u32,
    /// CSS 색. 비거나 "transparent" 면 바탕을 칠하지 않는다.
    background: String,
}

impl Options {
    fn parse(text: &str) -> Result<Self, String> {
        let value: serde_json::Value = if text.trim().is_empty() {
            serde_json::Value::Object(Default::default())
        } else {
            serde_json::from_str(text).map_err(|e| format!("options JSON: {e}"))?
        };

        let num = |key: &str, default: f64| value.get(key).and_then(|v| v.as_f64()).unwrap_or(default);

        Ok(Self {
            config: value.get("config").cloned().unwrap_or(serde_json::Value::Object(Default::default())),
            scale: num("scale", 1.0).clamp(0.25, 8.0) as f32,
            max_width: num("maxWidth", 4096.0).clamp(16.0, 16384.0) as u32,
            max_height: num("maxHeight", 8192.0).clamp(16.0, 16384.0) as u32,
            background: value.get("background").and_then(|v| v.as_str()).unwrap_or("").to_string(),
        })
    }
}

/// 글자 한 덩이를 재는 호스트 콜백. 성공이면 0 이 아닌 값을 돌려주고 폭·높이(px)를 채운다.
///
/// `text`·`family` 는 UTF-8(널 종단 아님). `family` 는 CSS 글꼴 목록 그대로다(`'Segoe UI', sans-serif`).
/// 여러 줄이면 줄바꿈(`\n`)이 들어 있다 — 폭은 가장 긴 줄, 높이는 줄 전체다.
/// 주의: `lumi_mermaid_render` 를 부른 그 스레드에서 불린다.
pub type LumiMermaidMeasureFn = unsafe extern "C" fn(
    user: *mut c_void,
    text: *const u8,
    text_len: usize,
    family: *const u8,
    family_len: usize,
    size_px: f64,
    bold: i32,
    italic: i32,
    out_width: *mut f64,
    out_height: *mut f64,
) -> i32;

/// 호스트의 글자 재기를 merman 측정기로 — 브라우저처럼 실제 글꼴로 배치하게 한다.
///
/// 주의: merman 의 기본 측정기는 「글꼴과 무관한 고정 폭」이라 한글 폭을 넉넉히 잡아 상자·마름모가 웹(mermaid.js,
///   브라우저가 실제 글꼴로 잰다)보다 커졌다(사용자 지적 2026-10-12). 호스트가 못 재면 그 고정 폭으로 물러난다.
struct HostMeasurer {
    measure: LumiMermaidMeasureFn,
    user: usize,
    fallback: DeterministicTextMeasurer,
}

// 콜백과 사용자 포인터는 호스트가 그 수명·스레드 안전을 진다(lumi_mermaid_render 의 계약).
unsafe impl Send for HostMeasurer {}
unsafe impl Sync for HostMeasurer {}

impl TextMeasurer for HostMeasurer {
    fn measure(&self, text: &str, style: &TextStyle) -> TextMetrics {
        let family = style.font_family.as_deref().unwrap_or("");
        let bold = style
            .font_weight
            .as_deref()
            .map(|w| w.eq_ignore_ascii_case("bold") || w.parse::<u32>().map(|n| n >= 600).unwrap_or(false))
            .unwrap_or(false);
        let italic = style.font_style.as_deref().map(|s| s.eq_ignore_ascii_case("italic")).unwrap_or(false);
        let mut width = 0.0f64;
        let mut height = 0.0f64;

        let ok = unsafe {
            (self.measure)(
                self.user as *mut c_void,
                text.as_ptr(),
                text.len(),
                family.as_ptr(),
                family.len(),
                style.font_size,
                bold as i32,
                italic as i32,
                &mut width,
                &mut height,
            )
        };

        if ok == 0 || !width.is_finite() || !height.is_finite() || width < 0.0 || height < 0.0 {
            return self.fallback.measure(text, style);
        }

        TextMetrics { width, height, line_count: text.split('\n').count().max(1) }
    }
}

fn host_policy(measure: LumiMermaidMeasureFn, user: *mut c_void) -> Option<TextMeasurementPolicy> {
    let id = MeasurementProfileId::new("sc.host-text").ok()?;
    let identity = TextMeasurementProfileIdentity::new(id, "1").ok()?;
    let measurer = HostMeasurer { measure, user: user as usize, fallback: DeterministicTextMeasurer::default() };
    Some(TextMeasurementPolicy::uniform(TextMeasurementProfile::new(identity, Arc::new(measurer))))
}

thread_local! {
    // 같은 설정이면 렌더러를 다시 짓지 않는다 — 설정은 테마가 바뀔 때만 바뀐다.
    static RENDERER: RefCell<Option<(String, Renderer)>> = const { RefCell::new(None) };
}

fn renderer_for(config: &serde_json::Value) -> Renderer {
    let key = config.to_string();

    RENDERER.with(|cell| {
        let mut slot = cell.borrow_mut();

        if let Some((cached_key, renderer)) = slot.as_ref() {
            if *cached_key == key {
                return renderer.clone();
            }
        }

        let engine = Engine::new().with_site_config(MermaidConfig::from_value(config.clone()));
        let renderer = Renderer::new().with_engine(engine);
        *slot = Some((key, renderer.clone()));
        renderer
    })
}

/// PNG(곧은 알파 RGBA) → PBGRA.
fn png_to_pbgra(bytes: &[u8]) -> Result<(Vec<u8>, u32, u32), String> {
    let mut decoder = png::Decoder::new(std::io::Cursor::new(bytes));
    decoder.set_transformations(png::Transformations::EXPAND | png::Transformations::STRIP_16);

    let mut reader = decoder.read_info().map_err(|e| format!("png: {e}"))?;
    let size = reader
        .output_buffer_size()
        .ok_or_else(|| "png: output buffer size overflow".to_string())?;
    let mut buf = vec![0u8; size];
    let info = reader.next_frame(&mut buf).map_err(|e| format!("png: {e}"))?;
    let (width, height) = (info.width, info.height);
    let channels = info.color_type.samples();

    let mut out = Vec::with_capacity(width as usize * height as usize * 4);

    for px in buf[..info.buffer_size()].chunks_exact(channels) {
        let (r, g, b, a) = match channels {
            4 => (px[0], px[1], px[2], px[3]),
            3 => (px[0], px[1], px[2], 255),
            2 => (px[0], px[0], px[0], px[1]),
            _ => (px[0], px[0], px[0], 255),
        };
        let pm = |c: u8| ((c as u16 * a as u16 + 127) / 255) as u8;
        out.extend_from_slice(&[pm(b), pm(g), pm(r), a]);
    }

    Ok((out, width, height))
}

fn render(
    source: &str,
    options: &Options,
    measure: Option<LumiMermaidMeasureFn>,
    user: *mut c_void,
) -> Result<Option<(Vec<u8>, u32, u32)>, String> {
    let raster = RasterOptions::default()
        .with_fit_to(RasterFitBox::contain(options.max_width, options.max_height))
        .with_scale(options.scale);

    // 주의: merman 은 SVG 맨 바깥에 테마 배경색(`style="background-color: white"`)을 박고, 래스터화가 그것을 칠한다 —
    //   래스터 옵션의 배경(기본 없음)으로는 지워지지 않고 테마 변수로도 바뀌지 않는다. SVG 단계에서 그 속성을 바꿔 둔다.
    //   비워 두면 투명이다 — 받는 쪽이 제 바탕(코드 블록 칸 색) 위에 얹는다.
    let background = if options.background.trim().is_empty() {
        "transparent".to_string()
    } else {
        options.background.clone()
    };
    let mut environment = SvgEnvironment::deterministic();

    if let Some(policy) = measure.and_then(|f| host_policy(f, user)) {
        environment = environment.with_text_measurement_policy(policy);
    }

    let svg_request = SvgRequest {
        environment,
        pipeline: Some(SvgPipeline::resvg_safe().with_postprocessor(RootBackgroundPostprocessor::new(background))),
        ..SvgRequest::default()
    };

    let output = renderer_for(&options.config)
        .render(RenderRequest::png(
            source,
            OperationControl::new(),
            PngRequest { svg: svg_request, options: raster },
        ))
        .map_err(|e| e.to_string())?;

    match output {
        RenderOutput::Png(Some(png)) => png_to_pbgra(&png.bytes).map(Some),
        _ => Ok(None),
    }
}

fn to_c_string(text: &str) -> *mut c_char {
    // 글 안의 널은 잘라 낸다 — CString 은 그것을 받지 않는다.
    let clean: String = text.chars().filter(|c| *c != '\0').collect();
    CString::new(clean).map(CString::into_raw).unwrap_or(std::ptr::null_mut())
}

/// 이 DLL 이 감싼 merman 판. 정적 글이라 돌려주지 않는다.
#[unsafe(no_mangle)]
pub extern "C" fn lumi_mermaid_version() -> *const c_char {
    c"lumi_mermaid 0.1.0 (merman 0.8.0)".as_ptr()
}

/// mermaid 원문을 그린다.
///
/// `source`·`options` 는 UTF-8(널 종단 아님, 길이로 준다). `options` 는 JSON:
/// `{"config":{…mermaid 설정…},"scale":1.5,"maxWidth":2000,"maxHeight":4000,"background":"transparent"}`.
/// `measure` 를 주면 글자 폭을 그것으로 잰다(널이면 merman 의 고정 폭 측정). `user` 는 그 콜백에 그대로 넘긴다.
/// 결과는 `out` 에 담기고 상태값을 돌려준다. 어떤 결과든 `lumi_mermaid_free(out)` 로 돌려준다.
///
/// # Safety
/// 포인터는 주어진 길이만큼 읽을 수 있어야 하고 `out` 은 쓸 수 있어야 한다. `measure` 는 이 호출이 끝날 때까지
/// 같은 스레드에서 불릴 수 있어야 한다.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn lumi_mermaid_render(
    source: *const u8,
    source_len: usize,
    options: *const u8,
    options_len: usize,
    measure: Option<LumiMermaidMeasureFn>,
    user: *mut c_void,
    out: *mut LumiMermaidImage,
) -> i32 {
    if out.is_null() || (source.is_null() && source_len > 0) || (options.is_null() && options_len > 0) {
        return LUMI_MERMAID_BAD_ARGS;
    }

    let out = unsafe { &mut *out };
    *out = LumiMermaidImage { pixels: std::ptr::null_mut(), len: 0, width: 0, height: 0, message: std::ptr::null_mut() };

    let source_bytes = if source_len == 0 { &[][..] } else { unsafe { slice::from_raw_parts(source, source_len) } };
    let options_bytes = if options_len == 0 { &[][..] } else { unsafe { slice::from_raw_parts(options, options_len) } };

    let (Ok(source_text), Ok(options_text)) = (std::str::from_utf8(source_bytes), std::str::from_utf8(options_bytes))
    else {
        return LUMI_MERMAID_BAD_ARGS;
    };

    let result = catch_unwind(AssertUnwindSafe(|| {
        let opts = Options::parse(options_text)?;
        render(source_text, &opts, measure, user)
    }));

    match result {
        Ok(Ok(Some((mut pixels, width, height)))) => {
            pixels.shrink_to_fit();
            out.len = pixels.len();
            out.width = width;
            out.height = height;
            out.pixels = Box::into_raw(pixels.into_boxed_slice()) as *mut u8;
            LUMI_MERMAID_OK
        }
        Ok(Ok(None)) => LUMI_MERMAID_NO_DIAGRAM,
        Ok(Err(message)) => {
            out.message = to_c_string(&message);
            LUMI_MERMAID_ERROR
        }
        Err(panic) => {
            let text = panic
                .downcast_ref::<&str>()
                .map(|s| s.to_string())
                .or_else(|| panic.downcast_ref::<String>().cloned())
                .unwrap_or_else(|| "panic".to_string());
            out.message = to_c_string(&format!("internal error: {text}"));
            LUMI_MERMAID_ERROR
        }
    }
}

/// `lumi_mermaid_render` 가 채운 것을 돌려준다. 두 번 불러도 안전하다(돌려준 칸은 널로 만든다).
///
/// # Safety
/// `image` 는 `lumi_mermaid_render` 가 채운 것이어야 한다.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn lumi_mermaid_free(image: *mut LumiMermaidImage) {
    if image.is_null() {
        return;
    }

    let image = unsafe { &mut *image };

    if !image.pixels.is_null() {
        drop(unsafe { Box::from_raw(std::ptr::slice_from_raw_parts_mut(image.pixels, image.len)) });
        image.pixels = std::ptr::null_mut();
        image.len = 0;
    }

    if !image.message.is_null() {
        drop(unsafe { CString::from_raw(image.message) });
        image.message = std::ptr::null_mut();
    }
}

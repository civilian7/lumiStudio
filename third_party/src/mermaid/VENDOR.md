# lumimermaid.dll — 출처와 재현

## 무엇인가

mermaid 원문을 **브라우저 없이** 그림(32bpp PBGRA)으로 굽는 C ABI. Rust 로 쓰인 헤드리스 mermaid 구현
**merman** 위에 얹은 얇은 층이다(`src\lib.rs` — 함수 셋: `lumi_mermaid_render`·`lumi_mermaid_free`·`lumi_mermaid_version`).
`source\vcl\Vcl.Mermaid.pas`가 이 DLL 을 지연 로드한다.

쓰는 곳: LumiMD 실시간 미리보기의 ` ```mermaid ` 블록(2026-10-12).

## 출처

| | |
|---|---|
| upstream | https://github.com/Latias94/merman |
| 판 | crates.io `merman = "=0.8.0"` (mermaid 12.1.0 정렬) |
| 기능 | merman 기본(`all-diagrams` + `complete-svg-elk`) + `png` |

주의: **벤더링하지 않는다.** crates.io 판으로 못박고 `Cargo.lock` 을 함께 둔다 — upstream 추적이 끊기지 않게.

### 왜 merman 인가 (2026-10-12 비교)

| | 범위 | 모양 | 작업량 |
|---|---|---|---|
| Markdown4D(Delphi) 가져오기 | 순서도·시퀀스·파이(서브그래프·alt/loop 없음) | mermaid 와 다름 | 큼 |
| Delphi 로 새로 짜기 | 짜는 만큼 | 다름 | 몇 주 |
| **merman 감싸기** | **37종** | **mermaid.js 와 거의 같음** | 며칠 |

## 라이선스

- merman 과 그 크레이트: MIT OR Apache-2.0.
- 주의: **ELK Layered 포트(`merman-elk-layered`)는 EPL-2.0** 이다. 문서가 `layout: elk` 를 요청할 때 쓰인다 —
  merman 은 엔진이 빠져 있으면 다른 엔진으로 바꾸지 않고 오류를 내므로 넣었다(사용자 결정 2026-10-12).
  크레이트에 LICENSE 파일이 없어 Eclipse 공식 전문을 `licenses\EPL-2.0.txt` 로 받아 두었다.
  고친 곳 없이 그대로 쓴다 — EPL 의 소스 제공은 upstream 공개 저장소가 그 자리다.
- KaTeX 글꼴(`ratex-katex-fonts`, 다이어그램 안의 수식 라벨): OFL-1.1.
- 앱의 고지는 LumiMD `tools\gen-licenses.py` 가 이 크레이트의 `cargo metadata` 로 뽑는다(`RUST_CRATES`).

## C ABI

```c
typedef struct { uint8_t* pixels; size_t len; uint32_t width, height; char* message; } LumiMermaidImage;
int32_t lumi_mermaid_render(const uint8_t* source, size_t source_len,
                          const uint8_t* options_json, size_t options_len, LumiMermaidImage* out);
void    lumi_mermaid_free(LumiMermaidImage* image);
const char* lumi_mermaid_version(void);
```

- 반환: `0` 그렸다 · `1` 다이어그램 없음 · `2` 실패(`message`) · `-1` 인자 오류. 어떤 결과든 `lumi_mermaid_free`.
- `options_json`: `{"config":{mermaid 설정},"scale":1.5,"maxWidth":4096,"maxHeight":8192,"background":"transparent"}`.
- 픽셀은 **PBGRA, 행 패딩 없음** — D2D 비트맵·`GUID_WICPixelFormat32bppPBGRA` 와 같다.
- 스레드 안전(전역 가변 상태 없음, 렌더러 캐시는 스레드마다). 패닉은 경계를 넘지 않는다(오류 문구로 바뀐다).

## 다시 만들기

```powershell
.\build.ps1
```

첫 빌드는 crates.io 에서 받으므로 네트워크가 필요하다. 약 7분.

## 빌드에 쓴 툴체인 (재현 확인용)

| | |
|---|---|
| rustc | `1.99.0 (b940084d7 2026-09-28)` |
| 타깃 | `x86_64-pc-windows-msvc` |
| 산출물 | `lumimermaid.dll` |
| 프로필 | `opt-level = "s"` · `lto = true` · `codegen-units = 1` · `strip = true` |
| 크기 | 23,505,920 bytes |
| SHA256 | `05813B64A485C79334546AC3D2F9E15E35481500124F362ED18BA7DF0894D58C` |

(측정 2026-10-13, `build.ps1`. 빌드 약 11분)

주의: 크기가 크다(다이어그램 37종 + ELK·Cytoscape 배치 + resvg + 수식 글꼴). `opt-level = 3` 일 때 30,734,336 bytes
였고 `"s"` + `codegen-units = 1` 로 23.5MB(-24%). 그림 한 장 굽는 시간은 같은 자릿수(수십 ms, 워커 스레드)다.

주의: **resvg(`png` 기능)를 빼고 SVG 만 돌려주는 안은 안 된다(2026-10-13 실측).** merman 의 resvg-safe SVG 는 모양을
`<style>` 의 후손 선택자(`#merman .node rect{…}`)로 입히고 글자는 `<text>` 다. ThorVG(`sc_thorvg.dll`)는 그 CSS 를
적용하지 못해 **상자·마름모가 전부 검게** 칠해지고 화살표 끝·시퀀스 메시지 선이 빠지며, 글꼴을 `tvg_font_load` 로
따로 올리지 않으면 글자가 아예 없다. D2D 의 `ID2D1SvgDocument` 는 `<text>` 를 그리지 않는다.

## 판을 올릴 때

1. `Cargo.toml` 의 `merman = "=…"` 를 올리고 `cargo update -p merman`.
2. `src\lib.rs` 가 쓰는 API(`Renderer`·`RenderRequest::png`·`RasterOptions`·`MermaidConfig`)가 바뀌었는지 본다.
3. LumiMD `tools\gen-licenses.py` 를 다시 돌려 고지를 맞춘다(EPL 크레이트 이름이 바뀌면 `FIXED` 도).

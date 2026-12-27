<!-- From SC's dll\barcode (2026-12-21): here third_party\src\barcode - backend\ and zxing-cpp\ (SC's third_party\backend, third_party\zxing-cpp), src\ the shim, CMakeLists.txt in place of SC's sc_build (target lumibarcode). -->

# zint 벤더링 기록

`dll/barcode/third_party/` 는 **Zint** 의 벤더 사본이다. `sc_barcode.dll` 의 인코딩 엔진으로 쓴다.

| 항목 | 값 |
| --- | --- |
| 업스트림 저장소 | https://github.com/zint/zint |
| 태그 | **2.16.0** |
| 받은 날짜 | 2026-08-10 |
| 라이선스 | **BSD-3-Clause** (backend 한정 — 아래 참조) |

## 주의: 라이선스 — backend 만 BSD, frontend 는 GPL

`third_party/LICENSE` 원문:

> Change to BSD-license is done for **backend and therefore for ZINT shared library only**,
> for the frontends and Qt4-backend the GPL is still valid.

- 우리가 벤더링한 것은 **`backend/` 뿐**이다. `frontend/`·`frontend_qt/`·`backend_qt/`·
  `backend_tcl/` 는 GPL 이므로 가져오지 않는다.
- 주의: 조건: *"the names of original copyright holder Robin Stuart and contributors are not
  removed, neither from sources nor from the manual"* — **소스 헤더의 저작권 표시를 지우지 말 것.**
- BSD-3 는 **바이너리 배포 시 저작권 고지·면책 문구 재현 의무**가 있다(Apache-2.0 과 다르다).
  `NOTICES` 처리는 저장소 규칙을 따른다.

> 참고: 예전 메모에 "Zint = Apache-2.0" 이라고 적혀 있었는데 그것은
> `landrix/Zint-Barcode-Generator-for-Delphi`(델파이 **포크**) 헤더 값이었다.
> 상위 C 라이브러리는 위와 같이 BSD-3 다.

## 벤더링 범위

`backend/` 의 `*.c`·`*.h` 와 `backend/fonts/*.h` 만 가져왔다(54 .c / 44 .h / 4 fonts).
`backend/tests/`·`backend/tools/`·`docs/`·`debian/`·`extras/` 는 제외.

빌드에 넣지 않는 것:
- `png.c` — libpng 의존. `ZINT_NO_PNG` 로 배제한다(벡터 출력만 쓰므로 불필요).
- `dllversion.c` — 업스트림 DLL 전용.

빌드 소스 목록은 업스트림 `backend/CMakeLists.txt` 의 `zint_SRCS` 를 그대로 옮긴 52개다
(`sc_build/CMakeLists.txt` 참조).

## 우리가 가한 패치

**업스트림 소스는 한 줄도 수정하지 않았다.** 우리 코드는 전부 밖에 있다:

- `src/sc_barcode.h` / `src/sc_barcode.c` — 얇은 셰임(§아래)
- `sc_build/` — 전용 CMake + 스모크

## 주의: 셰임이 하는 일 (인코딩 로직 0)

1. **링크드리스트 → 평탄 배열** — zint 출력은 `zint_vector_rect->next` 형태라 FFI 로 넘기기 나쁘다.
2. **좌표를 모듈 격자로 정규화** — `vector.c` 가 `scale` 에 **고정 승수 2.0** 을 곱한다
   (`float scale = symbol->scale * 2.0f;`). 즉 기본 `scale=1.0` 에서 **1 모듈 = 2 단위**다.
   셰임이 2 로 나눠 **1 모듈 = 1.0** 으로 만든다.
   주의: 이것이 델파이의 정수 픽셀 스냅(인쇄 판독성)의 전제다. 스모크가 12종 전부에서
   `x`·`width` 의 정수성을 검사한다 — 이 검사가 깨지면 스냅이 성립하지 않는다.
   `symbol->scale = 0.5` 로 같은 결과를 얻을 수도 있으나 `z_stripf` 반올림이 중간에 끼므로
   **scale 은 1.0 으로 두고 나누기는 우리가 한다.**
3. **단일 소유권** — 결과 전체를 한 블록으로 할당(헤더+배열들+문자열 풀 연속 배치)해
   `sc_bc_free` 가 `free` 한 번이다. 델파이는 값 복사 후 즉시 해제하고 포인터를 들지 않는다.

## 주의: export 표면

`ZINT_DLL`·`DLL_EXPORT`·`_USRDLL` 을 **정의하지 않는다.** `zint.h` 에서 그 매크로들은
소비자용 `dllimport` / 생산자용 `dllexport` 인데, zint 소스를 이 DLL 안에 함께 컴파일하므로
아무것도 정의하지 않아야 `ZINT_EXTERN` 이 `extern`(내부 링크)이 된다.

**2026-12-27: `lumi_bc_read_formats` 를 더해 10개다**(읽을 수 있는 종류의 비트. 이 이름이 없는 DLL 은 옛 여덟 종류만 읽는다).
아래의 `sc_bc_*` 는 여기서 `lumi_bc_*` 다.

실측 export 는 **9개뿐**이다(2026-09-02) — `sc_bc_encode`·`sc_bc_free`·`sc_bc_version`·
`sc_bc_symbology_supported`·`sc_bc_symbology_caps`·`sc_bc_reader_version`·`sc_bc_read`·
`sc_bc_read_free`·`sc_bc_symbol_size`. x86 에서도 **데코레이션 없이** 나온다(`__cdecl` 채택 —
`_Name@N` 함정 회피, [[reference_win32_stdcall_export_decoration]]).

주의: `sc_bc_symbol_size` 는 **런타임 레이아웃 대조용**이다. 위 오프셋 표는 소스에 박힌
숫자라 호출자가 컴파일 때 자기 것과 맞춰 볼 뿐인데, 이 DLL 과 호출자는 **다른 저장소에서
따로 빌드**된다 — 낡은 exe 에 새 DLL 을 얹으면 **양쪽 다 자기 숫자로 통과하고** 구조체
배열을 서로 다른 보폭으로 걷는다. `sc_bc_symbol` 은 실제로 두 번 커졌다(코너 4점,
`module_px`). 옛 DLL 에는 없는 이름이므로 하류는 **없으면 건너뛰고**, 있는데 다르면
한 번이라도 부르기 전에 멈춘다.

주의: 판독 셰임은 C++ 다. `sc_bcread.cpp` 의 공개 함수에 **`extern "C"` 를 빠뜨리면**
맹글링된 심볼이 새고 델파이·러스트가 이름으로 찾지 못한다. 위 목록에 `?` 로 시작하는
이름이 하나라도 보이면 그것이다.

## 빌드·배포

```
pwsh -File dll\barcode\build.ps1 -Platform Win64 -Smoke
pwsh -File dll\barcode\build.ps1 -Platform Win32 -Smoke
```

- 외부 fetch 가 없다 — 벤더링된 소스만 쓰므로 에이전트가 실행해도 된다
  (`compress/build.ps1` 은 FetchContent 가 있어 사용자 전용인 것과 다르다).
- 배포: 64=`E:\SmartWorks\LIB\dll\sc_barcode.dll`, 32=`E:\SmartWorks\LIB\dll\win32\sc_barcode.dll`
  (동일명·폴더 구분).

## 다음 동기화 방법

1. 새 태그를 얕게 받는다: `git clone --depth 1 --branch <tag> https://github.com/zint/zint`
2. `backend/*.c`·`*.h`·`fonts/*.h` 와 `LICENSE` 를 `vendor/` 로 통째 교체한다.
   `src/`·`sc_build/` 는 건드리지 않는다.
3. 업스트림 `backend/CMakeLists.txt` 의 `zint_SRCS` 와 우리 `sc_build/CMakeLists.txt` 의
   목록을 **대조**한다. 새 심볼로지 소스가 늘었을 수 있다.
4. `zint.h` 의 `zint_vector*` 구조와 `vector.c` 의 **승수 2.0** 이 그대로인지 확인한다.
   승수가 바뀌면 셰임의 정규화가 조용히 틀어진다 — 스모크의 정수성 검사가 잡는다.
5. `build.ps1 -Smoke` 를 양 플랫폼으로 돌린다(27/27).
6. 이 파일의 태그·날짜를 갱신한다.

## 이력

### 2026-08-10 — 최초 벤더링 (2.16.0)

설계: `docs/superpowers/specs/2026-08-10-barcode-zint-design.md`

---

# zxing-cpp 벤더링 기록

`dll/barcode/third_party/zxing-cpp/` 는 **zxing-cpp** 의 벤더 사본이다.
`sc_barcode.dll` 의 **판독** 엔진으로 쓴다(인코딩은 zint 가 맡는다).

| 항목 | 값 |
| --- | --- |
| 업스트림 저장소 | https://github.com/zxing-cpp/zxing-cpp |
| 태그 | **v2.3.0** |
| 받은 날짜 | 2026-09-02 |
| 라이선스 | **Apache-2.0** |

## 가져온 범위

`core/` 만 가져왔다. `wrappers/`·`example/`·`test/` 는 빌드에 필요 없고 부피만 는다.

## 주의: 쓰기(writer)는 끈다

`ZXING_WRITERS=OFF` 로 짓는다. 생성은 zint 가 맡으므로 두 벌을 넣을 이유가 없고,
그만큼 DLL 이 작아진다.

## 주의: 이 버전을 고른 이유

`ReaderOptions::setReturnErrors(true)` 가 필요하다 — **찾았으나 못 푼** 심볼도
위치와 함께 돌려받아야 「모듈이 몇 픽셀이라 못 읽었다」를 말할 수 있다. 그것이
없으면 실패 진단이 「못 찾음」 한 가지로 뭉뚱그려진다.

## 주의: C++20 으로 지어야 한다 — 17 이면 <u>DataMatrix 의</u> 다중 심볼 판독이 조용히 죽는다

여러 심볼을 내는 `decode(image, maxSymbols)` 오버라이드를 **`#ifdef __cpp_impl_coroutine`**
안에 둔 리더는 **DataMatrix 하나뿐**이다(`DMReader.cpp:38`). MSVC 는 그 매크로를
`/std:c++20` 부터 정의하므로, C++17 로 지으면 그 오버라이드가 사라지고 `Reader.h:33` 의
**기본 구현(단일 심볼)** 이 대신 불린다. 한 장에 심볼이 둘이어도 **하나만** 나오는데
**컴파일 오류도 경고도 없다.**

**주의: 범위를 정확히 — 이것은 `DataMatrix` 한정 결함이다.** Aztec·QR·1D·PDF417 은 게이트
**밖에** 실제 오버라이드를 갖고 있어 C++17 에서도 여럿을 낸다(`AZReader.cpp:40` ·
`QRReader.cpp:70` · `ODReader.cpp:280` · `PDFReader.cpp:324`). 다만 DataMatrix 가 이
DLL 의 유일한 판독 용도라 우리에게는 그 하나가 전부였다.

`sc_build/CMakeLists.txt` 가 `CMAKE_CXX_STANDARD 20` 으로 고정한다. 되돌리지 말 것.
스모크의 「두 심볼」 시험이 이 회귀를 잡는 유일한 장치다(실측 2026-09-02: 17 로는
`count=1`, 20 으로는 `count=2`). export 표면·정적 CRT·의존은 20 으로 올려도 그대로고,
DLL 은 8KB 늘었다.

## 주의: 코너 좌표 규약이 <u>검출 경로마다 다르다</u> — 보정을 더하지 말 것

`module_px` 는 코너 간격 ÷ 모듈 수인데, 그 간격의 규약이 하나가 아니다:

| 경로 | 언제 | 코너 간격 | 근거 |
|---|---|---|---|
| `DetectPure` | 잡음 없이 정렬된 합성 이미지 | `n*px - 1` (**포함형**) | `DMDetector.cpp:952` `right = left + width - 1` |
| `DetectNew` / `DetectOld` | 실제 사진·스캔 | `n*px` (**배타형**) | `DMDetector.cpp:841` `Rectangle(dimT,dimR,0)` · `:197` `Rectangle(w,h,0.5)` → `GridSampler.cpp:83` |

**실측(2026-09-02, 18모듈 심볼을 4px 로 칠함):** 혼자 두면 코너 간격이 `71`
(=`DetectPure`), 같은 심볼을 둘 나란히 두면 순수 이미지가 아니게 되어 `72`
(=`DetectNew`). **한 스모크 안에서 같은 심볼이 두 값을 낸다.**

그래서 `+1` 같은 보정을 넣으면 **사진 경로에서만** 과대평가가 되어, 진짜 1.95px 짜리가
2.01 로 보고돼 「모듈 2픽셀 이상」 판정을 통과한다. 스모크는 합성 이미지라
`DetectPure` 만 타므로 **그 회귀를 영원히 못 잡는다.** 보정하지 않는다 —
`DetectPure` 에서 1/n 만큼 과소로 나오는 것을 받아들인다. 한계선 경고에서는
**과소평가가 안전한 방향**이기 때문이다(아슬아슬한 것을 "작다"고 하면 다시 찍고,
"충분하다"고 하면 헛걸음시킨다).

## 주의: 셰임이 <u>내부</u> 헤더를 하나 쓴다 — `datamatrix/DMVersion.h`

`sc_bcread.cpp` 의 `module_px` 추정은 심볼의 모듈 수가 필요한데, zxing 의 **공개**
API 는 그것을 내주지 않는다(`Barcode::symbol()` 은 `ZXING_EXPERIMENTAL_API` 전용이고,
그것을 켜면 위의 깨진 `libzint` 사본을 끌어온다). 그래서 공개 접근자 `version()` 이
주는 **판번호**를 `DataMatrix::VersionForDimensions()` 로 되짚는다.

표를 베껴 오지 않았으므로 업스트림이 표를 바꾸면 값이 조용히 틀어지는 대신 **컴파일이
먼저 깨진다.** 다음 동기화 때 이 헤더가 사라졌거나 시그니처가 바뀌었으면 `module_px`
추정만 손보면 된다(못 구하면 0 을 돌려주는 것이 계약이다).

## 주의: `core/src/libzint/` 는 <u>깨진 플레이스홀더</u>다 — 켜면 즉시 빌드가 깨진다

`third_party/zxing-cpp/core/src/libzint/` 아래 **59개 파일**은 내용이 아니라 **한 줄짜리
경로 문자열**이다(예: `aztec.c` 의 전부가 `../../../zint/backend/aztec.c`).
업스트림에서 이것들은 `zint` **git 서브모듈**을 가리키는 심링크였는데, 우리는 얕게
클론한 뒤 `.git` 과 `zint/` 를 지웠으므로 링크가 풀려 텍스트 파일로 남았다.
`third_party/zxing-cpp/.gitmodules` 도 그 죽은 서브모듈을 가리킨다.

**지금은 무해하다** — `ZXING_WRITERS_NEW` 가 OFF 라 `aux_source_directory(src/libzint ...)`
가 아예 실행되지 않아 컴파일 대상에 들어가지 않는다(`core/CMakeLists.txt` 529~537행).

**주의: 그러나 zxing 쓰기(writer)를 켜는 순간 깨진다.** `ZXING_WRITERS_NEW=ON` 이나
`ZXING_EXPERIMENTAL_API=ON`(`Barcode.h` 가 `zint_symbol` 을 물고 들어온다)을 켤 일이
생기면 **먼저 이 사본을 진짜 zint 소스로 채워야** 한다. 마침 이 저장소에는
`dll/barcode/third_party/backend/` 에 zint 2.16.0 전체가 이미 있으므로 거기서 채우거나,
`ZXING_USE_BUNDLED_ZINT=OFF` 로 두어 업스트림이 FetchContent 로 받게 한다.

지우지 않고 남겨 둔 이유는 **업스트림 트리와의 대조를 깨지 않기 위해서**다 —
다음 동기화 때 "파일이 사라졌다"가 아니라 "링크가 풀렸다"로 보여야 한다.

## 셰임의 변경 (업스트림 소스는 고치지 않았다)

### 2026-12-27 — 종류, 기운 막대, 한글

- 읽는 종류에 ITF, UPC-A, UPC-E, Code 93, Codabar 를 더했다(`LUMI_BC_SYM_*`).
- `LUMI_BC_READ_TRY_TILT`: 못 찾으면 그림을 30도와 60도로 돌려 다시 찾고 꼭짓점을 원래 그림의 자리로 되돌린다.
- `LUMI_BC_READ_KOREAN`: 문자 집합을 적지 않은 심볼의 바이트를 UTF-8, EUC-KR, CP949 순서로 읽는다.
- 결과 구조체의 배치는 그대로다.

---

# stb_image.h 벤더링 기록

`sc_build/stb_image.h` — 벤치 하네스 전용 PNG 로더(퍼블릭 도메인). DLL 에 링크되지 않는다.

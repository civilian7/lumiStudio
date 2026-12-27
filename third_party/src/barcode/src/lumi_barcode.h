/* lumi_barcode — libzint 얇은 셰임의 공개 헤더.
 *
 * 설계: docs/superpowers/specs/2026-08-10-barcode-zint-design.md
 *
 * 이 DLL 은 <b>기하만 돌려주고 그리기는 델파이가 한다</b>. libzint 의 출력은
 * 링크드리스트(zint_vector_rect->next ...)라 FFI 로 넘기기 나쁘므로 평탄 배열 +
 * 단일 소유권으로 바꾼다.
 *
 * 주의: 좌표 단위 — 1 모듈 = 1.0
 *   libzint 의 vector.c 는 scale 에 고정 승수 2.0 을 곱한다(`scale = symbol->scale * 2.0f`).
 *   즉 기본 scale=1.0 에서 1 모듈 = 2 단위다. 이 셰임이 2 로 나눠 모듈 격자로 정규화한다.
 *   델파이가 "모듈 몇 개짜리 바"인지 정수로 알아야 정수 픽셀 스냅이 성립하기 때문이다.
 */
#ifndef LUMI_BARCODE_H
#define LUMI_BARCODE_H

#ifdef __cplusplus
extern "C" {
#endif

#ifdef LUMI_BARCODE_EXPORTS
#  define LUMI_BC_API __declspec(dllexport)
#else
#  define LUMI_BC_API __declspec(dllimport)
#endif

#define LUMI_BC_ERRMSG_LEN 256

/* --- 기하(전부 모듈 단위) ------------------------------------------------ */

typedef struct {
    float x, y;         /* 좌상단 */
    float w, h;
} lumi_bc_rect;

/* MaxiCode 전용 — 육각형 모듈 */
typedef struct {
    float cx, cy;       /* 중심 */
    float diameter;     /* 짧은(최소) 지름 */
    int   rotation;     /* 0/90/180/270 */
} lumi_bc_hexagon;

/* MaxiCode 중앙 과녁 등 */
typedef struct {
    float cx, cy;
    float diameter;
    float width;        /* 둘레 두께. 0 이면 채움 */
} lumi_bc_circle;

/* HRT(사람이 읽는 텍스트) */
typedef struct {
    float x, y;         /* x 는 halign 기준, y 는 baseline 기준 */
    float fsize;
    int   halign;       /* 0=가운데 1=왼쪽 2=오른쪽 */
    int   rotation;
    int   text_offset;  /* 아래 text_pool 안의 바이트 오프셋(UTF-8, NUL 종결) */
} lumi_bc_text;

typedef struct {
    float width, height;        /* 전체 크기(모듈 단위) */

    int rect_count;
    int hexagon_count;
    int circle_count;
    int text_count;

    const lumi_bc_rect*    rects;
    const lumi_bc_hexagon* hexagons;
    const lumi_bc_circle*  circles;
    const lumi_bc_text*    texts;
    const char*          text_pool;   /* lumi_bc_text.text_offset 이 가리키는 UTF-8 풀 */

    int rows, columns;          /* 2D 모듈 격자. 1D 는 rows=1 */
    int encoded_len;            /* zint 가 실제로 인코딩한 바이트 수 */
} lumi_bc_result;

/* --- 입력 옵션 ------------------------------------------------------------ */

typedef struct {
    int   height;               /* 심볼 높이(모듈). 0 이면 zint 기본 */
    int   whitespace_width;     /* 좌우 여백(모듈). -1 이면 zint 기본(quiet zone) */
    int   whitespace_height;
    int   border_width;
    int   output_options;       /* zint output_options 그대로 */
    int   input_mode;           /* zint input_mode 그대로 */
    int   eci;
    int   option_1, option_2, option_3;  /* 심볼로지별 특수 옵션 */
    int   show_hrt;             /* 0/1 */
    float dot_size;
    float guard_descent;
    float text_gap;

    /* 1차 메시지(NUL 종결 UTF-8). NULL 이나 빈 문자열이면 지정하지 않은 것.
     *
     * 두 군데서 쓴다:
     *   - GS1 Composite(*_CC): 선형 성분의 데이터. data 는 2D 성분이 된다.
     *     이것이 없으면 zint 가 "No primary (linear component)" 로 실패한다.
     *   - MaxiCode 모드 2/3: 우편번호·국가코드·서비스코드를 담은 구조화 캐리어 메시지.
     *
     * zint 의 symbol->primary 는 128바이트 고정이라 그보다 길면 잘리는 대신 오류로 낸다 —
     * 조용히 자르면 다른 코드가 인코딩되고도 성공으로 보인다. */
    const char* primary;
} lumi_bc_options;

/* --- API ------------------------------------------------------------------ */

/* 인코딩. 성공 0, 그 외 zint 오류코드(>= 2 는 실패, 1~4 경고).
 * 실패해도 errmsg 는 채운다(비어 있지 않음). *out 은 성공 시에만 설정된다. */
LUMI_BC_API int __cdecl lumi_bc_encode(int symbology,
                                   const unsigned char* data, int len,
                                   const lumi_bc_options* opt,
                                   lumi_bc_result** out,
                                   char* errmsg, int errmsg_len);

/* lumi_bc_encode 가 돌려준 결과를 해제한다. NULL 허용. */
LUMI_BC_API void __cdecl lumi_bc_free(lumi_bc_result* r);

/* 이 DLL 이 감싼 zint 버전 문자열("2.16.0"). 정적 저장소 — 해제 금지. */
LUMI_BC_API const char* __cdecl lumi_bc_version(void);

/* 지정 zint 심볼로지 id 를 이 빌드가 지원하는지. 지원하면 1. */
LUMI_BC_API int __cdecl lumi_bc_symbology_supported(int symbology);

/* 심볼로지 능력 비트(ZINT_CAP_* 를 그대로 돌려준다). 지원하지 않는 id 면 0.
   주의: "이 심볼로지가 매트릭스인가" 같은 판정을 호출부가 목록으로 갖지 않게 하려는 것이다 —
   zint 가 아는 것을 zint 에게 묻는다. */
LUMI_BC_API unsigned int __cdecl lumi_bc_symbology_caps(int symbology);

/* --- 판독 (zxing-cpp) ------------------------------------------------------ */

/* 이 DLL 이 감싼 zxing-cpp 버전 문자열("2.3.0"). 정적 저장소 — 해제 금지. */
LUMI_BC_API const char* __cdecl lumi_bc_reader_version(void);

/* 찾을 심볼로지 비트마스크. 0 이면 DataMatrix 만 본다(우리 기본 용도).
   주의: 전부 켜면 느려지고 <b>오탐이 생긴다</b> — 본문 글자 뭉치를 1D 로 읽는 일이 있다.
   주의: 아래 어느 비트에도 걸리지 않는 값(오타 난 마스크)도 <b>조용히 DataMatrix</b> 로
     떨어진다. 빈 집합을 그대로 넘기면 zxing 이 "제한 없음"으로 읽어 전 심볼로지를
     뒤지기 때문이다 — 잘못 부른 호출을 가장 느리고 오탐 많은 경로로 보내느니
     기본 용도로 떨어뜨린다. */
#define LUMI_BC_SYM_DATAMATRIX 0x0001u
#define LUMI_BC_SYM_QRCODE     0x0002u
#define LUMI_BC_SYM_AZTEC      0x0004u
#define LUMI_BC_SYM_PDF417     0x0008u
#define LUMI_BC_SYM_CODE128    0x0010u
#define LUMI_BC_SYM_CODE39     0x0020u
#define LUMI_BC_SYM_EAN13      0x0040u
#define LUMI_BC_SYM_EAN8       0x0080u
/* 2026-12-27 부터. 옛 DLL 은 이 비트를 모르고 조용히 무시하므로(위 주의), 부르기 전에
   lumi_bc_read_formats 로 확인한다. */
#define LUMI_BC_SYM_ITF        0x0100u
/* 주의: UPCA 를 켜면 0 으로 시작하는 EAN-13 이 12자리 UPC-A 로 온다(같은 막대다). */
#define LUMI_BC_SYM_UPCA       0x0200u
#define LUMI_BC_SYM_UPCE       0x0400u
#define LUMI_BC_SYM_CODE93     0x0800u
#define LUMI_BC_SYM_CODABAR    0x1000u

/* 판독 옵션 플래그. */
/* 회전·반전까지 뒤진다. 느리지만 사진 판정에는 켠다. */
#define LUMI_BC_READ_TRY_HARDER   0x0001u
/* 한 장에서 여러 개를 찾는다. 끄면 처음 하나에서 멈춘다. */
#define LUMI_BC_READ_MULTI        0x0002u
/* 주의: <b>찾았으나 못 푼</b> 심볼도 돌려준다(ok=0, 위치는 채워짐).
   이것이 있어야 "모듈이 1.4픽셀이라 못 읽었다"를 말할 수 있다. */
#define LUMI_BC_READ_RETURN_ERRORS 0x0004u
/* 못 찾았을 때만, 그림을 30도와 60도 돌려 막대 코드를 다시 찾는다. 엔진은 가로와 세로로만
   훑어서 20도쯤까지만 읽는다(정사각 코드는 어느 각도든 읽는다). 꼭짓점과 각도는 원래 그림의
   것으로 되돌려 준다. */
#define LUMI_BC_READ_TRY_TILT     0x0008u
/* 문자 집합을 밝히지 않은(ECI 가 없는) 정사각 코드의 글이 UTF-8 이 아니면 한국어 완성형
   (CP949, EUC-KR 을 포함한다)으로 본다. 끄면 엔진이 어림한다: 한국어를 일본어로 읽는다. */
#define LUMI_BC_READ_KOREAN       0x0010u
/* LUMI_BC_READ_MULTI 일 때 한 장에서 찾을 개수(1..255). 0 이면 8. */
#define LUMI_BC_READ_MAX_SHIFT    8

/* 읽힌 심볼 하나.
 *
 * 주의: <b>packed 로 선언하지 말 것.</b> 델파이 `packed record` · 러스트
 *   `#[repr(C, packed)]` 는 FFI 의 몸에 밴 습관이지만 여기서는 <b>레이아웃이
 *   어긋난다</b> — x64 에서 bytes_len 뒤에 <b>4바이트 구멍</b>이 있어, packed 로
 *   선언하면 text 부터 뒤의 모든 필드가 4바이트씩 밀린다. 자연 정렬로 선언한다
 *   (델파이는 그냥 `record`, 러스트는 `#[repr(C)]`).
 *
 *   실측 오프셋 — 스모크의 test_read_layout 이 <b>양 플랫폼에서 검사</b>하므로,
 *   구조체를 고치면 이 표와 함께 그 시험도 고쳐야 한다:
 *
 *     필드          x64    x86
 *     ok              0      0
 *     symbology       4      4
 *     bytes           8      8
 *     bytes_len      16     12
 *     (구멍)     20..24      -      ← x64 에만 있다
 *     text           24     16
 *     x, y, w, h     32     20
 *     corner_x       48     36
 *     corner_y       64     52
 *     angle          80     68
 *     module_px      84     72
 *     sizeof         88     76
 */
typedef struct {
    /* 성공하면 1. LUMI_BC_READ_RETURN_ERRORS 로 돌려받은 실패 심볼은 0. */
    int          ok;
    /* LUMI_BC_SYM_* 중 하나. 위 목록에 없는 심볼로지면 0. */
    unsigned int symbology;
    /* 주의: 원시 바이트 — <b>UUID 는 16바이트 이진</b>이라 문자열로만 주면 못 쓴다.
       ok=0 이면 len=0. 결과 블록이 소유한다. */
    const unsigned char* bytes;
    int          bytes_len;
    /* UTF-8 해석. 이진 데이터면 비어 있을 수 있다. 결과 블록이 소유한다. */
    const char*  text;
    /* 이미지 안 <b>축정렬</b> 바운딩 박스. ok=0 이어도 채워진다.
       주의: w/h 는 <b>코너 좌표의 차</b>이지 "덮은 픽셀 수"가 아니다. 즉 크롭하려면
         <b>x .. x+w 를 포함</b>해서 w+1 픽셀을 가져가야 한다 — x .. x+w-1 로 자르면
         마지막 열·행을 잃는다. 아래 module_px 의 계산과 단위를 맞추려고 이렇게 뒀다.
         주의: 검출 경로에 따라 코너가 포함형이기도 배타형이기도 해서(module_px 참조)
           "한 픽셀 잃는" 경우와 아닌 경우가 <b>섞인다</b> — 그래서 더 위험하다.
       주의: 기울어진 심볼의 크기를 이것으로 재지 말 것 — 45° 기울면 √2 배 과대다.
         변 길이가 필요하면 아래 corner 를 쓴다. */
    int          x, y, w, h;
    /* 네 코너의 픽셀 좌표. 순서는 <b>좌상·우상·우하·좌하</b>(심볼 기준이라
       이미지가 회전돼 있으면 이미지 기준 좌상단이 아닐 수 있다). ok=0 이어도 채워진다.
       주의: 모듈 픽셀을 호출자가 직접 재야 할 때(아래 module_px 참조) 여기 두 코너의
         거리를 그 변의 모듈 수로 나눈다 — 기울기에 영향받지 않는 유일한 방법이다. */
    int          corner_x[4];
    int          corner_y[4];
    /* 기운 각도(도). 주의: <b>양수가 시계 방향</b>이다 — 이미지 좌표는 y 가 아래로
       증가하는데 zxing 이 atan2(dy, dx) 를 그대로 쓰기 때문이다. 보정 회전을
       걸 때 부호를 뒤집지 말 것.
       주의: zxing 이 정수 도로만 준다 — 소수는 담기지 않고, "모르는 것"과 "정확히 0°"가
         구별되지 않는다(둘 다 0). */
    float        angle;
    /* 주의: 모듈 하나가 몇 픽셀인가. 진단이 여기서 나온다 — 설계서의 한계선은 2.0 이다.
       추정할 수 없으면 0.
       주의: <b>DataMatrix 와 QRCode 에서만 나온다.</b> Aztec·PDF417·1D 는 언제나 0 이다
         — zxing 의 공개 API 가 그 심볼로지의 모듈 수를 내주지 않는다.
         <b>0 을 "판독 실패"로 읽지 말 것.</b> 실패 여부는 ok 로만 본다.
       주의: ok=0 이면 <b>대개</b> 0 이다 — 검출·오류정정 단계에서 실패하면 zxing 이
         심볼 크기를 결과에 싣지 않는다. 다만 비트스트림 파서까지 간 뒤 실패한
         경우에는 크기가 실려 0 이 아닌 값이 나온다. 그러므로
         <b>module_px == 0 을 "실패 심볼" 판별에 쓰면 안 된다.</b>
         0 이 나왔는데 모듈 픽셀이 필요하면 corner 두 점 거리를 <b>발행 때 쓴
         모듈 수</b>로 부르는 쪽이 나눈다. */
    float        module_px;
} lumi_bc_symbol;

/* 판독 결과. lumi_bc_read_free 로 해제한다. */
typedef struct {
    int                 count;
    const lumi_bc_symbol* symbols;
} lumi_bc_read_result;

/* 회색조 버퍼에서 심볼을 읽는다.
 *   gray    : 8비트 회색조. 0=검정.
 *   stride  : 한 행의 바이트 수. 0 이면 width 로 본다.
 *   symbologies : LUMI_BC_SYM_* 비트마스크. 0 이면 DataMatrix 만.
 *   flags   : LUMI_BC_READ_* 비트마스크.
 * 성공(0개를 찾은 것 포함) 0, 인자 오류 -1, 내부 실패 -2.
 * *out 은 성공 시에만 설정된다. 실패해도 errmsg 는 채운다. */
LUMI_BC_API int __cdecl lumi_bc_read(const unsigned char* gray,
                                 int width, int height, int stride,
                                 unsigned int symbologies,
                                 unsigned int flags,
                                 lumi_bc_read_result** out,
                                 char* errmsg, int errmsg_len);

/* 이 DLL 이 아는 LUMI_BC_SYM_* 전부. 옛 DLL 에는 없는 export 다: 이름이 없으면 0x00FF 이고
   LUMI_BC_READ_TRY_TILT 와 LUMI_BC_READ_KOREAN 도 없다. */
LUMI_BC_API unsigned int __cdecl lumi_bc_read_formats(void);

/* lumi_bc_read 가 돌려준 결과를 해제한다. NULL 허용. */
LUMI_BC_API void __cdecl lumi_bc_read_free(lumi_bc_read_result* r);

/* 이 DLL 이 쓰는 lumi_bc_symbol 의 sizeof (x64 88, x86 76).
 *
 * 주의: <b>호출자가 로드 직후 자기 것과 대조하라고 둔 것이다.</b> 위 오프셋 표는
 *   <b>소스에 박힌 숫자</b>라, 호출자가 컴파일 때 그것과 자기 레이아웃을 맞춰 봐야
 *   소용이 있다 — 그런데 DLL 과 호출자는 <b>다른 저장소에서 따로 빌드</b>된다.
 *   낡은 exe 에 새 DLL 을 얹으면 <b>양쪽 다 자기 숫자로 통과하고</b> 구조체 배열을
 *   서로 다른 보폭으로 걷는다: 두 번째 심볼부터 좌표·바이트 포인터가 어긋나는데,
 *   충돌하지 않고 <b>그럴듯한 값</b>이 나와 조용히 틀린다.
 *   이 구조체는 실제로 두 번 커졌다(코너 4점 추가, module_px 추가).
 *
 * 주의: <b>옛 DLL 에는 없는 export 다.</b> 동적 로드하는 호출자는 이름이 없으면 그냥
 *   건너뛴다(필수가 아니다). 있으면 다르면 <b>한 번이라도 부르기 전에</b> 멈춘다. */
LUMI_BC_API unsigned int __cdecl lumi_bc_symbol_size(void);

#ifdef __cplusplus
}
#endif

#endif /* LUMI_BARCODE_H */

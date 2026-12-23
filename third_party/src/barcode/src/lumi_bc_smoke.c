/* lumi_barcode 인코딩·판독 스모크 — GUI 없이 도는 콘솔 하네스.
 *
 * 확인하는 것:
 *   1) 대표 심볼로지가 오류 없이 인코딩되는가
 *   2) 주의: 좌표가 <b>모듈 격자</b>인가 — 1D 바 폭이 정수 배수여야 한다.
 *      이게 깨지면 정수 픽셀 스냅이 성립하지 않아 인쇄 판독이 무너진다.
 *   3) 결과 소유권이 단일 블록인가(free 한 번 뒤 재호출이 멀쩡한가)
 *   4) 주의: 인코딩 → 래스터화 → 판독 <b>왕복</b>이 서는가, 그리고 모듈당 픽셀을
 *      올려 가며 재서 <b>어디서부터 읽히는지</b>를 실측으로 남긴다.
 */
#include <stdio.h>
#include <stdlib.h>
#include <stddef.h>
#include <string.h>
#include <math.h>
#include <io.h>
#include <fcntl.h>

#include "zint.h"
#include "lumi_barcode.h"

static int g_pass = 0, g_fail = 0;

static void ok(int cond, const wchar_t *what) {
    if (cond) {
        g_pass++;
        wprintf(L"PASS %s\n", what);
    } else {
        g_fail++;
        wprintf(L"FAIL %s\n", what);
    }
}

/* 값이 (거의) 정수인가 — float 왕복 오차만 허용한다. */
static int is_integral(float v) {
    float d = v - (float)floor((double)v + 0.5);
    return d < 0.0005f && d > -0.0005f;
}

static void test_symbology(int sym, const char *data, const wchar_t *label,
                           int expect_module_grid) {
    lumi_bc_result *r = NULL;
    char err[LUMI_BC_ERRMSG_LEN];
    int rc = lumi_bc_encode(sym, (const unsigned char *)data, (int)strlen(data),
                          NULL, &r, err, (int)sizeof(err));

    if (rc >= ZINT_ERROR || !r) {
        g_fail++;
        wprintf(L"FAIL %s — rc=%d (%hs)\n", label, rc, err);
        return;
    }

    g_pass++;
    wprintf(L"PASS %s — %d rect, %.0f x %.0f 모듈, rows=%d cols=%d\n",
            label, r->rect_count, r->width, r->height, r->rows, r->columns);

    /* 주의: 성공했으면 errmsg 는 비어 있어야 한다. 이걸 아무도 단정하지 않아, 초기화용
       lumi_set_err(.., "") 이 폴백 문구에 걸려 <b>모든 성공 호출에</b> "알 수 없는 오류"가
       붙어 있었다. 갤러리 상태 줄에 오류로 나타나서야 드러났다 —
       실패 경로만 보고 성공 경로의 불변식을 보지 않은 결과다. */
    ok(rc == 0 ? err[0] == '\0' : 1, L"  └ 성공이면 errmsg 비어 있음");

    if (expect_module_grid) {
        /* 주의: 1D 는 모든 사각형의 x/width 가 모듈 정수여야 한다. 하나라도 어긋나면
           델파이가 정수 스냅을 할 수 없다 — 바 폭 비율이 깨져 리더가 오독한다. */
        int i, bad = 0;
        for (i = 0; i < r->rect_count; i++) {
            if (!is_integral(r->rects[i].x) || !is_integral(r->rects[i].w)) {
                if (bad < 3) {
                    wprintf(L"     ! rect[%d] x=%.4f w=%.4f\n", i, r->rects[i].x, r->rects[i].w);
                }
                bad++;
            }
        }
        ok(bad == 0, L"  └ 모듈 격자 정수성");
    }

    lumi_bc_free(r);
}

#define SMOKE_QUIET 4   /* 여백(모듈). 없으면 판독기가 심볼 경계를 못 잡는다 */

/* 모듈 격자(lumi_bc_result)를 px 픽셀/모듈로 이미 있는 버퍼의 (ox,oy) 에 칠한다.
   주의: 이 함수가 왕복 시험의 핵심이다: 인코딩 결과가 <b>모듈 격자</b>(1 모듈 = 1.0)라
     이렇게 직접 칠할 수 있고, 그 덕에 이미지 코덱 없이 시험 이미지가 생긴다.
   ox/oy 는 <b>심볼 좌상단</b>의 픽셀 위치다(여백은 부르는 쪽이 잡는다). */
static void paint_modules(unsigned char *buf, int bufW, int bufH,
                          int ox, int oy, const lumi_bc_result *r, int px) {
    int i;
    for (i = 0; i < r->rect_count; i++) {
        const lumi_bc_rect *q = &r->rects[i];
        const int x0 = ox + (int)(q->x * px);
        const int y0 = oy + (int)(q->y * px);
        const int x1 = ox + (int)((q->x + q->w) * px);
        const int y1 = oy + (int)((q->y + q->h) * px);
        int x, y;
        for (y = y0; y < y1 && y < bufH; y++) {
            for (x = x0; x < x1 && x < bufW; x++) {
                if (x >= 0 && y >= 0) {
                    buf[(size_t)y * bufW + x] = 0x00;
                }
            }
        }
    }
}

/* 심볼 하나를 여백까지 붙여 새 버퍼에 칠한다. */
static unsigned char *render_modules(const lumi_bc_result *r, int px, int *out_w, int *out_h) {
    const int w = (int)(r->width  + SMOKE_QUIET * 2) * px;
    const int h = (int)(r->height + SMOKE_QUIET * 2) * px;
    unsigned char *buf = (unsigned char *)malloc((size_t)w * h);
    if (!buf) {
        return NULL;
    }

    memset(buf, 0xFF, (size_t)w * h);
    paint_modules(buf, w, h, SMOKE_QUIET * px, SMOKE_QUIET * px, r, px);
    *out_w = w;
    *out_h = h;
    return buf;
}

/* 두 값이 허용 오차 안인가. */
static int near_f(float a, float b, float tol) {
    const float d = a - b;
    return d < tol && d > -tol;
}

static void test_read_roundtrip(void) {
    /* 주의: 이진 16바이트로 시험한다 — 문자열로 하면 base-256 경로가 안 걸린다.
       우리 실제 용도(UUID)가 바로 그 경로다. */
    const unsigned char payload[16] = {
        0x01,0x23,0x45,0x67,0x89,0xAB,0xCD,0xEF,
        0xFE,0xDC,0xBA,0x98,0x76,0x54,0x32,0x10
    };
    /* 모듈당 픽셀 1~4 의 <b>관측된</b> 읽힘. 값을 바꿔 시험을 통과시키는 것이
       아니라, 실측이 달라지면 여기를 고치고 그 사실을 기록한다.
       주의: 설계서의 「모듈 2픽셀」은 <b>사진·스캔본</b>의 한계선이고, 여기 이미지는
         잡음 없이 정확히 정렬된 합성본이라 1px 에서도 읽힌다(실측 2026-09-02).
         이 표가 0 으로 바뀌면 판독이 나빠진 것이니 원인을 찾을 것. */
    const int expect[4] = { 1, 1, 1, 1 };
    char err[LUMI_BC_ERRMSG_LEN];
    lumi_bc_result *enc = NULL;
    int rc, px;

    rc = lumi_bc_encode(BARCODE_DATAMATRIX, payload, 16, NULL, &enc, err, (int)sizeof(err));
    ok(rc < ZINT_ERROR && enc != NULL, L"DataMatrix 이진 16바이트 인코딩");
    if (!enc) {
        return;
    }

    wprintf(L"  심볼 %.0f x %.0f 모듈 (rows=%d cols=%d)\n",
            enc->width, enc->height, enc->rows, enc->columns);

    for (px = 1; px <= 4; px++) {
        int w = 0, h = 0, got = 0;
        wchar_t what[80];
        unsigned char *img = render_modules(enc, px, &w, &h);
        lumi_bc_read_result *rd = NULL;
        int rr;

        ok(img != NULL, L"  └ 시험 이미지 생성");
        if (!img) {
            continue;
        }

        rr = lumi_bc_read(img, w, h, w, LUMI_BC_SYM_DATAMATRIX,
                        LUMI_BC_READ_TRY_HARDER | LUMI_BC_READ_RETURN_ERRORS,
                        &rd, err, (int)sizeof(err));
        if (rr == 0 && rd && rd->count > 0 && rd->symbols[0].ok) {
            got = (rd->symbols[0].bytes_len == 16
                   && memcmp(rd->symbols[0].bytes, payload, 16) == 0);
        }

        wprintf(L"  · px=%d  %dx%d  rc=%d  count=%d", px, w, h, rr, rd ? rd->count : 0);
        if (rd && rd->count > 0) {
            wprintf(L"  ok=%d  bytes=%d  box=%d,%d %dx%d  angle=%.0f  module_px=%.3f  sym=0x%X",
                    rd->symbols[0].ok, rd->symbols[0].bytes_len,
                    rd->symbols[0].x, rd->symbols[0].y, rd->symbols[0].w, rd->symbols[0].h,
                    rd->symbols[0].angle, rd->symbols[0].module_px, rd->symbols[0].symbology);
        }
        wprintf(L"\n");

        swprintf(what, 80, L"  └ 모듈 %dpx 왕복(기대 %s)", px, expect[px - 1] ? L"읽힘" : L"못읽음");
        ok(got == expect[px - 1], what);

        if (rd && rd->count > 0 && rd->symbols[0].ok) {
            /* 주의: module_px 를 <b>단언</b>한다. 찍기만 하면 보정 회귀가 그대로 지나간다.
               합성 순수 이미지는 DetectPure 를 타고 그 코너는 포함형이라 코너 간격이
               n*px - 1 이다 — 그래서 모듈당 1/n 만큼 <b>과소</b>로 나오는 것이 정상이다
               (실측 2026-09-02: 18모듈에서 px=2 → 1.944).

               주의: 진짜 방어선은 <b>엄격 부등호</b> `< px` 다. `<= px` 로 두면 안 된다 —
                 코너 간격에 +1 보정을 되넣는 순간 DetectPure 에서 module_px 가 정확히
                 px 가 되는데, `<=` 는 그 등호를 <b>통과시켜</b> 회귀를 그냥 놓친다.
                 (그 보정은 사진 경로에서 과대평가가 되어 「모듈 2픽셀 이상」 판정을
                  새게 하는데, 스모크는 합성 이미지라 그 경로를 못 탄다.)
               주의: 허용오차도 <b>모듈 수에 비례</b>해야 한다. 0.02 같은 상수로 두면
                 cols >= 50 인 큰 심볼에서 1/cols 가 오차에 묻혀 <b>검사가 조용히
                 사라진다</b> — 지금 심볼이 18모듈이라 우연히 잡히고 있을 뿐이고,
                 페이로드를 키우는 순간 방어가 없어진다. 그래서 0.5/cols 로 묶는다. */
            const float expect_mod = (float)px - 1.0f / (float)enc->columns;
            const float tol        = 0.5f / (float)enc->columns;
            swprintf(what, 80, L"  └ module_px %.3f (기대 %.3f ±%.3f, px 미만)",
                     rd->symbols[0].module_px, expect_mod, tol);
            ok(near_f(rd->symbols[0].module_px, expect_mod, tol)
               && rd->symbols[0].module_px < (float)px, what);

            ok(rd->symbols[0].w == enc->columns * px - 1
               && rd->symbols[0].h == enc->rows * px - 1, L"  └ 바운딩 박스 = 코너 간격");
            ok(rd->symbols[0].symbology == LUMI_BC_SYM_DATAMATRIX, L"  └ symbology 되돌림");
            ok(rd->symbols[0].angle == 0.0f, L"  └ 정렬된 심볼은 angle=0");
        }

        lumi_bc_read_free(rd);
        free(img);
    }

    lumi_bc_free(enc);
}

/* 주의: 심볼 <b>둘</b>을 나란히 칠해 읽는다.
   이것이 없으면 브리프가 가장 걱정한 것들이 한 번도 실행되지 않는다:
   LUMI_BC_READ_MULTI 경로, 그리고 reserve 로 지킨 blobs/texts <b>포인터 안정성</b>
   (심볼이 하나면 재할당이 없어 결함이 있어도 통과한다). */
static void test_read_multi(void) {
    const unsigned char pa[16] = {
        0x01,0x23,0x45,0x67,0x89,0xAB,0xCD,0xEF,
        0xFE,0xDC,0xBA,0x98,0x76,0x54,0x32,0x10
    };
    const unsigned char pb[16] = {
        0xA0,0xA1,0xA2,0xA3,0xA4,0xA5,0xA6,0xA7,
        0x5F,0x5E,0x5D,0x5C,0x5B,0x5A,0x59,0x58
    };
    const int px = 4;
    char err[LUMI_BC_ERRMSG_LEN];
    lumi_bc_result *ea = NULL;
    lumi_bc_result *eb = NULL;
    lumi_bc_read_result *rd = NULL;
    unsigned char *img;
    int w, h, rr, i, seen_a = 0, seen_b = 0;

    lumi_bc_encode(BARCODE_DATAMATRIX, pa, 16, NULL, &ea, err, (int)sizeof(err));
    lumi_bc_encode(BARCODE_DATAMATRIX, pb, 16, NULL, &eb, err, (int)sizeof(err));
    ok(ea != NULL && eb != NULL, L"두 심볼 인코딩");
    if (!ea || !eb) {
        lumi_bc_free(ea);
        lumi_bc_free(eb);
        return;
    }

    w = (int)(ea->width + eb->width + SMOKE_QUIET * 4) * px;
    h = (int)((ea->height > eb->height ? ea->height : eb->height) + SMOKE_QUIET * 2) * px;
    img = (unsigned char *)malloc((size_t)w * h);
    ok(img != NULL, L"  └ 두 심볼 이미지 생성");
    if (!img) {
        lumi_bc_free(ea);
        lumi_bc_free(eb);
        return;
    }

    memset(img, 0xFF, (size_t)w * h);
    paint_modules(img, w, h, SMOKE_QUIET * px, SMOKE_QUIET * px, ea, px);
    paint_modules(img, w, h, (int)(ea->width + SMOKE_QUIET * 3) * px, SMOKE_QUIET * px, eb, px);

    rr = lumi_bc_read(img, w, h, w, LUMI_BC_SYM_DATAMATRIX,
                    LUMI_BC_READ_TRY_HARDER | LUMI_BC_READ_MULTI, &rd, err, (int)sizeof(err));
    wprintf(L"  · 두 심볼 %dx%d  rc=%d  count=%d\n", w, h, rr, rd ? rd->count : 0);
    ok(rr == 0 && rd != NULL && rd->count == 2, L"  └ MULTI 로 둘 다 찾음");

    if (rd) {
        for (i = 0; i < rd->count; i++) {
            const lumi_bc_symbol *s = &rd->symbols[i];
            wprintf(L"    [%d] ok=%d bytes=%d box=%d,%d %dx%d module_px=%.3f text_len=%d\n",
                    i, s->ok, s->bytes_len, s->x, s->y, s->w, s->h,
                    s->module_px, (int)strlen(s->text));
            if (s->ok && s->bytes_len == 16) {
                if (memcmp(s->bytes, pa, 16) == 0) { seen_a++; }
                if (memcmp(s->bytes, pb, 16) == 0) { seen_b++; }
            }
        }

        /* 주의: 여기가 포인터 안정성 검사다 — 재할당이 있었으면 두 번째 심볼의
           bytes/text 가 해제된 메모리를 가리켜 비교가 어긋난다. */
        ok(seen_a == 1 && seen_b == 1, L"  └ 두 페이로드가 각각 하나씩(포인터 안정성)");
    }

    lumi_bc_read_free(rd);
    free(img);
    lumi_bc_free(ea);
    lumi_bc_free(eb);
}

/* 주의: 모듈을 뭉개 <b>ok=0 분기</b>를 태운다(LUMI_BC_READ_RETURN_ERRORS).
   결과가 정정될지 실패할지는 zxing 이 정하므로 <b>불변식</b>만 단언한다 —
   기대값을 박으면 라이브러리를 올릴 때마다 거짓 실패가 난다. */
static void test_read_damaged(void) {
    const unsigned char payload[16] = {
        0x01,0x23,0x45,0x67,0x89,0xAB,0xCD,0xEF,
        0xFE,0xDC,0xBA,0x98,0x76,0x54,0x32,0x10
    };
    const int px = 4;
    char err[LUMI_BC_ERRMSG_LEN];
    lumi_bc_result *enc = NULL;
    lumi_bc_read_result *rd = NULL;
    unsigned char *img;
    int w = 0, h = 0, rr, x, y, x0, y0, x1, y1;

    lumi_bc_encode(BARCODE_DATAMATRIX, payload, 16, NULL, &enc, err, (int)sizeof(err));
    if (!enc) {
        ok(0, L"손상 시험용 인코딩");
        return;
    }

    img = render_modules(enc, px, &w, &h);
    if (!img) {
        ok(0, L"손상 시험용 이미지");
        lumi_bc_free(enc);
        return;
    }

    /* 데이터 영역 한가운데를 반전한다. 파인더·타이밍 패턴은 그대로 두어야
       "찾았으나 못 푼" 상태가 된다 — 다 지우면 그냥 못 찾는다. */
    x0 = (int)(SMOKE_QUIET + 4) * px;
    y0 = (int)(SMOKE_QUIET + 4) * px;
    x1 = (int)(SMOKE_QUIET + enc->width  - 4) * px;
    y1 = (int)(SMOKE_QUIET + enc->height - 4) * px;
    for (y = y0; y < y1 && y < h; y++) {
        for (x = x0; x < x1 && x < w; x++) {
            img[(size_t)y * w + x] = (unsigned char)~img[(size_t)y * w + x];
        }
    }

    rr = lumi_bc_read(img, w, h, w, LUMI_BC_SYM_DATAMATRIX,
                    LUMI_BC_READ_TRY_HARDER | LUMI_BC_READ_RETURN_ERRORS,
                    &rd, err, (int)sizeof(err));
    wprintf(L"  · 손상 심볼  rc=%d  count=%d", rr, rd ? rd->count : 0);
    if (rd && rd->count > 0) {
        wprintf(L"  ok=%d  bytes=%d  box=%d,%d %dx%d  module_px=%.3f",
                rd->symbols[0].ok, rd->symbols[0].bytes_len,
                rd->symbols[0].x, rd->symbols[0].y, rd->symbols[0].w, rd->symbols[0].h,
                rd->symbols[0].module_px);
    }
    wprintf(L"\n");

    /* 주의: count > 0 을 <b>함께</b> 단언한다. 이것이 빠지면, 라이브러리가 바뀌어 손상
       심볼을 아예 못 찾게 됐을 때 rc==0 하나만 통과하고 아래 ok=0 분기 단언 셋이
       통째로 건너뛰어진다 — FAIL 은 안 나고 PASS 수만 줄어 아무도 모른다. */
    ok(rr == 0 && rd != NULL && rd->count > 0,
       L"손상 심볼도 rc=0 + 찾기는 찾는다(못 읽은 것은 오류가 아니다)");
    if (rd && rd->count > 0) {
        const lumi_bc_symbol *s = &rd->symbols[0];
        if (s->ok) {
            ok(s->bytes_len == 16 && memcmp(s->bytes, payload, 16) == 0,
               L"  └ 정정됐으면 바이트가 원본과 같다");
        } else {
            /* ok=0 이면 바이트를 내보내지 않는다 — 믿으면 가짜 UUID 가 된다.
               위치는 채워져 진단에 쓸 수 있어야 한다. */
            ok(s->bytes_len == 0 && s->bytes == NULL && s->w > 0 && s->h > 0,
               L"  └ ok=0 은 바이트 없음 + 위치 있음");
        }
        ok(s->text != NULL, L"  └ text 는 언제나 NULL 이 아니다");
    }

    lumi_bc_read_free(rd);
    free(img);
    lumi_bc_free(enc);
}

/* 주의: lumi_bc_symbol 의 <b>메모리 배치</b>를 고정한다.
   델파이(Task 4)·러스트(Task 5)가 이 구조체를 레코드로 물어야 하는데, FFI 습관대로
   packed 로 선언하면 x64 에서 bytes_len 뒤 4바이트 구멍이 사라져 <b>text 부터 전부
   밀린다</b>. 헤더에 배치표를 적어 뒀고, 이 시험이 그 표가 실제와 맞는지 양 플랫폼에서
   확인한다 — 구조체를 고치면 여기서 먼저 깨져 표를 갱신하게 된다. */
static void test_read_layout(void) {
    wprintf(L"  · lumi_bc_symbol sizeof=%d  ok=%d symbology=%d bytes=%d bytes_len=%d "
            L"text=%d x=%d corner_x=%d corner_y=%d angle=%d module_px=%d\n",
            (int)sizeof(lumi_bc_symbol),
            (int)offsetof(lumi_bc_symbol, ok),        (int)offsetof(lumi_bc_symbol, symbology),
            (int)offsetof(lumi_bc_symbol, bytes),     (int)offsetof(lumi_bc_symbol, bytes_len),
            (int)offsetof(lumi_bc_symbol, text),      (int)offsetof(lumi_bc_symbol, x),
            (int)offsetof(lumi_bc_symbol, corner_x),  (int)offsetof(lumi_bc_symbol, corner_y),
            (int)offsetof(lumi_bc_symbol, angle),     (int)offsetof(lumi_bc_symbol, module_px));

    ok(offsetof(lumi_bc_symbol, ok) == 0 && offsetof(lumi_bc_symbol, symbology) == 4,
       L"레이아웃 — 머리 두 필드");

    if (sizeof(void *) == 8) {
        ok(offsetof(lumi_bc_symbol, bytes) == 8 && offsetof(lumi_bc_symbol, bytes_len) == 16
           && offsetof(lumi_bc_symbol, text) == 24 && offsetof(lumi_bc_symbol, x) == 32
           && offsetof(lumi_bc_symbol, corner_x) == 48 && offsetof(lumi_bc_symbol, corner_y) == 64
           && offsetof(lumi_bc_symbol, angle) == 80 && offsetof(lumi_bc_symbol, module_px) == 84
           && sizeof(lumi_bc_symbol) == 88,
           L"레이아웃 x64 — 헤더 배치표와 일치(bytes_len 뒤 4바이트 구멍)");
    } else {
        ok(offsetof(lumi_bc_symbol, bytes) == 8 && offsetof(lumi_bc_symbol, bytes_len) == 12
           && offsetof(lumi_bc_symbol, text) == 16 && offsetof(lumi_bc_symbol, x) == 20
           && offsetof(lumi_bc_symbol, corner_x) == 36 && offsetof(lumi_bc_symbol, corner_y) == 52
           && offsetof(lumi_bc_symbol, angle) == 68 && offsetof(lumi_bc_symbol, module_px) == 72
           && sizeof(lumi_bc_symbol) == 76,
           L"레이아웃 x86 — 헤더 배치표와 일치(구멍 없음)");
    }

    /* 주의: 구멍이 실제로 있는지 직접 본다. 이 차가 0 이면 packed 로 선언해도 우연히
       맞아떨어져, 하류가 잘못 선언한 것을 아무도 못 잡는 상태가 된다. */
    ok(sizeof(void *) != 8
       || offsetof(lumi_bc_symbol, text) - offsetof(lumi_bc_symbol, bytes_len) == 8,
       L"  └ x64 에는 bytes_len 뒤 4바이트 구멍이 실재한다");

    /* 주의: DLL 이 밖으로 말하는 크기가 이 빌드의 크기와 같아야 한다. 하류(러스트·
       델파이)는 이 값 하나로 「낡은 exe + 새 DLL」을 잡는다 — 소스에 박힌 표만으로는
       양쪽 다 자기 숫자로 통과한다. */
    ok(lumi_bc_symbol_size() == (unsigned int)sizeof(lumi_bc_symbol),
       L"  └ lumi_bc_symbol_size() 가 이 빌드의 sizeof 와 같다");
}

/* 판독 API 의 FFI 계약 — 잘못된 인자로 죽지 않고, 못 찾은 것은 오류가 아니다. */
static void test_read_contract(void) {
    char err[LUMI_BC_ERRMSG_LEN];
    lumi_bc_read_result *rd = NULL;
    unsigned char blank[64 * 64];

    ok(lumi_bc_read(NULL, 10, 10, 0, 0, 0, &rd, err, (int)sizeof(err)) == -1 && err[0] != '\0',
       L"판독 오류 경로(gray=NULL)");
    ok(lumi_bc_read(blank, 0, 10, 0, 0, 0, &rd, err, (int)sizeof(err)) == -1,
       L"판독 오류 경로(width=0)");

    memset(blank, 0xFF, sizeof(blank));
    rd = NULL;
    ok(lumi_bc_read(blank, 64, 64, 64, 0, 0, &rd, err, (int)sizeof(err)) == 0
       && rd != NULL && rd->count == 0,
       L"빈 이미지는 실패가 아니라 0개");
    lumi_bc_read_free(rd);
    lumi_bc_read_free(NULL);   /* NULL 허용 */
}

int main(void) {
    /* stdout 을 와이드(UTF-8) 모드로 — 이후 출력은 wprintf 만 쓴다.
       (setlocale 은 콘솔 코드페이지에 기대므로 쓰지 않는다 — sc_smoke.c 와 같은 판단) */
    _setmode(_fileno(stdout), _O_U8TEXT);

    wprintf(L"lumi_barcode 스모크 — zint %hs / zxing %hs\n\n",
            lumi_bc_version(), lumi_bc_reader_version());

    test_symbology(BARCODE_CODE128,  "SC-BARCODE-1234", L"Code128",     1);
    test_symbology(BARCODE_CODE39,   "ABC123",          L"Code39",      1);
    test_symbology(BARCODE_EAN13,    "5012345678900",   L"EAN-13",      1);
    test_symbology(BARCODE_UPCA,     "72527270270",     L"UPC-A",       1);
    test_symbology(BARCODE_C25INTER, "1234567890",      L"ITF",         1);
    test_symbology(BARCODE_CODABAR,  "A1234B",          L"Codabar",     1);
    test_symbology(BARCODE_DBAR_OMN, "0950110153001",   L"GS1 DataBar", 1);

    /* 2D — 격자형도 모듈 정수다 */
    test_symbology(BARCODE_QRCODE,   "https://example.com", L"QR",       1);
    test_symbology(BARCODE_DATAMATRIX, "SC-DM-0001",    L"DataMatrix",  1);
    test_symbology(BARCODE_PDF417,   "SC-PDF417-TEST",  L"PDF417",      1);
    test_symbology(BARCODE_AZTEC,    "SC-AZTEC-TEST",   L"Aztec",       1);

    /* MaxiCode 는 육각형이라 모듈 정수성을 요구하지 않는다 */
    test_symbology(BARCODE_MAXICODE, "SC-MAXI",         L"MaxiCode",    0);

    /* 오류 경로 — 잘못된 데이터는 rc>=ZINT_ERROR 와 errmsg 를 내야 한다 */
    {
        lumi_bc_result *r = NULL;
        char err[LUMI_BC_ERRMSG_LEN];
        int rc = lumi_bc_encode(BARCODE_EAN13, (const unsigned char *)"XYZ", 3, NULL, &r,
                              err, (int)sizeof(err));
        ok(rc >= ZINT_ERROR && r == NULL && err[0] != '\0', L"오류 경로(EAN 에 문자)");
    }

    /* 소유권 — free 뒤 재호출이 멀쩡한가 */
    {
        lumi_bc_result *a = NULL, *b = NULL;
        char err[LUMI_BC_ERRMSG_LEN];
        lumi_bc_encode(BARCODE_CODE128, (const unsigned char *)"A", 1, NULL, &a, err, (int)sizeof(err));
        lumi_bc_free(a);
        lumi_bc_encode(BARCODE_CODE128, (const unsigned char *)"B", 1, NULL, &b, err, (int)sizeof(err));
        ok(b != NULL && b->rect_count > 0, L"free 후 재인코딩");
        lumi_bc_free(b);
        lumi_bc_free(NULL);   /* NULL 허용 */
    }

    ok(lumi_bc_symbology_supported(BARCODE_CODE128) == 1, L"symbology_supported(Code128)");
    ok(lumi_bc_symbology_supported(9999) == 0,            L"symbology_supported(없는 값)");

    wprintf(L"\n--- 판독(zxing) ---\n");
    test_read_layout();
    test_read_contract();
    test_read_roundtrip();
    test_read_multi();
    test_read_damaged();

    wprintf(L"\n=== %d PASS, %d FAIL ===\n", g_pass, g_fail);
    return g_fail ? 1 : 0;
}

/* lumi_barcode — libzint 얇은 셰임.
 *
 * 하는 일은 셋뿐이다.
 *   1) zint 링크드리스트 출력을 평탄 배열로 옮긴다(FFI 친화)
 *   2) 좌표를 모듈 격자로 정규화한다(1 모듈 = 1.0)
 *   3) 결과 전체를 단일 블록으로 할당해 소유권을 하나로 만든다
 *
 * 인코딩 로직은 한 줄도 여기 없다 — 전부 libzint 다.
 */
#include <stdlib.h>
#include <string.h>
#include <stdio.h>

#include "zint.h"
#include "lumi_barcode.h"

/* 주의: libzint vector.c 가 scale 에 곱하는 고정 승수. 이 값으로 나눠 1 모듈 = 1.0 을 만든다.
   (`float scale = symbol->scale * 2.0f;` — third_party/backend/vector.c) */
#define LUMI_BC_UNITS_PER_MODULE 2.0f

/* 결과 블록 배치:
     [lumi_bc_result][rects][hexagons][circles][texts][text_pool]
   한 번에 malloc 하므로 lumi_bc_free 는 free 한 번이다. */

static int lumi_count_rects(const struct zint_vector *v) {
    int n = 0;
    const struct zint_vector_rect *p;
    for (p = v->rectangles; p; p = p->next) n++;
    return n;
}

static int lumi_count_hexagons(const struct zint_vector *v) {
    int n = 0;
    const struct zint_vector_hexagon *p;
    for (p = v->hexagons; p; p = p->next) n++;
    return n;
}

static int lumi_count_circles(const struct zint_vector *v) {
    int n = 0;
    const struct zint_vector_circle *p;
    for (p = v->circles; p; p = p->next) n++;
    return n;
}

static void lumi_count_strings(const struct zint_vector *v, int *count, size_t *pool_bytes) {
    int n = 0;
    size_t bytes = 0;
    const struct zint_vector_string *p;
    for (p = v->strings; p; p = p->next) {
        n++;
        bytes += (p->text ? strlen((const char *)p->text) : 0) + 1;   /* NUL 포함 */
    }
    *count = n;
    *pool_bytes = bytes;
}

/* 주의: errmsg 를 "오류 없음"으로 만든다. lumi_set_err 로 대신하면 안 된다 —
   빈 문자열은 폴백 문구에 걸려 성공한 호출에도 오류가 붙는다(실제로 그랬다). */
static void lumi_clear_err(char *errmsg, int errmsg_len) {
    if (errmsg && errmsg_len > 0) {
        errmsg[0] = '\0';
    }
}

/* 실패·경고 경로 전용. zint 가 문구를 안 준 경우에만 폴백을 쓴다.
   주의: 성공 경로에서 부르지 않는다 — 부르면 폴백이 붙어 rc=0 인데 오류 문구가 생긴다. */
static void lumi_set_err(char *errmsg, int errmsg_len, const char *src) {
    if (!errmsg || errmsg_len <= 0) {
        return;
    }
    if (!src || !*src) {
        src = "알 수 없는 오류";
    }
#if defined(_MSC_VER)
    strncpy_s(errmsg, (size_t)errmsg_len, src, _TRUNCATE);
#else
    strncpy(errmsg, src, (size_t)errmsg_len - 1);
    errmsg[errmsg_len - 1] = '\0';
#endif
}

LUMI_BC_API int __cdecl lumi_bc_encode(int symbology,
                                   const unsigned char *data, int len,
                                   const lumi_bc_options *opt,
                                   lumi_bc_result **out,
                                   char *errmsg, int errmsg_len) {
    struct zint_symbol *symbol;
    const struct zint_vector *v;
    int rc;
    int n_rect, n_hex, n_circ, n_text;
    size_t pool_bytes, total;
    unsigned char *block;
    lumi_bc_result *res;
    lumi_bc_rect *rects;
    lumi_bc_hexagon *hexes;
    lumi_bc_circle *circs;
    lumi_bc_text *texts;
    char *pool;

    if (out) {
        *out = NULL;
    }
    lumi_clear_err(errmsg, errmsg_len);

    if (!data || len < 0 || !out) {
        lumi_set_err(errmsg, errmsg_len, "잘못된 인자입니다.");
        return ZINT_ERROR_INVALID_DATA;
    }

    symbol = ZBarcode_Create();
    if (!symbol) {
        lumi_set_err(errmsg, errmsg_len, "zint 심볼을 만들지 못했습니다(메모리 부족).");
        return ZINT_ERROR_MEMORY;
    }

    symbol->symbology = symbology;
    /* 주의: scale 은 1.0 그대로 둔다. 0.5 를 넣어 모듈 단위를 얻을 수도 있으나 z_stripf
       반올림이 중간에 끼어 모듈 경계가 어긋날 수 있다 — 나누기는 우리가 한다. */
    symbol->scale = 1.0f;

    if (opt) {
        if (opt->height > 0)            symbol->height = (float)opt->height;
        if (opt->whitespace_width >= 0) symbol->whitespace_width = opt->whitespace_width;
        if (opt->whitespace_height >= 0) symbol->whitespace_height = opt->whitespace_height;
        if (opt->border_width > 0)      symbol->border_width = opt->border_width;
        if (opt->output_options)        symbol->output_options = opt->output_options;
        if (opt->input_mode)            symbol->input_mode = opt->input_mode;
        if (opt->eci)                   symbol->eci = opt->eci;
        if (opt->option_1)              symbol->option_1 = opt->option_1;
        if (opt->option_2)              symbol->option_2 = opt->option_2;
        if (opt->option_3)              symbol->option_3 = opt->option_3;
        if (opt->dot_size > 0.0f)       symbol->dot_size = opt->dot_size;
        if (opt->guard_descent >= 0.0f) symbol->guard_descent = opt->guard_descent;
        if (opt->text_gap >= 0.0f)      symbol->text_gap = opt->text_gap;
        symbol->show_hrt = opt->show_hrt ? 1 : 0;

        /* 1차 메시지 — Composite 의 선형 성분, MaxiCode 2/3 의 캐리어 메시지.
         * 주의: 길이를 넘으면 <b>잘라 넣지 않고 실패</b>시킨다. 잘린 채로 인코딩하면
         *   전혀 다른 코드가 나오는데 호출부는 성공을 받는다. */
        if (opt->primary && opt->primary[0]) {
            size_t plen = strlen(opt->primary);
            if (plen >= sizeof(symbol->primary)) {
                lumi_set_err(errmsg, errmsg_len,
                    "primary(1차 메시지)가 너무 깁니다 — 127바이트까지입니다.");
                ZBarcode_Delete(symbol);
                return ZINT_ERROR_INVALID_DATA;
            }
            memcpy(symbol->primary, opt->primary, plen + 1);
        }
    }

    rc = ZBarcode_Encode(symbol, data, len);
    if (rc >= ZINT_ERROR) {
        lumi_set_err(errmsg, errmsg_len, symbol->errtxt);
        ZBarcode_Delete(symbol);
        return rc;
    }

    /* 경고(rc 1~4)는 계속 진행한다 — 결과는 유효하다. 다만 문구는 전달한다.
       주의: 문구가 없으면 지어내지 않는다. 경고에 "알 수 없는 오류"가 붙으면 호출부가
       실패로 오해한다 — 판정은 rc 로 하고 문구는 있을 때만 준다. */
    if (rc != 0 && symbol->errtxt[0]) {
        lumi_set_err(errmsg, errmsg_len, symbol->errtxt);
    }

    if (ZBarcode_Buffer_Vector(symbol, 0) >= ZINT_ERROR || !symbol->vector) {
        lumi_set_err(errmsg, errmsg_len,
                   symbol->errtxt[0] ? symbol->errtxt : "벡터 출력을 만들지 못했습니다.");
        ZBarcode_Delete(symbol);
        return ZINT_ERROR_ENCODING_PROBLEM;
    }

    v = symbol->vector;
    n_rect = lumi_count_rects(v);
    n_hex  = lumi_count_hexagons(v);
    n_circ = lumi_count_circles(v);
    lumi_count_strings(v, &n_text, &pool_bytes);

    total = sizeof(lumi_bc_result)
          + (size_t)n_rect * sizeof(lumi_bc_rect)
          + (size_t)n_hex  * sizeof(lumi_bc_hexagon)
          + (size_t)n_circ * sizeof(lumi_bc_circle)
          + (size_t)n_text * sizeof(lumi_bc_text)
          + pool_bytes + 1;

    block = (unsigned char *)calloc(1, total);
    if (!block) {
        lumi_set_err(errmsg, errmsg_len, "결과 버퍼를 할당하지 못했습니다.");
        ZBarcode_Delete(symbol);
        return ZINT_ERROR_MEMORY;
    }

    res   = (lumi_bc_result *)block;
    rects = (lumi_bc_rect *)(block + sizeof(lumi_bc_result));
    hexes = (lumi_bc_hexagon *)(rects + n_rect);
    circs = (lumi_bc_circle *)(hexes + n_hex);
    texts = (lumi_bc_text *)(circs + n_circ);
    pool  = (char *)(texts + n_text);

    {
        const float u = LUMI_BC_UNITS_PER_MODULE;
        const struct zint_vector_rect *r;
        const struct zint_vector_hexagon *h;
        const struct zint_vector_circle *c;
        const struct zint_vector_string *s;
        int i;
        size_t off = 0;

        res->width  = v->width  / u;
        res->height = v->height / u;

        i = 0;
        for (r = v->rectangles; r; r = r->next, i++) {
            rects[i].x = r->x / u;
            rects[i].y = r->y / u;
            rects[i].w = r->width / u;
            rects[i].h = r->height / u;
        }

        i = 0;
        for (h = v->hexagons; h; h = h->next, i++) {
            hexes[i].cx = h->x / u;
            hexes[i].cy = h->y / u;
            hexes[i].diameter = h->diameter / u;
            hexes[i].rotation = h->rotation;
        }

        i = 0;
        for (c = v->circles; c; c = c->next, i++) {
            circs[i].cx = c->x / u;
            circs[i].cy = c->y / u;
            circs[i].diameter = c->diameter / u;
            circs[i].width = c->width / u;
        }

        i = 0;
        for (s = v->strings; s; s = s->next, i++) {
            const char *t = s->text ? (const char *)s->text : "";
            size_t tl = strlen(t);

            texts[i].x = s->x / u;
            texts[i].y = s->y / u;
            /* 글꼴 크기는 모듈 단위로 환산해 두면 델파이가 배율만 곱하면 된다. */
            texts[i].fsize = s->fsize / u;
            texts[i].halign = s->halign;
            texts[i].rotation = s->rotation;
            texts[i].text_offset = (int)off;

            memcpy(pool + off, t, tl);
            pool[off + tl] = '\0';
            off += tl + 1;
        }
    }

    res->rect_count    = n_rect;
    res->hexagon_count = n_hex;
    res->circle_count  = n_circ;
    res->text_count    = n_text;
    res->rects     = n_rect ? rects : NULL;
    res->hexagons  = n_hex  ? hexes : NULL;
    res->circles   = n_circ ? circs : NULL;
    res->texts     = n_text ? texts : NULL;
    res->text_pool = pool;
    res->rows      = symbol->rows;
    res->columns   = symbol->width;
    res->encoded_len = len;

    ZBarcode_Delete(symbol);
    *out = res;
    return rc;
}

LUMI_BC_API void __cdecl lumi_bc_free(lumi_bc_result *r) {
    /* 단일 블록이라 free 한 번. 내부 포인터는 전부 그 블록 안이다. */
    free(r);
}

LUMI_BC_API const char *__cdecl lumi_bc_version(void) {
    static char s_ver[32];
    if (!s_ver[0]) {
        int v = ZBarcode_Version();   /* MAJOR*10000 + MINOR*100 + RELEASE */
        sprintf(s_ver, "%d.%d.%d", v / 10000, (v / 100) % 100, v % 100);
    }
    return s_ver;
}

LUMI_BC_API int __cdecl lumi_bc_symbology_supported(int symbology) {
    return ZBarcode_ValidID(symbology) ? 1 : 0;
}

LUMI_BC_API unsigned int __cdecl lumi_bc_symbology_caps(int symbology) {
    if (!ZBarcode_ValidID(symbology)) {
        return 0u;
    }
    /* 관심 있는 비트를 한 번에 물어 그대로 돌려준다. */
    return ZBarcode_Cap(symbology,
                        ZINT_CAP_HRT | ZINT_CAP_STACKABLE | ZINT_CAP_EANUPC |
                        ZINT_CAP_COMPOSITE | ZINT_CAP_ECI | ZINT_CAP_GS1 |
                        ZINT_CAP_DOTTY | ZINT_CAP_QUIET_ZONES | ZINT_CAP_FIXED_RATIO |
                        ZINT_CAP_READER_INIT | ZINT_CAP_FULL_MULTIBYTE |
                        ZINT_CAP_MASK | ZINT_CAP_STRUCTAPP | ZINT_CAP_COMPLIANT_HEIGHT |
                        ZINT_CAP_BINDABLE);
}

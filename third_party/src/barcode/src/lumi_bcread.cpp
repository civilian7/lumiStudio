/* lumi_bcread — zxing-cpp 판독 셰임.
 *
 * 설계: LumiPDFPublisher/docs/superpowers/specs/2026-09-02-raster-barcode-design.md
 *
 * 주의: <b>인코딩 셰임(lumi_barcode.c)과 파일을 나눈 이유</b>: 그쪽은 C 이고 여기는 C++ 다.
 *   한 파일로 합치면 zint 소스까지 C++ 로 컴파일되거나 extern "C" 범벅이 된다.
 *
 * 주의: <b>이미지 코덱을 넣지 않는다.</b> 픽셀 버퍼만 받는다 — 코덱이 들어오면 32비트
 *   빌드까지 그 의존을 지고, 생성만 쓰는 앱도 부피를 문다.
 */
#include "lumi_barcode.h"

/* ZXVersion.h 는 deprecated 래퍼(Version.h 를 include)라 빌드 시 pragma message 가
   찍히지만 매크로 ZXING_VERSION_STR 은 그대로 유효하다. */
#include "ZXVersion.h"

#include "ReadBarcode.h"

/* 주의: 공개 헤더가 아니다. estimate_module_px 가 DataMatrix 판번호를 모듈 수로 되짚는
   데만 쓴다 — 아래 symbol_modules 의 주석 참조. */
#include "datamatrix/DMVersion.h"

#include <algorithm>
#include <cmath>
#include <cstddef>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <new>
#include <string>
#include <vector>

#include <windows.h>

using namespace ZXing;

namespace {

/* 주의: 결과를 <b>한 블록</b>으로 낸다 — lumi_bc_encode 와 같은 소유권 규칙이라
   lumi_bc_read_free 도 해제 한 번이다. 호출자가 조각마다 해제하지 않게 한다. */
struct ReadBlock {
    lumi_bc_read_result head;
    std::vector<lumi_bc_symbol> syms;
    std::vector<std::string>  texts;
    std::vector<std::vector<unsigned char>> blobs;
};

/* 주의: lumi_bc_read_free 가 돌려받은 head 포인터를 블록 포인터로 되돌리는 근거.
   "표준 레이아웃이라 첫 멤버가 오프셋 0" 이라고 <b>말만</b> 하면 std::vector 멤버
   때문에 근거가 성립하지 않는다 — 여기서 실제로 검사한다. */
static_assert(offsetof(ReadBlock, head) == 0, "head 는 ReadBlock 의 오프셋 0 이어야 한다");

BarcodeFormats to_formats(unsigned int mask) {
    BarcodeFormats f = BarcodeFormat::None;
    if (mask & LUMI_BC_SYM_DATAMATRIX) { f |= BarcodeFormat::DataMatrix; }
    if (mask & LUMI_BC_SYM_QRCODE)     { f |= BarcodeFormat::QRCode; }
    if (mask & LUMI_BC_SYM_AZTEC)      { f |= BarcodeFormat::Aztec; }
    if (mask & LUMI_BC_SYM_PDF417)     { f |= BarcodeFormat::PDF417; }
    if (mask & LUMI_BC_SYM_CODE128)    { f |= BarcodeFormat::Code128; }
    if (mask & LUMI_BC_SYM_CODE39)     { f |= BarcodeFormat::Code39; }
    if (mask & LUMI_BC_SYM_EAN13)      { f |= BarcodeFormat::EAN13; }
    if (mask & LUMI_BC_SYM_EAN8)       { f |= BarcodeFormat::EAN8; }
    if (mask & LUMI_BC_SYM_ITF)        { f |= BarcodeFormat::ITF; }
    if (mask & LUMI_BC_SYM_UPCA)       { f |= BarcodeFormat::UPCA; }
    if (mask & LUMI_BC_SYM_UPCE)       { f |= BarcodeFormat::UPCE; }
    if (mask & LUMI_BC_SYM_CODE93)     { f |= BarcodeFormat::Code93; }
    if (mask & LUMI_BC_SYM_CODABAR)    { f |= BarcodeFormat::Codabar; }

    /* 주의: 비어 있으면 DataMatrix 로 떨어뜨린다. 빈 집합을 그대로 넘기면 zxing 은
       "제한 없음"으로 읽어 <b>전 심볼로지를 뒤진다</b> — 알 수 없는 비트만 켜서
       부른 호출이 조용히 최악의 경로로 가는 것을 막는다. */
    if (f.empty()) {
        return BarcodeFormat::DataMatrix;
    }

    return f;
}

unsigned int from_format(BarcodeFormat f) {
    switch (f) {
        case BarcodeFormat::DataMatrix: return LUMI_BC_SYM_DATAMATRIX;
        case BarcodeFormat::QRCode:     return LUMI_BC_SYM_QRCODE;
        case BarcodeFormat::Aztec:      return LUMI_BC_SYM_AZTEC;
        case BarcodeFormat::PDF417:     return LUMI_BC_SYM_PDF417;
        case BarcodeFormat::Code128:    return LUMI_BC_SYM_CODE128;
        case BarcodeFormat::Code39:     return LUMI_BC_SYM_CODE39;
        case BarcodeFormat::EAN13:      return LUMI_BC_SYM_EAN13;
        case BarcodeFormat::EAN8:       return LUMI_BC_SYM_EAN8;
        case BarcodeFormat::ITF:        return LUMI_BC_SYM_ITF;
        case BarcodeFormat::UPCA:       return LUMI_BC_SYM_UPCA;
        case BarcodeFormat::UPCE:       return LUMI_BC_SYM_UPCE;
        case BarcodeFormat::Code93:     return LUMI_BC_SYM_CODE93;
        case BarcodeFormat::Codabar:    return LUMI_BC_SYM_CODABAR;
        default:                        return 0u;
    }
}

/* 심볼의 모듈 격자 크기. 알아내지 못하면 false.
 *
 * 주의: zxing 의 공개 API 는 모듈 격자를 내주지 않는다 — Barcode::symbol() 은
 *   ZXING_EXPERIMENTAL_API 전용이고, 그 매크로를 켜면 Barcode.h 가 zint writer
 *   (벤더 사본에서 <b>깨진 플레이스홀더</b>인 core/src/libzint)를 끌어온다.
 *   그래서 공개 접근자 version() 이 주는 <b>판번호</b>를 벤더의 표로 되짚는다.
 *   표를 베껴 오지 않고 벤더 함수를 부르므로, 업스트림이 표를 바꾸면 값이 조용히
 *   틀어지는 대신 컴파일이 먼저 깨진다.
 *
 * 주의: 실패한 심볼(ok=0)은 <b>대개</b> false 다 — 검출·오류정정 단계에서 실패하면
 *   DMDecoder 의 오류 경로가 setVersionNumber 앞에서 나가기 때문이다. 다만
 *   비트스트림 파서까지 간 뒤 실패한 경우에는 판번호가 실려 true 가 된다
 *   (DMDecoder.cpp:439·QRDecoder.cpp:316 이 setError 와 setVersionNumber 를 함께
 *   붙인다). 그러므로 "module_px 가 0 이다"를 실패 판별에 쓸 수 없다. */
bool symbol_modules(const Barcode& b, int& rows, int& cols) {
    const std::string ver = b.version();
    if (ver.empty()) {
        return false;
    }

    const int n = std::atoi(ver.c_str());
    if (n <= 0) {
        return false;
    }

    if (b.format() == BarcodeFormat::DataMatrix) {
        /* 판번호 → 치수는 역인덱스가 없어 정방향 조회를 훑는다. 표가 48줄이고
           심볼당 한 번이라 비용은 무시할 수준이다. */
        for (int h = 8; h <= 144; h += 2) {
            for (int w = 8; w <= 144; w += 2) {
                const DataMatrix::Version* v = DataMatrix::VersionForDimensions(h, w);
                if (v && v->versionNumber == n) {
                    rows = v->symbolHeight;
                    cols = v->symbolWidth;
                    return true;
                }
            }
        }

        return false;
    }

    if (b.format() == BarcodeFormat::QRCode) {
        if (n > 40) {
            return false;
        }

        rows = cols = 4 * n + 17;
        return true;
    }

    return false;
}

double edge_len(PointI a, PointI b) {
    return std::hypot(double(b.x - a.x), double(b.y - a.y));
}

/* 주의: 모듈 픽셀 수를 <b>심볼 자체에서</b> 잰다 — 이미지의 dpi 를 모르기 때문이다.
   추정할 수 없으면 0 을 돌려주고, 호출자는 그때만 가정을 드러내 말한다. */
float estimate_module_px(const Barcode& b) {
    int rows = 0;
    int cols = 0;
    if (!symbol_modules(b, rows, cols) || rows <= 0 || cols <= 0) {
        return 0.0f;
    }

    /* 주의: 코너 간격에 <b>보정을 더하지 않는다</b>. 처음에 +1 을 더했다가 되돌렸다 —
       zxing 의 코너 규약이 <b>검출 경로마다 다르기</b> 때문이다:
         · DetectPure(합성·순수 이미지)  : 포함형. 간격이 n*px - 1 이라 1/n 만큼 과소.
         · DetectNew / DetectOld(사진·스캔): 배타형. 간격이 이미 n*px 라 보정하면 과대.
       (`DMDetector.cpp:952` 의 `right = left + width - 1` 대 `:841`·`:197` 의
        `Rectangle(dim, dim, 0)` / `Rectangle(w, h, 0.5)` — 뒤 둘은 격자 0·n 을
        심볼 <b>바깥 경계</b>로 사상한다.)
       주의: 보정을 넣으면 <b>실제 사진에서만</b> 1.95px 짜리가 2.01 로 보고돼 「2.0 이상」
         판정을 통과한다 — 고치려던 한계선이 반대 방향으로 어긋난다. 그리고 스모크는
         합성 이미지라 DetectPure 만 타므로 그 회귀를 <b>영원히 못 잡는다</b>.
       주의: 과소평가를 택한 이유: 한계선 경고에서 아슬아슬한 것을 "작다"고 하면 사용자가
         다시 찍는다. "충분하다"고 하면 헛걸음시킨다. */
    const Position& p = b.position();
    const double horiz = (edge_len(p.topLeft(), p.topRight())
                          + edge_len(p.bottomLeft(), p.bottomRight())) / 2.0;
    const double vert  = (edge_len(p.topLeft(), p.bottomLeft())
                          + edge_len(p.topRight(), p.bottomRight())) / 2.0;
    if (horiz <= 0.0 || vert <= 0.0) {
        return 0.0f;
    }

    return float((horiz / cols + vert / rows) / 2.0);
}

void set_err(char* errmsg, int len, const char* src) {
    if (!errmsg || len <= 0) {
        return;
    }

    if (!src || !*src) {
        src = "알 수 없는 오류";
    }

    strncpy_s(errmsg, size_t(len), src, _TRUNCATE);
}

bool is_ascii(const ByteArray& bytes) {
    return std::all_of(bytes.begin(), bytes.end(), [](uint8_t c) { return c < 0x80; });
}

/* code page 의 글로 어김없이 읽히면 UTF-8 로. */
bool strict_text(const ByteArray& bytes, UINT page, std::string& text) {
    const char* from = reinterpret_cast<const char*>(bytes.data());
    const int wide = MultiByteToWideChar(page, MB_ERR_INVALID_CHARS, from, int(bytes.size()), nullptr, 0);
    if (wide <= 0) {
        return false;
    }

    std::wstring letters(size_t(wide), L'\0');
    MultiByteToWideChar(page, MB_ERR_INVALID_CHARS, from, int(bytes.size()), letters.data(), wide);
    const int narrow = WideCharToMultiByte(CP_UTF8, 0, letters.data(), wide, nullptr, 0, nullptr, nullptr);
    text.assign(size_t(narrow), '\0');
    WideCharToMultiByte(CP_UTF8, 0, letters.data(), wide, text.data(), narrow, nullptr, nullptr);
    return true;
}

/* 완성형 한글(B0A1..C8FE) 이나, 1252 에서는 글자가 아닌 자리에서 시작하는 확장 완성형 */
bool has_hangul(const ByteArray& bytes) {
    for (size_t i = 0; i + 1 < bytes.size(); i++) {
        const int lead = bytes[i];
        const int trail = bytes[i + 1];
        if (lead < 0x80) {
            continue;
        }

        if ((lead >= 0xB0 && lead <= 0xC8 && trail >= 0xA1) || (lead <= 0xA0 && trail >= 0x41)) {
            return true;
        }

        i++;
    }

    return false;
}

/* LUMI_BC_READ_KOREAN 의 글. 옵션의 문자 집합을 EUC-KR 로 두고 읽었으므로 b.text() 는 밝히지 않은
   조각만 EUC-KR 로 푼 것이다(한자 모드의 조각은 일본어 그대로). 엔진의 EUC-KR 표에는 확장 완성형
   ("뷁", "햏")이 없어 U+FFFD 가 나오면 윈도우의 CP949 로 다시 푼다. */
std::string korean_text(const Barcode& b) {
    std::string text = b.text();
    const ByteArray& bytes = b.bytes();
    if (b.hasECI() || is_ascii(bytes)) {
        return text;
    }

    std::string other;
    if (strict_text(bytes, CP_UTF8, other)) {
        return other;
    }

    if (text.empty() || text.find("\xEF\xBF\xBD") != std::string::npos) {
        if (strict_text(bytes, 949, other) || strict_text(bytes, 1252, other)) {
            return other;
        }
    }

    /* 한글이 한 자도 없는 EUC-KR 은 대개 서유럽 글이다("Grüße" 의 üß 는 한자 廻 와 바이트가 같다).
       엔진의 글이 바이트 전체의 CP949 와 같을 때만: 다르면 한자 모드의 조각이 있다. */
    if (!has_hangul(bytes) && strict_text(bytes, 949, other) && other == text && strict_text(bytes, 1252, other)) {
        return other;
    }

    return text;
}

struct Found {
    Barcode code;
    double x[4];
    double y[4];
    double angle;
};

void add_found(std::vector<Found>& all, const Barcode& b) {
    const Position& p = b.position();
    Found f{ b, { double(p.topLeft().x), double(p.topRight().x), double(p.bottomRight().x), double(p.bottomLeft().x) },
             { double(p.topLeft().y), double(p.topRight().y), double(p.bottomRight().y), double(p.bottomLeft().y) },
             double(b.orientation()) };
    all.push_back(std::move(f));
}

/* 시계 방향으로 degrees 만큼 기운 것이 바로 서도록 돌린 그림. 빈 자리는 희다. */
struct Turned {
    std::vector<unsigned char> pixels;
    int width = 0;
    int height = 0;
    double cos_a = 1.0;
    double sin_a = 0.0;
    double from_cx = 0.0, from_cy = 0.0, to_cx = 0.0, to_cy = 0.0;

    void back(double& x, double& y) const {
        const double dx = x - to_cx;
        const double dy = y - to_cy;
        x = from_cx + dx * cos_a - dy * sin_a;
        y = from_cy + dx * sin_a + dy * cos_a;
    }
};

Turned turn(const unsigned char* gray, int width, int height, int stride, double degrees) {
    Turned t;
    const double angle = degrees * 3.14159265358979323846 / 180.0;
    t.cos_a = std::cos(angle);
    t.sin_a = std::sin(angle);
    t.width = int(std::ceil(width * std::fabs(t.cos_a) + height * std::fabs(t.sin_a)));
    t.height = int(std::ceil(width * std::fabs(t.sin_a) + height * std::fabs(t.cos_a)));
    t.from_cx = (width - 1) / 2.0;
    t.from_cy = (height - 1) / 2.0;
    t.to_cx = (t.width - 1) / 2.0;
    t.to_cy = (t.height - 1) / 2.0;
    t.pixels.assign(size_t(t.width) * size_t(t.height), 255);

    /* 16.16 고정 소수: 점마다 네 이웃을 섞는다 */
    const long long step_x = std::llround(t.cos_a * 65536.0);
    const long long step_y = std::llround(t.sin_a * 65536.0);
    for (int row = 0; row < t.height; row++) {
        double start_x = 0.0;
        double start_y = double(row);
        t.back(start_x, start_y);
        long long at_x = std::llround(start_x * 65536.0);
        long long at_y = std::llround(start_y * 65536.0);
        unsigned char* to = t.pixels.data() + size_t(row) * size_t(t.width);
        for (int col = 0; col < t.width; col++, at_x += step_x, at_y += step_y) {
            const long long x = at_x >> 16;
            const long long y = at_y >> 16;
            if (x < 0 || y < 0 || x >= width - 1 || y >= height - 1) {
                continue;
            }

            const int fx = int((at_x >> 8) & 255);
            const int fy = int((at_y >> 8) & 255);
            const unsigned char* from = gray + size_t(y) * size_t(stride) + size_t(x);
            const int top = from[0] * (256 - fx) + from[1] * fx;
            const int bottom = from[stride] * (256 - fx) + from[stride + 1] * fx;
            to[col] = (unsigned char)((top * (256 - fy) + bottom * fy + 32768) >> 16);
        }
    }

    return t;
}

/* 두 각도에서 같은 것을 읽었는가: 같은 글이 거의 같은 자리에 있다. */
bool already_there(const std::vector<Found>& all, const Found& f) {
    for (const Found& other : all) {
        if (other.code.format() != f.code.format() || other.code.bytes() != f.code.bytes()) {
            continue;
        }

        double dx = 0.0, dy = 0.0;
        for (int i = 0; i < 4; i++) {
            dx += (other.x[i] - f.x[i]) / 4.0;
            dy += (other.y[i] - f.y[i]) / 4.0;
        }

        if (std::hypot(dx, dy) < std::hypot(f.x[2] - f.x[0], f.y[2] - f.y[0]) / 2.0) {
            return true;
        }
    }

    return false;
}

/* 기운 막대 코드. PDF417 도 층층이 쌓인 막대라 함께 본다. DataMatrix 는 대개 어느 각도에서나 읽히지만
   75~85도 근처에서 놓치는 것이 있어 함께 본다. */
void find_tilted(std::vector<Found>& all, const unsigned char* gray, int width, int height, int stride,
                 ReaderOptions opts, bool several) {
    const BarcodeFormats bars = opts.formats() & (BarcodeFormat::LinearCodes | BarcodeFormat::PDF417 | BarcodeFormat::DataMatrix);
    if (bars.empty() || width < 2 || height < 2) {
        return;
    }

    opts.setFormats(bars);
    opts.setReturnErrors(false);
    for (const double degrees : { 30.0, 60.0 }) {
        const Turned t = turn(gray, width, height, stride, degrees);
        const ImageView view(t.pixels.data(), t.width, t.height, ImageFormat::Lum, t.width);
        for (const Barcode& b : ReadBarcodes(view, opts)) {
            std::vector<Found> one;
            add_found(one, b);
            Found& f = one.front();
            for (int i = 0; i < 4; i++) {
                t.back(f.x[i], f.y[i]);
            }

            f.angle += degrees;
            if (f.angle > 180.0) {
                f.angle -= 360.0;
            }

            if (!already_there(all, f)) {
                all.push_back(std::move(f));
            }
        }

        if (!several && !all.empty()) {
            return;
        }
    }
}

} // namespace

extern "C" LUMI_BC_API unsigned int __cdecl lumi_bc_read_formats(void) {
    return LUMI_BC_SYM_DATAMATRIX | LUMI_BC_SYM_QRCODE | LUMI_BC_SYM_AZTEC | LUMI_BC_SYM_PDF417
        | LUMI_BC_SYM_CODE128 | LUMI_BC_SYM_CODE39 | LUMI_BC_SYM_EAN13 | LUMI_BC_SYM_EAN8
        | LUMI_BC_SYM_ITF | LUMI_BC_SYM_UPCA | LUMI_BC_SYM_UPCE | LUMI_BC_SYM_CODE93 | LUMI_BC_SYM_CODABAR;
}

extern "C" LUMI_BC_API const char* __cdecl lumi_bc_reader_version(void) {
    return ZXING_VERSION_STR;
}

extern "C" LUMI_BC_API unsigned int __cdecl lumi_bc_symbol_size(void) {
    /* 주의: 소스에 박은 숫자를 되돌려주지 않는다 — 컴파일러가 이 빌드에서 실제로 쓰는
       크기를 묻는다. 그래야 호출자의 대조가 뜻을 갖는다(lumi_barcode.h 주석). */
    return (unsigned int)sizeof(lumi_bc_symbol);
}

extern "C" LUMI_BC_API int __cdecl lumi_bc_read(const unsigned char* gray,
                                            int width, int height, int stride,
                                            unsigned int symbologies,
                                            unsigned int flags,
                                            lumi_bc_read_result** out,
                                            char* errmsg, int errmsg_len) {
    if (errmsg && errmsg_len > 0) {
        errmsg[0] = '\0';
    }

    if (!gray || !out || width <= 0 || height <= 0) {
        set_err(errmsg, errmsg_len, "잘못된 인자입니다.");
        return -1;
    }

    if (stride <= 0) {
        stride = width;
    }

    if (stride < width) {
        set_err(errmsg, errmsg_len, "스트라이드가 폭보다 작습니다.");
        return -1;
    }

    *out = nullptr;

    /* 주의: 예외가 FFI 경계를 넘으면 <b>호출자가 죽는다</b>. 러스트도 델파이도
       C++ 예외를 풀 수 없다. 전부 여기서 잡아 오류 코드로 바꾼다.
       ImageView 생성자부터 던진다(널 포인터·0 크기) — 위 검사와 겹쳐 보이지만
       그쪽은 우리 계약이고 이쪽은 벤더 계약이라 둘 다 있어야 한다. */
    try {
        ReaderOptions opts;
        opts.setFormats(to_formats(symbologies));
        const bool hard = (flags & LUMI_BC_READ_TRY_HARDER) != 0;
        opts.setTryHarder(hard);
        opts.setTryRotate(hard);
        opts.setTryInvert(hard);
        opts.setReturnErrors((flags & LUMI_BC_READ_RETURN_ERRORS) != 0);
        const bool several = (flags & LUMI_BC_READ_MULTI) != 0;
        const unsigned int most = (flags >> LUMI_BC_READ_MAX_SHIFT) & 0xFFu;
        opts.setMaxNumberOfSymbols(uint8_t(!several ? 1u : most != 0 ? most : 8u));
        const bool korean = (flags & LUMI_BC_READ_KOREAN) != 0;
        if (korean) {
            opts.setCharacterSet(CharacterSet::EUC_KR);
        }

        const ImageView view(gray, width, height, ImageFormat::Lum, stride);
        std::vector<Found> found;
        bool any = false;
        for (const Barcode& b : ReadBarcodes(view, opts)) {
            add_found(found, b);
            any = any || b.isValid();
        }

        if (!any && (flags & LUMI_BC_READ_TRY_TILT) != 0) {
            std::vector<Found> tilted;
            find_tilted(tilted, gray, width, height, stride, opts, several);
            /* 읽힌 것이 앞에 온다 */
            found.insert(found.begin(), tilted.begin(), tilted.end());
        }

        /* 주의: unique_ptr 로 잡는다. 아래 emplace_back·b.text() 가 bad_alloc 을 던지면
           raw new 로 잡은 블록과 그 안의 벡터 버퍼가 통째로 샌다 — 큰 스캔본을
           반복 판독하는 일괄 처리에서 누적된다. 성공 직전에 release 한다. */
        std::unique_ptr<ReadBlock> blk(new ReadBlock());

        /* 주의: reserve 가 <b>먼저</b>다. 아래에서 blobs.back().data() 와
           texts.back().c_str() 을 심볼 구조체에 박아 두는데, push_back 으로 벡터가
           커지면 그 포인터가 <b>전부 무효가 된다</b>. 문자열은 SSO 라 벡터 원소
           안에 글자가 들어 있어 더 확실히 깨진다. 심볼이 하나뿐이면 드러나지도
           않으므로 눈으로는 못 잡는다. */
        blk->syms.reserve(found.size());
        blk->texts.reserve(found.size());
        blk->blobs.reserve(found.size());

        for (const Found& f : found) {
            const Barcode& b = f.code;
            const bool valid = b.isValid();

            /* ok=0 인 심볼의 바이트는 내보내지 않는다 — 오류 정정에 실패한
               조각이라 호출자가 그것을 믿으면 <b>가짜 UUID</b>가 된다.
               위치(x/y/w/h)는 그대로 채워 진단에 쓰게 둔다. */
            if (valid) {
                const ByteArray& bs = b.bytes();
                blk->blobs.emplace_back(bs.begin(), bs.end());
                blk->texts.emplace_back(korean ? korean_text(b) : b.text());
            } else {
                blk->blobs.emplace_back();
                blk->texts.emplace_back();
            }

            int xs[4];
            int ys[4];
            for (int i = 0; i < 4; i++) {
                xs[i] = int(std::lround(f.x[i]));
                ys[i] = int(std::lround(f.y[i]));
            }

            int x0 = xs[0], x1 = xs[0], y0 = ys[0], y1 = ys[0];
            for (int i = 1; i < 4; i++) {
                x0 = xs[i] < x0 ? xs[i] : x0;
                x1 = xs[i] > x1 ? xs[i] : x1;
                y0 = ys[i] < y0 ? ys[i] : y0;
                y1 = ys[i] > y1 ? ys[i] : y1;
            }

            lumi_bc_symbol s{};
            s.ok         = valid ? 1 : 0;
            s.symbology  = from_format(b.format());
            s.bytes      = blk->blobs.back().empty() ? nullptr : blk->blobs.back().data();
            s.bytes_len  = int(blk->blobs.back().size());
            s.text       = blk->texts.back().c_str();
            /* 코너 차이 그대로다 — estimate_module_px 와 같은 이유로 보정하지 않는다. */
            s.x = x0; s.y = y0; s.w = x1 - x0; s.h = y1 - y0;

            /* 주의: 네 코너를 그대로 내보낸다. 축정렬 상자(w/h)로는 기울어진 심볼의
               변 길이를 잴 수 없어(45° 에서 √2 배 과대) 호출자가 더 잘할 방법이
               없었다 — 하필 그것이 ok=0 진단이 필요한 상황이다. */
            for (int i = 0; i < 4; i++) {
                s.corner_x[i] = xs[i];
                s.corner_y[i] = ys[i];
            }

            /* 주의: Barcode::orientation() 은 <b>도</b>다. Position::orientation() 은
               라디안이라 그대로 쓰면 각도가 57배 작게 나온다. 부호는
               <b>양수가 시계 방향</b>이다 — 이미지 y 축이 아래로 증가하는데
               atan2(dy, dx) 를 그대로 쓰기 때문이다. */
            s.angle      = float(f.angle);
            s.module_px  = estimate_module_px(b);
            blk->syms.push_back(s);
        }

        blk->head.count   = int(blk->syms.size());
        blk->head.symbols = blk->syms.empty() ? nullptr : blk->syms.data();
        *out = &blk.release()->head;
        return 0;
    } catch (const std::exception& e) {
        set_err(errmsg, errmsg_len, e.what());
        return -2;
    } catch (...) {
        set_err(errmsg, errmsg_len, "판독 중 알 수 없는 오류가 났습니다.");
        return -2;
    }
}

extern "C" LUMI_BC_API void __cdecl lumi_bc_read_free(lumi_bc_read_result* r) {
    if (!r) {
        return;
    }

    /* head 가 오프셋 0 이라 그 주소가 곧 블록 주소다 — 위 static_assert 가 검사한다. */
    delete reinterpret_cast<ReadBlock*>(r);
}

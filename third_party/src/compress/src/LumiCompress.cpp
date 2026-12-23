/*
 * LumiCompress.cpp - 통일 압축 코덱 디스패치 (sc_compress.dll)
 *   코덱별 LUMI_HAVE_* 매크로(CMake 옵션)로 컴파일 포함 제어.
 */

#include "LumiCompress.h"
#include <string.h>
#include <thread>

/* threads 인자 해석: 1=단일, 0=자동(하드웨어 코어수), N=N. */
static int ResolveThreads(int threads) {
    if (threads >= 1) return threads;
    if (threads == 0) {
        unsigned hc = std::thread::hardware_concurrency();
        return (hc >= 1) ? (int)hc : 1;
    }
    return 1;
}

#ifdef LUMI_HAVE_ZSTD
  #include <zstd.h>
#endif
#ifdef LUMI_HAVE_BROTLI
  #include <brotli/encode.h>
  #include <brotli/decode.h>
#endif
#ifdef LUMI_HAVE_LZ4
  #include <lz4.h>
  #include <lz4hc.h>
#endif
#ifdef LUMI_HAVE_LZMA
  #include <lzma.h>
#endif
#ifdef LUMI_HAVE_ZLIB
  #include <zlib.h>   /* zlib-ng (ZLIB_COMPAT) */

static int ZlibWindowBits(int algo) {
    switch (algo) {
        case LUMI_ALGO_GZIP:    return 31;   /* gzip 컨테이너 */
        case LUMI_ALGO_DEFLATE: return -15;  /* raw deflate */
        default:              return 15;   /* zlib 컨테이너 */
    }
}

/* zlib/gzip/deflate 압축(스트림 API, windowBits 로 포맷 선택). 로컬 z_stream — thread-safe. */
static int ZlibCompressBuf(int algo, int level,
    const uint8_t* src, uLong srcLen, uint8_t* dst, uLong dstCap) {
    z_stream s;
    memset(&s, 0, sizeof(s));
    int lv = (level > 0) ? level : Z_DEFAULT_COMPRESSION;
    if (deflateInit2(&s, lv, Z_DEFLATED, ZlibWindowBits(algo), 8, Z_DEFAULT_STRATEGY) != Z_OK)
        return -1;
    s.next_in = (Bytef*)src; s.avail_in = srcLen;
    s.next_out = dst;        s.avail_out = dstCap;
    int r = deflate(&s, Z_FINISH);
    int out = (r == Z_STREAM_END) ? (int)(dstCap - s.avail_out) : -1;
    deflateEnd(&s);
    return out;
}

static int ZlibDecompressBuf(int algo,
    const uint8_t* src, uLong srcLen, uint8_t* dst, uLong dstCap) {
    z_stream s;
    memset(&s, 0, sizeof(s));
    if (inflateInit2(&s, ZlibWindowBits(algo)) != Z_OK)
        return -1;
    s.next_in = (Bytef*)src; s.avail_in = srcLen;
    s.next_out = dst;        s.avail_out = dstCap;
    int r = inflate(&s, Z_FINISH);
    int out;
    if (r == Z_STREAM_END)
        out = (int)(dstCap - s.avail_out);
    else if (s.avail_out == 0)   /* 출력버퍼 가득 → 더 필요 */
        out = -3;
    else
        out = -1;
    inflateEnd(&s);
    return out;
}
#endif

#define LUMI_COMPRESS_VERSION 10001   /* 1.00.01 (multicore) */

#ifdef LUMI_HAVE_LZMA
/* xz 멀티스레드 버퍼 인코딩(스트림 API). 로컬 stream — thread-safe. 실패 시 <0. */
static int LzmaEncodeMt(uint32_t preset, int threads,
    const uint8_t* src, size_t srcLen, uint8_t* dst, size_t dstCap) {
    lzma_stream strm = LZMA_STREAM_INIT;
    lzma_mt mt;
    memset(&mt, 0, sizeof(mt));
    mt.flags      = 0;
    mt.threads    = (uint32_t)threads;
    mt.block_size = 0;        /* 자동 */
    mt.timeout    = 0;
    mt.preset     = preset;
    mt.filters    = NULL;
    mt.check      = LZMA_CHECK_CRC32;

    if (lzma_stream_encoder_mt(&strm, &mt) != LZMA_OK)
        return -1;

    strm.next_in   = src;  strm.avail_in  = srcLen;
    strm.next_out  = dst;  strm.avail_out = dstCap;
    lzma_ret r = lzma_code(&strm, LZMA_FINISH);
    int out = (r == LZMA_STREAM_END) ? (int)(dstCap - strm.avail_out) : -1;
    lzma_end(&strm);
    return out;
}
#endif

extern "C" {

int __stdcall LumiCompressHasAlgo(int algo) {
    switch (algo) {
#ifdef LUMI_HAVE_ZSTD
        case LUMI_ALGO_ZSTD:   return 1;
#endif
#ifdef LUMI_HAVE_BROTLI
        case LUMI_ALGO_BROTLI: return 1;
#endif
#ifdef LUMI_HAVE_LZ4
        case LUMI_ALGO_LZ4:    return 1;
#endif
#ifdef LUMI_HAVE_LZMA
        case LUMI_ALGO_LZMA:   return 1;
#endif
#ifdef LUMI_HAVE_ZLIB
        case LUMI_ALGO_DEFLATE:
        case LUMI_ALGO_ZLIB:
        case LUMI_ALGO_GZIP:   return 1;
#endif
        default: return 0;
    }
}

int __stdcall LumiCompressVersion(void) {
    return LUMI_COMPRESS_VERSION;
}

long long __stdcall LumiCodecOutSize(int algo, const void* src, int srcLen) {
    if (!src || srcLen <= 0) return -1;
#ifdef LUMI_HAVE_ZSTD
    if (algo == LUMI_ALGO_ZSTD) {
        unsigned long long s = ZSTD_getFrameContentSize(src, (size_t)srcLen);
        if (s == ZSTD_CONTENTSIZE_UNKNOWN || s == ZSTD_CONTENTSIZE_ERROR) return -1;
        return (long long)s;
    }
#endif
    return -1;   /* 기타 코덱: 미상 → 호출측 grow-retry */
}

int __stdcall LumiCompressBound(int algo, int srcLen) {
    if (srcLen < 0) return 0;
    switch (algo) {
#ifdef LUMI_HAVE_ZSTD
        case LUMI_ALGO_ZSTD:   return (int)ZSTD_compressBound((size_t)srcLen);
#endif
#ifdef LUMI_HAVE_BROTLI
        case LUMI_ALGO_BROTLI: return (int)BrotliEncoderMaxCompressedSize((size_t)srcLen);
#endif
#ifdef LUMI_HAVE_LZ4
        case LUMI_ALGO_LZ4:    return LZ4_compressBound(srcLen);
#endif
#ifdef LUMI_HAVE_LZMA
        case LUMI_ALGO_LZMA:   return (int)lzma_stream_buffer_bound((size_t)srcLen);
#endif
#ifdef LUMI_HAVE_ZLIB
        case LUMI_ALGO_DEFLATE:
        case LUMI_ALGO_ZLIB:
        case LUMI_ALGO_GZIP:   return (int)compressBound((uLong)srcLen) + 64;  /* gzip 헤더 여유 */
#endif
        default: return 0;
    }
}

int __stdcall LumiCompress(int algo, int level, int threads,
    const void* src, int srcLen, void* dst, int dstCap) {
    if (!src || !dst || srcLen < 0 || dstCap <= 0) return -1;

    int nthreads = ResolveThreads(threads);

    switch (algo) {
#ifdef LUMI_HAVE_ZSTD
        case LUMI_ALGO_ZSTD: {
            int lv = (level > 0) ? level : ZSTD_defaultCLevel();
            if (nthreads <= 1) {
                size_t r = ZSTD_compress(dst, (size_t)dstCap, src, (size_t)srcLen, lv);
                return ZSTD_isError(r) ? -1 : (int)r;
            }
            /* 멀티코어: 호출마다 로컬 CCtx(공유 없음 → thread-safe). */
            ZSTD_CCtx* cctx = ZSTD_createCCtx();
            if (!cctx) return -1;
            ZSTD_CCtx_setParameter(cctx, ZSTD_c_compressionLevel, lv);
            ZSTD_CCtx_setParameter(cctx, ZSTD_c_nbWorkers, nthreads);
            size_t r = ZSTD_compress2(cctx, dst, (size_t)dstCap, src, (size_t)srcLen);
            ZSTD_freeCCtx(cctx);
            return ZSTD_isError(r) ? -1 : (int)r;
        }
#endif
#ifdef LUMI_HAVE_BROTLI
        case LUMI_ALGO_BROTLI: {
            /* 기본 q5 — BROTLI_DEFAULT_QUALITY(11)는 너무 느림(실용 불가). */
            int q = (level > 0) ? level : 5;
            if (q > BROTLI_MAX_QUALITY) q = BROTLI_MAX_QUALITY;
            size_t outLen = (size_t)dstCap;
            BROTLI_BOOL ok = BrotliEncoderCompress(q, BROTLI_DEFAULT_WINDOW,
                BROTLI_MODE_GENERIC, (size_t)srcLen, (const uint8_t*)src,
                &outLen, (uint8_t*)dst);
            return ok ? (int)outLen : -1;   /* 내장 MT 없음 — threads 무시 */
        }
#endif
#ifdef LUMI_HAVE_LZ4
        case LUMI_ALGO_LZ4: {
            int r;
            if (level > 0)
                r = LZ4_compress_HC((const char*)src, (char*)dst, srcLen, dstCap, level);
            else
                r = LZ4_compress_default((const char*)src, (char*)dst, srcLen, dstCap);
            return (r > 0) ? r : -1;        /* 내장 MT 없음 — threads 무시 */
        }
#endif
#ifdef LUMI_HAVE_LZMA
        case LUMI_ALGO_LZMA: {
            uint32_t preset = (level > 0) ? (uint32_t)level : 6u;
            if (nthreads > 1) {
                int r = LzmaEncodeMt(preset, nthreads,
                    (const uint8_t*)src, (size_t)srcLen, (uint8_t*)dst, (size_t)dstCap);
                if (r >= 0) return r;       /* MT 실패 시 단일로 폴백 */
            }
            size_t outPos = 0;
            lzma_ret r = lzma_easy_buffer_encode(preset, LZMA_CHECK_CRC32, NULL,
                (const uint8_t*)src, (size_t)srcLen,
                (uint8_t*)dst, &outPos, (size_t)dstCap);
            return (r == LZMA_OK) ? (int)outPos : -1;
        }
#endif
#ifdef LUMI_HAVE_ZLIB
        case LUMI_ALGO_DEFLATE:
        case LUMI_ALGO_ZLIB:
        case LUMI_ALGO_GZIP:   /* threads 무시(zlib 단일스레드) */
            return ZlibCompressBuf(algo, level, (const uint8_t*)src, (uLong)srcLen,
                (uint8_t*)dst, (uLong)dstCap);
#endif
        default: return -1;
    }
}

int __stdcall LumiDecompress(int algo,
    const void* src, int srcLen, void* dst, int dstCap) {
    if (!src || !dst || srcLen < 0 || dstCap <= 0) return -1;

    switch (algo) {
#ifdef LUMI_HAVE_ZSTD
        case LUMI_ALGO_ZSTD: {
            size_t r = ZSTD_decompress(dst, (size_t)dstCap, src, (size_t)srcLen);
            return ZSTD_isError(r) ? -1 : (int)r;
        }
#endif
#ifdef LUMI_HAVE_BROTLI
        case LUMI_ALGO_BROTLI: {
            /* 일회성 BrotliDecoderDecompress 는 출력 부족도 ERROR 로 반환하므로
               호출측 grow-retry 가 동작하지 못함. 스트리밍 API 로 NEEDS_MORE_OUTPUT
               을 분리해 -3 으로 매핑. */
            BrotliDecoderState* st = BrotliDecoderCreateInstance(NULL, NULL, NULL);
            if (!st) return -1;
            size_t availIn = (size_t)srcLen;
            const uint8_t* nextIn = (const uint8_t*)src;
            size_t availOut = (size_t)dstCap;
            uint8_t* nextOut = (uint8_t*)dst;
            size_t totalOut = 0;
            BrotliDecoderResult res = BrotliDecoderDecompressStream(
                st, &availIn, &nextIn, &availOut, &nextOut, &totalOut);
            BrotliDecoderDestroyInstance(st);
            if (res == BROTLI_DECODER_RESULT_SUCCESS) return (int)totalOut;
            if (res == BROTLI_DECODER_RESULT_NEEDS_MORE_OUTPUT) return -3;
            return -1;
        }
#endif
#ifdef LUMI_HAVE_LZ4
        case LUMI_ALGO_LZ4: {
            int r = LZ4_decompress_safe((const char*)src, (char*)dst, srcLen, dstCap);
            if (r >= 0) return r;
            /* LZ4 는 출력버퍼 부족과 손상을 구분하지 못함 → 호출측 grow-retry 에 맡김(-3).
               grow-retry 는 상한(LCeil)에서 멈추므로 손상 입력은 결국 거부됨. */
            return -3;
        }
#endif
#ifdef LUMI_HAVE_LZMA
        case LUMI_ALGO_LZMA: {
            uint64_t memlimit = UINT64_MAX;
            size_t inPos = 0, outPos = 0;
            lzma_ret r = lzma_stream_buffer_decode(&memlimit, 0, NULL,
                (const uint8_t*)src, &inPos, (size_t)srcLen,
                (uint8_t*)dst, &outPos, (size_t)dstCap);
            if (r == LZMA_OK) return (int)outPos;
            return (r == LZMA_BUF_ERROR) ? -3 : -1;   /* -3=출력버퍼 부족 */
        }
#endif
#ifdef LUMI_HAVE_ZLIB
        case LUMI_ALGO_DEFLATE:
        case LUMI_ALGO_ZLIB:
        case LUMI_ALGO_GZIP:
            return ZlibDecompressBuf(algo, (const uint8_t*)src, (uLong)srcLen,
                (uint8_t*)dst, (uLong)dstCap);
#endif
        default: return -1;
    }
}

} /* extern "C" */

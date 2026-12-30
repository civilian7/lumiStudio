/* LumiStream.cpp - the codecs in steps, for System.Compress.Codec: what packs large data in blocks on every core keeps a
 * context for each thread and gives it one block after another, with the data before the block as its dictionary. The
 * whole-buffer functions are in LumiCompress.cpp. A context belongs to one thread at a time.
 *
 * From lumiZip's lumiarc.dll. Exported by LumiCompress.def. */
#include <lzma.h>
#include <new>
#include <stdint.h>
#include <zlib.h>
#include <zstd.h>

#define LUMI_API extern "C"

/* zlib-ng: raw deflate, and the streams are the caller's (zlib 1.3 layout) */
LUMI_API int32_t __stdcall LumiInflateInit(z_stream *s) { return inflateInit2(s, -15); }
LUMI_API int32_t __stdcall LumiInflate(z_stream *s, int32_t flush) { return inflate(s, flush); }
LUMI_API int32_t __stdcall LumiInflateReset(z_stream *s) { return inflateReset(s); }
LUMI_API int32_t __stdcall LumiInflateEnd(z_stream *s) { return inflateEnd(s); }
LUMI_API int32_t __stdcall LumiDeflateInit(z_stream *s, int32_t level) {
    return deflateInit2(s, level, Z_DEFLATED, -15, 9, Z_DEFAULT_STRATEGY);
}
LUMI_API int32_t __stdcall LumiDeflateReset(z_stream *s) { return deflateReset(s); }
LUMI_API int32_t __stdcall LumiDeflateDictionary(z_stream *s, const uint8_t *data, uint32_t size) {
    return deflateSetDictionary(s, data, size);
}
LUMI_API int64_t __stdcall LumiDeflateBound(z_stream *s, uint32_t size) { return (int64_t)deflateBound(s, size); }
LUMI_API int32_t __stdcall LumiDeflate(z_stream *s, int32_t flush) { return deflate(s, flush); }
LUMI_API int32_t __stdcall LumiDeflateEnd(z_stream *s) { return deflateEnd(s); }
LUMI_API uint32_t __stdcall LumiCrc32(uint32_t crc, const uint8_t *data, uint32_t size) {
    return (uint32_t)crc32(crc, data, size);
}

/* Zstandard: one frame at a time, and a stream for what other programs made */
LUMI_API void *__stdcall LumiZstdOpen(int32_t writing) {
    return writing ? (void *)ZSTD_createCCtx() : (void *)ZSTD_createDCtx();
}
LUMI_API void __stdcall LumiZstdClose(void *context, int32_t writing) {
    if (writing)
        ZSTD_freeCCtx((ZSTD_CCtx *)context);
    else
        ZSTD_freeDCtx((ZSTD_DCtx *)context);
}
LUMI_API int64_t __stdcall LumiZstdBound(int64_t size) { return (int64_t)ZSTD_compressBound((size_t)size); }
/* the size of the result, -1: failed */
LUMI_API int64_t __stdcall LumiZstdCompress(void *context, void *out, int64_t outSize, const void *in, int64_t inSize,
                                        int32_t level) {
    size_t n = ZSTD_compressCCtx((ZSTD_CCtx *)context, out, (size_t)outSize, in, (size_t)inSize, level);
    return ZSTD_isError(n) ? -1 : (int64_t)n;
}
LUMI_API int64_t __stdcall LumiZstdDecompress(void *context, void *out, int64_t outSize, const void *in, int64_t inSize) {
    size_t n = ZSTD_decompressDCtx((ZSTD_DCtx *)context, out, (size_t)outSize, in, (size_t)inSize);
    return ZSTD_isError(n) ? -1 : (int64_t)n;
}
/* inUsed, outUsed: how far it came. 0: at the end of a frame, 1: goes on, -1: failed */
LUMI_API int32_t __stdcall LumiZstdStep(void *context, void *out, int64_t outSize, int64_t *outUsed, const void *in,
                                    int64_t inSize, int64_t *inUsed) {
    ZSTD_outBuffer o = {out, (size_t)outSize, 0};
    ZSTD_inBuffer i = {in, (size_t)inSize, 0};
    size_t n = ZSTD_decompressStream((ZSTD_DCtx *)context, &o, &i);
    *outUsed = (int64_t)o.pos;
    *inUsed = (int64_t)i.pos;
    return ZSTD_isError(n) ? -1 : n == 0 ? 0 : 1;
}

/* LZMA2 for what is packed on every core (.xz, .7z): one raw stream at a time, made in steps so that the caller can
 * stop. Without anything before it a stream starts with a reset of the dictionary, with it only the coder's state is
 * reset. So streams that follow each other are one ordinary stream when the end mark (one byte 0) between them is left
 * out. */
namespace {
struct Lzma2 {
    lzma_stream stream = LZMA_STREAM_INIT;
    lzma_options_lzma options;
    lzma_filter chain[2];
    /* the presets of xz, which is what libarchive uses too */
    bool Set(int32_t level, uint32_t dictionary) {
        if (lzma_lzma_preset(&options, (uint32_t)level)) return false;
        options.dict_size = dictionary;
        chain[0] = {LZMA_FILTER_LZMA2, &options};
        chain[1] = {LZMA_VLI_UNKNOWN, nullptr};
        return true;
    }
};
} // namespace

LUMI_API void *__stdcall LumiLzma2Open(void) { return new (std::nothrow) Lzma2; }
LUMI_API void __stdcall LumiLzma2Close(void *context) {
    Lzma2 *c = static_cast<Lzma2 *>(context);
    if (!c) return;
    lzma_end(&c->stream);
    delete c;
}
LUMI_API int64_t __stdcall LumiLzma2Memory(int32_t level, uint32_t dictionary) {
    Lzma2 c;
    if (!c.Set(level, dictionary)) return -1;
    return (int64_t)lzma_raw_encoder_memusage(c.chain); /* UINT64_MAX: -1 */
}
LUMI_API int32_t __stdcall LumiLzma2Start(void *context, int32_t level, uint32_t dictionary, const void *before,
                                      int64_t beforeSize) {
    Lzma2 *c = static_cast<Lzma2 *>(context);
    if (!c->Set(level, dictionary)) return -1;
    c->options.preset_dict = (const uint8_t *)before; /* read by the call only */
    c->options.preset_dict_size = (uint32_t)beforeSize;
    lzma_ret r = lzma_raw_encoder(&c->stream, c->chain); /* what the stream before allocated is used again */
    return r == LZMA_OK ? 0 : r == LZMA_MEM_ERROR ? -2 : -1;
}
LUMI_API int32_t __stdcall LumiLzma2Step(void *context, void *out, int64_t outSize, int64_t *outUsed, const void *in,
                                     int64_t inSize, int64_t *inUsed, int32_t last) {
    lzma_stream *s = &static_cast<Lzma2 *>(context)->stream;
    s->next_in = (const uint8_t *)in;
    s->avail_in = (size_t)inSize;
    s->next_out = (uint8_t *)out;
    s->avail_out = (size_t)outSize;
    lzma_ret r = lzma_code(s, last ? LZMA_FINISH : LZMA_RUN);
    *inUsed = inSize - (int64_t)s->avail_in;
    *outUsed = outSize - (int64_t)s->avail_out;
    return r == LZMA_STREAM_END ? 0 : r == LZMA_OK || r == LZMA_BUF_ERROR ? 1 : -1;
}

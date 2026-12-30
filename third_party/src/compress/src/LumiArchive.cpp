/*
 * LumiArchive.cpp - libarchive 래퍼 (sc_archive.dll). 7z/zip/tar 읽기·쓰기.
 */

#define LIBARCHIVE_STATIC
#include "LumiArchive.h"
#include <archive.h>
#include <archive_entry.h>
#include <vector>
#include <string>
#include <cstdio>

struct LumiArc {
    struct archive* a = nullptr;
    bool writing = false;
    std::vector<unsigned char> memIn;   /* read-from-memory 입력 보존 */
};

static void ApplyFormatWrite(struct archive* a, int format, int filter, int level) {
    switch (format) {
        case LUMI_FMT_ZIP:
            archive_write_set_format_zip(a);
            archive_write_set_options(a, "zip:compression=deflate");
            /* without it a name goes through the C locale: one that has no letters there (Korean) is null, and libarchive reads it */
            archive_write_set_options(a, "zip:hdrcharset=UTF-8");
            break;
        case LUMI_FMT_TAR:
            archive_write_set_format_pax_restricted(a);
            /* tar 압축 필터(.tar.gz/.tar.zst/.tar.xz) */
            switch (filter) {
                case LUMI_FLT_GZIP: archive_write_add_filter_gzip(a); break;
                case LUMI_FLT_ZSTD: archive_write_add_filter_zstd(a); break;
                case LUMI_FLT_XZ:   archive_write_add_filter_xz(a);   break;
                default: break;   /* none */
            }
            break;
        case LUMI_FMT_7Z:
        default:
            archive_write_set_format_7zip(a);
            archive_write_set_options(a, "7zip:compression=lzma2");
            break;
    }
    if (level > 0) {
        char opt[64];
        if (format == LUMI_FMT_ZIP)
            std::snprintf(opt, sizeof(opt), "zip:compression-level=%d", level);
        else if (format == LUMI_FMT_TAR) {
            const char* fn = (filter == LUMI_FLT_GZIP) ? "gzip" :
                             (filter == LUMI_FLT_ZSTD) ? "zstd" :
                             (filter == LUMI_FLT_XZ)   ? "xz"   : nullptr;
            if (fn) std::snprintf(opt, sizeof(opt), "%s:compression-level=%d", fn, level);
            else opt[0] = 0;
        }
        else
            std::snprintf(opt, sizeof(opt), "7zip:compression-level=%d", level);
        if (opt[0]) archive_write_set_options(a, opt);   /* 실패해도 무시 */
    }
}

extern "C" {

int __stdcall LumiArc_Version(void) {
    return archive_version_number();
}

/* ---------- 쓰기 ---------- */

HLumiArc __stdcall LumiArc_CreateFile(const wchar_t* path, int format, int filter, int level) {
    if (!path) return nullptr;
    LumiArc* h = new LumiArc();
    h->writing = true;
    h->a = archive_write_new();
    if (!h->a) { delete h; return nullptr; }

    ApplyFormatWrite(h->a, format, filter, level);

    if (archive_write_open_filename_w(h->a, path) != ARCHIVE_OK) {
        archive_write_free(h->a);
        delete h;
        return nullptr;
    }
    return h;
}

int __stdcall LumiArc_AddBuffer(HLumiArc handle, const wchar_t* name,
    const void* data, long long size) {
    LumiArc* h = (LumiArc*)handle;
    if (!h || !h->writing || !name) return -1;

    struct archive_entry* e = archive_entry_new();
    archive_entry_copy_pathname_w(e, name);
    archive_entry_set_size(e, (la_int64_t)size);
    archive_entry_set_filetype(e, AE_IFREG);
    archive_entry_set_perm(e, 0644);

    int rc = 0;
    if (archive_write_header(h->a, e) != ARCHIVE_OK) {
        rc = -2;
    } else if (size > 0 && data) {
        la_ssize_t w = archive_write_data(h->a, data, (size_t)size);
        if (w < 0) rc = -3;
    }
    archive_entry_free(e);
    return rc;
}

int __stdcall LumiArc_AddFile(HLumiArc handle, const wchar_t* name, const wchar_t* srcPath) {
    LumiArc* h = (LumiArc*)handle;
    if (!h || !h->writing || !name || !srcPath) return -1;

    FILE* f = _wfopen(srcPath, L"rb");
    if (!f) return -10;
    std::vector<unsigned char> buf;
    {
        unsigned char tmp[65536];
        size_t n;
        while ((n = fread(tmp, 1, sizeof(tmp), f)) > 0)
            buf.insert(buf.end(), tmp, tmp + n);
    }
    fclose(f);

    return LumiArc_AddBuffer(handle, name,
        buf.empty() ? nullptr : buf.data(), (long long)buf.size());
}

int __stdcall LumiArc_Finish(HLumiArc handle) {
    LumiArc* h = (LumiArc*)handle;
    if (!h || !h->writing) return -1;
    return (archive_write_close(h->a) == ARCHIVE_OK) ? 0 : -2;
}

/* ---------- 읽기 ---------- */

HLumiArc __stdcall LumiArc_OpenFile(const wchar_t* path) {
    if (!path) return nullptr;
    LumiArc* h = new LumiArc();
    h->writing = false;
    h->a = archive_read_new();
    if (!h->a) { delete h; return nullptr; }
    archive_read_support_format_all(h->a);
    archive_read_support_filter_all(h->a);
    if (archive_read_open_filename_w(h->a, path, 65536) != ARCHIVE_OK) {
        archive_read_free(h->a);
        delete h;
        return nullptr;
    }
    return h;
}

HLumiArc __stdcall LumiArc_OpenMem(const void* data, long long size) {
    if (!data || size <= 0) return nullptr;
    LumiArc* h = new LumiArc();
    h->writing = false;
    h->memIn.assign((const unsigned char*)data, (const unsigned char*)data + size);
    h->a = archive_read_new();
    if (!h->a) { delete h; return nullptr; }
    archive_read_support_format_all(h->a);
    archive_read_support_filter_all(h->a);
    if (archive_read_open_memory(h->a, h->memIn.data(), h->memIn.size()) != ARCHIVE_OK) {
        archive_read_free(h->a);
        delete h;
        return nullptr;
    }
    return h;
}

int __stdcall LumiArc_Next(HLumiArc handle, wchar_t* nameBuf, int nameBufLen, long long* outSize) {
    LumiArc* h = (LumiArc*)handle;
    if (!h || h->writing) return -1;

    struct archive_entry* e = nullptr;
    int r = archive_read_next_header(h->a, &e);
    if (r == ARCHIVE_EOF) return 0;
    if (r < ARCHIVE_WARN) return -2;

    if (nameBuf && nameBufLen > 0) {
        const wchar_t* nm = archive_entry_pathname_w(e);
        if (nm) {
            wcsncpy(nameBuf, nm, nameBufLen - 1);
            nameBuf[nameBufLen - 1] = 0;
        } else {
            nameBuf[0] = 0;
        }
    }
    if (outSize)
        *outSize = (long long)archive_entry_size(e);
    return 1;
}

long long __stdcall LumiArc_ReadData(HLumiArc handle, void* buf, long long bufCap) {
    LumiArc* h = (LumiArc*)handle;
    if (!h || h->writing || !buf || bufCap <= 0) return -1;
    la_ssize_t total = 0;
    while (total < bufCap) {
        la_ssize_t n = archive_read_data(h->a, (char*)buf + total, (size_t)(bufCap - total));
        if (n < 0) return -2;
        if (n == 0) break;
        total += n;
    }
    return (long long)total;
}

void __stdcall LumiArc_Close(HLumiArc handle) {
    LumiArc* h = (LumiArc*)handle;
    if (!h) return;
    if (h->a) {
        if (h->writing)
            archive_write_free(h->a);
        else
            archive_read_free(h->a);
    }
    delete h;
}

} /* extern "C" */

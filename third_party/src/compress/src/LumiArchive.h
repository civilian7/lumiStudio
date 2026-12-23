/*
 * LumiArchive.h - 다파일 아카이브 DLL (sc_archive.dll), 엔진=libarchive.
 *   포맷: 7z(LZMA2)/zip(deflate)/tar. 읽기: 파일/메모리. 쓰기: 파일.
 *   암호화 미지원(libarchive 한계). 핸들 기반 — 서로 다른 핸들 동시 사용 안전.
 *   반환 규약: 성공 0/양수, 실패 음수(<0). 핸들 실패 시 nullptr.
 */

#ifndef LUMI_ARCHIVE_H
#define LUMI_ARCHIVE_H

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef void* HLumiArc;

/* 포맷 */
#define LUMI_FMT_7Z   1
#define LUMI_FMT_ZIP  2
#define LUMI_FMT_TAR  3

/* 필터(tar 압축용) */
#define LUMI_FLT_NONE 0
#define LUMI_FLT_GZIP 1
#define LUMI_FLT_ZSTD 2
#define LUMI_FLT_XZ   3

/* libarchive 버전 번호. */
__declspec(dllexport) int __stdcall LumiArc_Version(void);

/* ── 쓰기(파일) ── */
/* 아카이브 생성. format=LUMI_FMT_*, filter=LUMI_FLT_*(tar 전용, 그 외 무시), level=압축레벨(0=기본). */
__declspec(dllexport) HLumiArc __stdcall LumiArc_CreateFile(const wchar_t* path,
    int format, int filter, int level);
/* 엔트리를 메모리 버퍼에서 추가. */
__declspec(dllexport) int __stdcall LumiArc_AddBuffer(HLumiArc h, const wchar_t* name,
    const void* data, long long size);
/* 엔트리를 디스크 파일에서 추가(엔트리명=name). */
__declspec(dllexport) int __stdcall LumiArc_AddFile(HLumiArc h, const wchar_t* name,
    const wchar_t* srcPath);
/* 쓰기 마무리(헤더 flush). 이후 Close. */
__declspec(dllexport) int __stdcall LumiArc_Finish(HLumiArc h);

/* ── 읽기(파일/메모리) ── */
__declspec(dllexport) HLumiArc __stdcall LumiArc_OpenFile(const wchar_t* path);
__declspec(dllexport) HLumiArc __stdcall LumiArc_OpenMem(const void* data, long long size);
/* 다음 엔트리로 이동. 반환 1=엔트리 있음(name/size 채움), 0=끝, <0 오류. */
__declspec(dllexport) int __stdcall LumiArc_Next(HLumiArc h, wchar_t* nameBuf, int nameBufLen,
    long long* outSize);
/* 현재 엔트리 데이터를 buf 로 읽음. 반환 읽은 바이트수(>=0), <0 오류. */
__declspec(dllexport) long long __stdcall LumiArc_ReadData(HLumiArc h, void* buf, long long bufCap);

/* 핸들 해제(읽기/쓰기 공통). */
__declspec(dllexport) void __stdcall LumiArc_Close(HLumiArc h);

#ifdef __cplusplus
}
#endif

#endif /* LUMI_ARCHIVE_H */

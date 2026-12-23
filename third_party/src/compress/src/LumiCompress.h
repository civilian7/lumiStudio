/*
 * LumiCompress.h - 통일 압축 코덱 DLL (sc_compress.dll)
 *   코덱: zstd / brotli / lz4 / lzma(xz). 코덱별 빌드 포함 여부는 LumiCompressHasAlgo 로 확인.
 *   zlib/gzip/deflate 는 호출측 RTL(Delphi System.ZLib)에서 처리 — 여기 없음.
 *
 * 호출 규약: __stdcall + .def(언데코 이름). 버퍼는 호출자 소유(원샷 API).
 */

#ifndef LUMI_COMPRESS_H
#define LUMI_COMPRESS_H

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/* 알고리즘 ID */
#define LUMI_ALGO_ZSTD    1
#define LUMI_ALGO_BROTLI  2
#define LUMI_ALGO_LZ4     3
#define LUMI_ALGO_LZMA    4
#define LUMI_ALGO_DEFLATE 5   /* raw deflate (windowBits -15) — zlib-ng */
#define LUMI_ALGO_ZLIB    6   /* zlib 컨테이너 (15) */
#define LUMI_ALGO_GZIP    7   /* gzip 컨테이너 (31) */

/* 압축 결과의 최대 크기(출력 버퍼 할당용). 미지원/실패 시 0. */
__declspec(dllexport) int __stdcall LumiCompressBound(int algo, int srcLen);

/* 압축. 반환: 출력 바이트 수(>0), 실패/미지원 <0. level=0 이면 코덱 기본값.
   threads: 1=단일, 0=자동(코어수), N=N스레드. zstd/lzma 만 멀티코어(lz4/brotli 무시).
   모든 호출은 thread-safe(호출마다 로컬 컨텍스트 — 전역 가변상태 없음). */
__declspec(dllexport) int __stdcall LumiCompress(int algo, int level, int threads,
    const void* src, int srcLen, void* dst, int dstCap);

/* 해제. 반환: 출력 바이트 수(>0), 실패 <0. dstCap >= 원본 크기 필요(호출자가 원본 크기 보관). */
__declspec(dllexport) int __stdcall LumiDecompress(int algo,
    const void* src, int srcLen, void* dst, int dstCap);

/* 압축 스트림의 해제 후 크기를 질의(가능한 코덱만: zstd 프레임). 미상이면 -1.
   DecompressRaw 가 버퍼 선할당에 사용. */
__declspec(dllexport) long long __stdcall LumiCodecOutSize(int algo,
    const void* src, int srcLen);

/* 해당 코덱이 이 빌드에 포함됐는지(1/0). */
__declspec(dllexport) int __stdcall LumiCompressHasAlgo(int algo);

/* DLL 버전(빌드 식별용). */
__declspec(dllexport) int __stdcall LumiCompressVersion(void);

#ifdef __cplusplus
}
#endif

#endif /* LUMI_COMPRESS_H */

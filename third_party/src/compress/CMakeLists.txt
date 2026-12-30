# lumicompress.dll: the codecs (zstd, brotli, lz4, lzma/xz, zlib/gzip/deflate) and multi-file archives (libarchive:
# tar, zip, 7z ...) for System.Compress, from SC's sc_compress (dll\compress). x64 only. Every library is a release
# tarball in third_party (README.md there: versions, SHA-256), linked in statically; nothing is fetched.
# ..\build.ps1 builds it.
cmake_minimum_required(VERSION 3.20)
project(lumicompress VERSION 1.0.0 LANGUAGES C CXX)

# libarchive's and xz's CMake still declare old minimum versions
set(CMAKE_POLICY_VERSION_MINIMUM 3.5 CACHE STRING "" FORCE)
set(CMAKE_C_STANDARD 11)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
# the static CRT, so that a computer without the Visual C++ runtime loads it (what the API allocates it frees itself); the
# default of policy CMP0091 because the libraries below ask for a CMake too old to know CMAKE_MSVC_RUNTIME_LIBRARY
set(CMAKE_POLICY_DEFAULT_CMP0091 NEW)
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
# zlib-ng builds with /WX: without /utf-8 a Korean code page's C4819 stops it
add_compile_options(/utf-8)

set(TP "${CMAKE_CURRENT_SOURCE_DIR}/third_party")

# ---------- zstd 1.5.6: the library's sources (lib), no multithreading, no legacy formats ----------
file(GLOB ZSTD_SOURCES ${TP}/zstd/lib/common/*.c ${TP}/zstd/lib/compress/*.c ${TP}/zstd/lib/decompress/*.c
    ${TP}/zstd/lib/dictBuilder/*.c)
add_library(lumi_zstd STATIC ${ZSTD_SOURCES})
target_include_directories(lumi_zstd PUBLIC ${TP}/zstd/lib)
# the x64 Huffman decoder in assembly is GNU as: not for MSVC
target_compile_definitions(lumi_zstd PRIVATE ZSTD_DISABLE_ASM ZSTD_LEGACY_SUPPORT=0)

# ---------- lz4 1.10.0 ----------
add_library(lumi_lz4 STATIC ${TP}/lz4/lib/lz4.c ${TP}/lz4/lib/lz4hc.c ${TP}/lz4/lib/lz4frame.c ${TP}/lz4/lib/xxhash.c)
target_include_directories(lumi_lz4 PUBLIC ${TP}/lz4/lib)

# ---------- brotli 1.1.0 ----------
file(GLOB BROTLI_SOURCES ${TP}/brotli/c/common/*.c ${TP}/brotli/c/enc/*.c ${TP}/brotli/c/dec/*.c)
add_library(lumi_brotli STATIC ${BROTLI_SOURCES})
target_include_directories(lumi_brotli PUBLIC ${TP}/brotli/c/include)

# ---------- xz 5.6.3 (liblzma) ----------
set(XZ_TOOL_XZ OFF CACHE BOOL "" FORCE)
set(XZ_TOOL_XZDEC OFF CACHE BOOL "" FORCE)
set(XZ_TOOL_LZMADEC OFF CACHE BOOL "" FORCE)
set(XZ_TOOL_LZMAINFO OFF CACHE BOOL "" FORCE)
set(XZ_TOOL_SCRIPTS OFF CACHE BOOL "" FORCE)
set(XZ_DOC OFF CACHE BOOL "" FORCE)
set(XZ_NLS OFF CACHE BOOL "" FORCE)
set(BUILD_TESTING OFF CACHE BOOL "" FORCE)
add_subdirectory(${TP}/xz xz EXCLUDE_FROM_ALL)

# ---------- zlib-ng 2.2.2 (zlib's API: libarchive's gzip uses gzopen/gzread) ----------
set(ZLIB_COMPAT ON CACHE BOOL "" FORCE)
set(ZLIB_ENABLE_TESTS OFF CACHE BOOL "" FORCE)
set(ZLIBNG_ENABLE_TESTS OFF CACHE BOOL "" FORCE)
set(WITH_GTEST OFF CACHE BOOL "" FORCE)
set(WITH_GZFILEOP ON CACHE BOOL "" FORCE)
add_subdirectory(${TP}/zlib-ng zlib-ng EXCLUDE_FROM_ALL)

# ---------- libarchive 3.7.7: its find_package results are the libraries above ----------
set(LIBLZMA_INCLUDE_DIR "${TP}/xz/src/liblzma/api" CACHE PATH "" FORCE)
set(LIBLZMA_LIBRARY liblzma CACHE FILEPATH "" FORCE)
set(LIBLZMA_LIBRARIES liblzma CACHE STRING "" FORCE)
set(LIBLZMA_HAS_AUTO_DECODER ON CACHE INTERNAL "")
set(LIBLZMA_HAS_EASY_ENCODER ON CACHE INTERNAL "")
set(LIBLZMA_HAS_LZMA_PRESET ON CACHE INTERNAL "")
set(ZLIB_INCLUDE_DIR "${TP}/zlib-ng;${CMAKE_CURRENT_BINARY_DIR}/zlib-ng" CACHE PATH "" FORCE)
set(ZLIB_LIBRARY zlibstatic CACHE FILEPATH "" FORCE)
set(ZLIB_LIBRARIES zlibstatic CACHE STRING "" FORCE)
set(ZSTD_INCLUDE_DIR "${TP}/zstd/lib" CACHE PATH "" FORCE)
set(ZSTD_LIBRARY lumi_zstd CACHE FILEPATH "" FORCE)
set(HAVE_LIBZSTD 1 CACHE INTERNAL "")
set(HAVE_ZSTD_compressStream 1 CACHE INTERNAL "")
# MSVC's wcscpy/wcslen/wcscmp are intrinsics: libarchive's own fallbacks would clash (C2169)
set(HAVE_WCSCPY 1 CACHE INTERNAL "")
set(HAVE_WCSLEN 1 CACHE INTERNAL "")
set(HAVE_WCSCMP 1 CACHE INTERNAL "")
foreach(option TEST INSTALL TAR CPIO CAT UNZIP LZ4 BZip2 LIBXML2 EXPAT OPENSSL LIBB2 NETTLE PCREPOSIX PCRE2POSIX CNG ICONV)
    set(ENABLE_${option} OFF CACHE BOOL "" FORCE)
endforeach()
foreach(option ZLIB LZMA ZSTD)
    set(ENABLE_${option} ON CACHE BOOL "" FORCE)
endforeach()
add_subdirectory(${TP}/libarchive libarchive EXCLUDE_FROM_ALL)

# ---------- the DLL ----------
add_library(lumicompress SHARED src/LumiCompress.cpp src/LumiStream.cpp src/LumiArchive.cpp src/LumiCompress.def)
target_include_directories(lumicompress PRIVATE src "${TP}/libarchive/libarchive" "${TP}/xz/src/liblzma/api"
    "${TP}/zlib-ng" "${CMAKE_CURRENT_BINARY_DIR}/zlib-ng")
target_compile_definitions(lumicompress PRIVATE SCCOMPRESS_EXPORTS SCARCHIVE_EXPORTS LIBARCHIVE_STATIC LZMA_API_STATIC
    LUMI_HAVE_ZSTD LUMI_HAVE_BROTLI LUMI_HAVE_LZ4 LUMI_HAVE_LZMA LUMI_HAVE_ZLIB LUMI_HAVE_ARCHIVE)
target_link_libraries(lumicompress PRIVATE lumi_zstd lumi_lz4 lumi_brotli liblzma zlibstatic archive_static)

# lumibarcode.dll: barcodes for Vcl.Barcode.Api - made by zint's backend (backend\, BSD-3-Clause), read by zxing-cpp's
# core (zxing-cpp\, Apache-2.0, readers only), behind SC's thin C shim (src\lumi_barcode.c, src\lumi_bcread.cpp: the lumi_bc_*
# functions, the only ones exported). From SC's dll\barcode\lumi_build; x64 only. VENDOR.md: versions and what was left out.
cmake_minimum_required(VERSION 3.20)
project(lumibarcode LANGUAGES C CXX)

set(CMAKE_C_STANDARD 99)
set(CMAKE_C_STANDARD_REQUIRED ON)
# C++20, not 17: zxing 2.3.0 has DataMatrix's several-symbol decode only under __cpp_impl_coroutine (DMReader.cpp),
# which MSVC defines from /std:c++20 - built as 17, a page with two DataMatrix symbols reads one, with no warning
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# the static CRT (the C API allocates and frees inside the DLL: lumi_bc_free); before zxing's subdirectory, so that its
# target links the same CRT
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

add_compile_definitions(WIN32_LEAN_AND_MEAN _WIN32_WINNT=0x0601 _CRT_SECURE_NO_WARNINGS)
# the sources as UTF-8 (the shim's Korean messages); zint's upstream warnings left alone
add_compile_options(/utf-8 /wd4244 /wd4267 /wd4018 /wd4996 /wd4101)

# zint's backend/CMakeLists.txt zint_SRCS, without png.c (libpng; ZINT_NO_PNG) and dllversion.c (upstream's DLL)
set(ZINT_SRCS
    common.c eci.c filemem.c general_field.c gs1.c large.c library.c reedsol.c
    2of5.c 2of5inter.c 2of5inter_based.c bc412.c channel.c codabar.c code.c code11.c
    code128.c code128_based.c dxfilmedge.c medical.c plessey.c rss.c telepen.c upcean.c
    auspost.c imail.c mailmark.c postal.c
    aztec.c codablock.c code1.c code16k.c code49.c composite.c dmatrix.c dotcode.c
    gridmtx.c hanxin.c maxicode.c pdf417.c qr.c ultra.c
    bmp.c emf.c gif.c output.c pcx.c ps.c raster.c svg.c tif.c vector.c)
list(TRANSFORM ZINT_SRCS PREPEND "${CMAKE_CURRENT_SOURCE_DIR}/backend/")

# zxing-cpp: reading only (zint makes them)
set(ZXING_WRITERS OFF CACHE BOOL "" FORCE)
set(ZXING_READERS ON CACHE BOOL "" FORCE)
set(ZXING_EXAMPLES OFF CACHE BOOL "" FORCE)
set(ZXING_UNIT_TESTS OFF CACHE BOOL "" FORCE)
set(ZXING_BLACKBOX_TESTS OFF CACHE BOOL "" FORCE)
set(BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
add_subdirectory("${CMAKE_CURRENT_SOURCE_DIR}/zxing-cpp/core" "${CMAKE_CURRENT_BINARY_DIR}/zxing" EXCLUDE_FROM_ALL)

add_library(lumibarcode SHARED ${ZINT_SRCS} src/lumi_barcode.c src/lumi_bcread.cpp)
target_link_libraries(lumibarcode PRIVATE ZXing::ZXing)
# not ZINT_DLL (zint.h's dllimport for its consumers) nor DLL_EXPORT: zint compiled in, only lumi_bc_* exported
target_compile_definitions(lumibarcode PRIVATE ZINT_NO_PNG LUMI_BARCODE_EXPORTS)
target_include_directories(lumibarcode PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/backend" "${CMAKE_CURRENT_SOURCE_DIR}/src")
set_target_properties(lumibarcode PROPERTIES PREFIX "")

# the encoding smoke test (not built by default: cmake --build ... --target lumibarcode_smoke)
add_executable(lumibarcode_smoke EXCLUDE_FROM_ALL src/lumi_bc_smoke.c)
target_include_directories(lumibarcode_smoke PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/src" "${CMAKE_CURRENT_SOURCE_DIR}/backend")
target_link_libraries(lumibarcode_smoke PRIVATE lumibarcode)

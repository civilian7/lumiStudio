# lumiquickjs.dll: quickjs-ng 0.18.0 (VENDOR.md) with SC's runtime, debugger and Intl shims (sc_qjs_*.c), for
# System.Script.QuickJS.*. From SC's dll\quickjs\sc_build; x64 only. quickjs-libc (the std/os modules) is not in it.
# ..\build.ps1 builds it with clang-cl (the interpreter's computed goto: SC measured MSVC's cl 23% slower, and cl's
# /GL slower still - dll\quickjs\bench\RESULTS.txt in SC).
cmake_minimum_required(VERSION 3.20)
project(lumiquickjs LANGUAGES C)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
# the static CRT, so that a computer without the Visual C++ runtime loads it (what the API allocates it frees itself)
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

add_compile_definitions(QUICKJS_NG_BUILD _GNU_SOURCE WIN32_LEAN_AND_MEAN _WIN32_WINNT=0x0601)
add_compile_options(/utf-8)
if(CMAKE_C_COMPILER_ID STREQUAL "Clang")
    add_compile_options(-Wno-unused-parameter -Wno-sign-compare -Wno-implicit-fallthrough -Wno-unused-function
        -Wno-unused-variable -Wno-missing-field-initializers -Wno-microsoft-enum-forward-reference
        -Wno-deprecated-declarations)
else()
    add_compile_options(/wd4244 /wd4267 /wd4018 /wd4146 /wd4101 /wd4090 /wd4334 /wd4477 /wd4311 /wd4312 /wd4996)
endif()

# the engine's sources in the DLL itself: as a static library JS_EXTERN would not be dllexport and the JS_*
# functions System.Script.QuickJS.Api imports would not be exported
add_library(lumiquickjs SHARED
    dtoa.c libregexp.c libunicode.c quickjs.c sc_qjs_runtime.c sc_qjs_debugger.c sc_qjs_intl.c)
target_compile_definitions(lumiquickjs PRIVATE SCQJS_EXPORTS BUILDING_QJS_SHARED)
target_include_directories(lumiquickjs PRIVATE ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(lumiquickjs PRIVATE winhttp bcrypt)

# smoke test of the runtime shims (not built by default: cmake --build ... --target lumiquickjs_smoke)
add_executable(lumiquickjs_smoke EXCLUDE_FROM_ALL sc_smoke.c)
target_link_libraries(lumiquickjs_smoke PRIVATE lumiquickjs)

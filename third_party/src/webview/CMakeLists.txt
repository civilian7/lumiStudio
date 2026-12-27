# lumiwebview.dll: Edge WebView2 for Vcl.Edge (TWebView), from SC's sc_webview (dll\webview). x64 only.
# The WebView2 loader is linked in (WebView2LoaderStatic), so the DLL needs only the machine's WebView2 runtime.
# Its web bundles (tar+zstd, src\BundleArchive) unpack with zstd 1.5.6's decoder (third_party\zstd); nothing is
# fetched. ..\build.ps1 builds it.
cmake_minimum_required(VERSION 3.20)
project(lumiwebview VERSION 2.1.0 LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
# the static CRT, so that a computer without the Visual C++ runtime loads it: strings cross in the caller's buffers
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

set(TP "${CMAKE_CURRENT_SOURCE_DIR}/third_party")

add_library(lumiwebview SHARED
    src/WebViewLib.cpp
    src/WebViewContext.cpp
    src/BundleArchive.cpp
    ${TP}/zstd/zstddeclib.c
    src/WebViewLib.def)

# the sources are UTF-8 without a BOM
target_compile_options(lumiwebview PRIVATE /utf-8)
target_include_directories(lumiwebview PRIVATE src "${TP}/WebView2/include" "${TP}/zstd")
target_link_libraries(lumiwebview PRIVATE "${TP}/WebView2/x64/WebView2LoaderStatic.lib" shlwapi ole32)
target_compile_definitions(lumiwebview PRIVATE WEBVIEWLIB_EXPORTS UNICODE _UNICODE)

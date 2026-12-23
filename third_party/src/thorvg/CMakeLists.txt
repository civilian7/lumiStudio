# lumithorvg.dll: ThorVG 1.0.7 (MIT) with its C API, for Vcl.ThorVG (Lottie animations) - the CPU renderer and the svg,
# lottie, ttf and raw loaders. Upstream builds with meson; this is the same 48 files and settings for CMake, as the
# other libraries here. x64 only. VENDOR.md: the version and what was left out.
cmake_minimum_required(VERSION 3.20)
project(lumithorvg LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 14)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
# the static CRT: what the C API allocates it frees itself
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

add_library(lumithorvg SHARED
    src/bindings/capi/tvgCapi.cpp
    src/common/tvgCompressor.cpp
    src/common/tvgMath.cpp
    src/common/tvgStr.cpp
    src/loaders/lottie/tvgLottieAnimation.cpp
    src/loaders/lottie/tvgLottieBuilder.cpp
    src/loaders/lottie/tvgLottieExpressions.cpp
    src/loaders/lottie/tvgLottieInterpolator.cpp
    src/loaders/lottie/tvgLottieLoader.cpp
    src/loaders/lottie/tvgLottieModel.cpp
    src/loaders/lottie/tvgLottieModifier.cpp
    src/loaders/lottie/tvgLottieParser.cpp
    src/loaders/lottie/tvgLottieParserHandler.cpp
    src/loaders/raw/tvgRawLoader.cpp
    src/loaders/sfnt/tvgSfntLoader.cpp
    src/loaders/sfnt/tvgSfntReader.cpp
    src/loaders/sfnt/tvgTtfReader.cpp
    src/loaders/svg/tvgSvgBuilder.cpp
    src/loaders/svg/tvgSvgCssStyle.cpp
    src/loaders/svg/tvgSvgLoader.cpp
    src/loaders/svg/tvgSvgPath.cpp
    src/loaders/svg/tvgSvgUtil.cpp
    src/loaders/svg/tvgXmlParser.cpp
    src/renderer/cpu_engine/tvgSwBlendOp.cpp
    src/renderer/cpu_engine/tvgSwFill.cpp
    src/renderer/cpu_engine/tvgSwImage.cpp
    src/renderer/cpu_engine/tvgSwMemPool.cpp
    src/renderer/cpu_engine/tvgSwPostEffect.cpp
    src/renderer/cpu_engine/tvgSwRaster.cpp
    src/renderer/cpu_engine/tvgSwRenderer.cpp
    src/renderer/cpu_engine/tvgSwRle.cpp
    src/renderer/cpu_engine/tvgSwShape.cpp
    src/renderer/cpu_engine/tvgSwStroke.cpp
    src/renderer/cpu_engine/tvgSwUtil.cpp
    src/renderer/tvgAccessor.cpp
    src/renderer/tvgAnimation.cpp
    src/renderer/tvgCanvas.cpp
    src/renderer/tvgFill.cpp
    src/renderer/tvgInitializer.cpp
    src/renderer/tvgLoaderMgr.cpp
    src/renderer/tvgPaint.cpp
    src/renderer/tvgPicture.cpp
    src/renderer/tvgRender.cpp
    src/renderer/tvgSaver.cpp
    src/renderer/tvgScene.cpp
    src/renderer/tvgShape.cpp
    src/renderer/tvgTaskScheduler.cpp
    src/renderer/tvgText.cpp)

# config.h: what upstream's meson.build generates for these options
target_include_directories(lumithorvg PRIVATE
    lumi inc src/common src/renderer src/renderer/cpu_engine src/loaders src/loaders/lottie src/loaders/raw
    src/loaders/sfnt src/loaders/svg src/savers src/bindings/capi)
target_compile_definitions(lumithorvg PRIVATE TVG_EXPORT TVG_BUILD NOMINMAX)
target_compile_options(lumithorvg PRIVATE /utf-8 /Zc:__cplusplus /permissive- /EHsc /W2 /Gw)
set_target_properties(lumithorvg PROPERTIES PREFIX "")

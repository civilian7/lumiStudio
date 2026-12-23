// what upstream's meson.build writes for engines=cpu, loaders=svg,lottie,ttf, bindings=capi, threads=true
#pragma once

#define THORVG_CAPI_BINDING_SUPPORT 1
#define THORVG_CPU_ENGINE_SUPPORT 1
#define THORVG_FILE_IO_SUPPORT 1
#define THORVG_LOTTIE_LOADER_SUPPORT 1
#define THORVG_PARTIAL_RENDER_SUPPORT 1
#define THORVG_SFNT_LOADER_SUPPORT 1
#define THORVG_SVG_LOADER_SUPPORT 1
#define THORVG_THREAD_SUPPORT 1
#define THORVG_TTF_LOADER_SUPPORT 1
#define THORVG_VERSION_STRING "1.0.7"
#define WIN32_LEAN_AND_MEAN 1

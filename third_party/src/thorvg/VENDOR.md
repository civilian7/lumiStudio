# ThorVG

- Upstream: https://github.com/thorvg/thorvg, tag v1.0.7, MIT (LICENSE).
- Here: `inc`, `src`, `LICENSE`, `CONTRIBUTORS.md` and the meson files, as upstream has them.
- Left out, as nothing here builds them: `src/loaders/external_jpg`, `src/loaders/external_png`, `src/loaders/external_webp`, `src/loaders/jpg`, `src/loaders/png`, `src/loaders/webp`, `src/renderer/gpu_engine`, `src/loaders/lottie/jerryscript`, and upstream's tests, tools and examples.
- Ours: `CMakeLists.txt`, `lumi/config.h` (upstream generates it with meson).
- `src/meson.build` names the library `sc_thorvg`, where upstream has `'thorvg-' + vmaj`: the one change in upstream's
  files, and nothing here reads it.
- `src/loaders/lottie/rapidjson`: RapidJSON (MIT), part of ThorVG's tree.

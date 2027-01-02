# Open Source Licenses

The open-source software in lumiStudio and its licenses. The full texts are beside this document, in the licenses folder.

| Name | Version | License | Where | Text |
|---|---|---|---|---|
| [MoonCompiler](https://github.com/civilian7/MoonCompiler) (the compiler) | toolchain | GPL-2.0-or-later | toolchain\bin\*.exe | toolchain\share\doc\mooncompiler\COMPILER-GPL-2.0.txt |
| [Inno Setup](https://jrsoftware.org/isinfo.php) (the installer compiler) | 7.1.1 | Inno Setup License | tools\innosetup\* | tools\innosetup\license.txt |
| [GNU Binutils](https://www.gnu.org/software/binutils/) (the linker, strip and objcopy for Linux programs) | 2.47 | GPL-3.0-or-later | toolchain\bin\x86_64-win64\x86_64-linux-*.exe | toolchain\share\doc\mooncompiler\BINUTILS-GPL3.txt |
| [Microsoft Visual C++ Runtime](https://learn.microsoft.com/cpp/windows/latest-supported-vc-redist) (not open source, redistributable files) | 14.5x | Microsoft Software License Terms (Visual Studio) | vcruntime140.dll, vcruntime140_1.dll, msvcp140.dll | https://learn.microsoft.com/visualstudio/releases/2026/redistribution |
| [Free Pascal Run-Time Library](https://www.freepascal.org) | MoonCompiler toolchain | LGPL-2.1 with the static linking exception | lumiStudio.exe, *.fpl | fpc-rtl.txt |
| [Free Pascal Run-Time Library (LGPL text)](https://www.freepascal.org) |  | LGPL-2.1 | lumiStudio.exe, *.fpl | fpc-rtl-lgpl.txt |
| [Unicode Character Database (case pairs)](https://www.unicode.org/license.txt) | 5.1 (System.RegularExpressionsCore) | Unicode-3.0 | rtl.fpl | unicode.txt |
| [JsonDataObjects](https://github.com/ahausladen/JsonDataObjects) | System.Json | MIT | rtl.fpl | jsondataobjects.txt |
| [TTextEditor](https://github.com/TextEditorPro/TTextEditor) | fork (Vcl.TextEditor.*) | MIT | vcleditor*.fpl | texteditor.txt |
| [HashLib4Pascal](https://github.com/Xor-el/HashLib4Pascal) | 465c0c7 (System.Hash.*) | MIT | rtl.fpl | hashlib4pascal.txt |
| [brotli](https://github.com/google/brotli) | 1.1.0 | MIT | lumicompress.dll | brotli.txt |
| [zstd](https://github.com/facebook/zstd) | 1.5.6 | BSD-3-Clause OR GPL-2.0 (BSD-3-Clause) | lumiwebview.dll, lumicompress.dll | zstd.txt |
| [zlib-ng](https://github.com/zlib-ng/zlib-ng) | 2.2.2 | Zlib | lumicompress.dll | zlib-ng.txt |
| [WebView2 SDK (WebView2LoaderStatic)](https://www.nuget.org/packages/Microsoft.Web.WebView2) | 1.0.2903.40 | BSD-3-Clause | lumiwebview.dll | webview2.txt |
| [LZ4](https://github.com/lz4/lz4) | 1.10.0 | BSD-2-Clause | lumicompress.dll | lz4.txt |
| [XZ Utils (liblzma)](https://tukaani.org/xz/) | 5.6.3 | 0BSD | lumicompress.dll | xz.txt |
| [libarchive](https://www.libarchive.org) | 3.7.7 | BSD-2-Clause | lumicompress.dll | libarchive.txt |
| [QuickJS-ng](https://github.com/quickjs-ng/quickjs) | 0.18.0 | MIT | lumiquickjs.dll | quickjs.txt |
| [Zint (backend)](https://github.com/zint/zint) | 2.16.0 | BSD-3-Clause | lumibarcode.dll | zint.txt |
| [zxing-cpp (readers)](https://github.com/zxing-cpp/zxing-cpp) | 2.3.0 | Apache-2.0 | lumibarcode.dll | zxing-cpp.txt |
| [ThorVG](https://www.thorvg.org) | 1.0.7 | MIT | lumithorvg.dll | thorvg.txt |
| [RapidJSON (in ThorVG's Lottie loader)](https://rapidjson.org) | ThorVG 1.0.7 | MIT | lumithorvg.dll | rapidjson.txt |
| [ELK Layered port (merman-elk-layered)](https://github.com/Latias94/merman) | 0.8.0 | EPL-2.0 | lumimermaid.dll | elk-EPL-2.0.txt |
| [KaTeX fonts (ratex-katex-fonts)](https://github.com/KaTeX/katex-fonts) | 0.1.14 | OFL-1.1 | lumimermaid.dll | katex-fonts-OFL.txt |
| [RataShell (rata_shell)](https://github.com/civilian7/SCShell) | 0.1.0 | MIT | lumishell.dll | rata-shell.txt |
| [Tabler Icons](https://github.com/tabler/tabler-icons) | 3.62.0 | MIT | data\tabler-icons.db (the TImageList editor) | tabler-icons.txt |
| [Material for MkDocs](https://github.com/squidfunk/mkdocs-material) | 9.8.3 | MIT | bin\help\* (the help pages) | mkdocs-material.txt |
| [Lunr.js](https://github.com/olivernn/lunr.js) | 2.3.9 | MIT | bin\help\* (the help pages) | lunr.txt |
| [lunr-languages](https://github.com/MihaiValentin/lunr-languages) | Material for MkDocs 9.8.3 | MPL-1.1 | bin\help\* (the help pages) | lunr-languages.txt |
| [UPX](https://upx.github.io) | 5.3.1 (19d7042, unmodified; source: github.com/upx/upx, tag v5.3.1) | GPL-2.0-or-later WITH UPX-exception | lumiUPX.exe | upx.txt |
| [SQLite](https://sqlite.org) | 3.53.4 | Public domain | lumisqlite.dll | sqlite.txt |
| [Inno Setup (parts of its source, changed)](https://jrsoftware.org/isinfo.php) | 7.2.0-dev (52df957) | Inno Setup License | lumisetup.exe, unins000.exe | innosetup-source.txt |
| [LZMA SDK (decoder)](https://www.7-zip.org/sdk.html) | 26.06 | public domain | lumisetup.exe, unins000.exe | lzma-sdk.txt |
| [SQLite3 Multiple Ciphers](https://github.com/utelle/SQLite3MultipleCiphers) | 2.5.1 | MIT | lumisqlite.dll | sqlite3mc.txt |
| [sqlite-vec](https://github.com/asg017/sqlite-vec) | 0.1.9 | MIT OR Apache-2.0 (MIT) | lumisqlite.dll | sqlite-vec.txt |
| [MeCab (mecab-ko-msvc)](https://github.com/Pusnow/mecab-ko-msvc) | mecab-ko-msvc | GPL OR LGPL-2.1 OR BSD-3-Clause (BSD-3-Clause) | lumisqlite.dll | mecab.txt |
| [libpq (PostgreSQL)](https://www.postgresql.org) | 18.4 | PostgreSQL | libpq.dll | libpq.txt |
| [OpenSSL](https://www.openssl.org) | 3.6.5 | Apache-2.0 | libssl-3-x64.dll, libcrypto-3-x64.dll (tlsbase.fpl, nettls.fpl, libpq.dll) | openssl.txt |
| [MariaDB Connector/C](https://github.com/mariadb-corporation/mariadb-connector-c) | 3.4.11 | LGPL-2.1 | libmariadb.dll, caching_sha2_password.dll | mariadb-connector-c.txt |

## Rust crates

The crates in the DLLs made in Rust (lumimermaid.dll, lumishell.dll, lumiripgrep.dll, lumiaudio.dll). Their texts are in rust-crates.txt, crate by crate.

| Crate | Version | License | Where |
|---|---|---|---|
| ab_glyph | 0.2.32 | Apache-2.0 | lumimermaid.dll |
| ab_glyph_rasterizer | 0.1.10 | Apache-2.0 | lumimermaid.dll |
| adler2 | 2.0.1 | 0BSD OR MIT OR Apache-2.0 | lumimermaid.dll |
| aho-corasick | 1.1.4 | Unlicense OR MIT | lumishell.dll |
| aho-corasick | 1.1.5 | Unlicense OR MIT | lumimermaid.dll, lumiripgrep.dll |
| alacritty_terminal | 0.25.1 | Apache-2.0 | lumishell.dll |
| allocator-api2 | 0.2.21 | MIT OR Apache-2.0 | lumimermaid.dll |
| approx | 0.5.1 | Apache-2.0 | lumimermaid.dll |
| arraydeque | 0.5.1 | MIT/Apache-2.0 | lumimermaid.dll |
| arrayref | 0.3.9 | BSD-2-Clause | lumimermaid.dll |
| arrayvec | 0.7.6 | MIT OR Apache-2.0 | lumishell.dll |
| arrayvec | 0.7.8 | MIT OR Apache-2.0 | lumimermaid.dll |
| atomic-waker | 1.1.2 | Apache-2.0 OR MIT | lumishell.dll |
| base64 | 0.22.1 | MIT OR Apache-2.0 | lumimermaid.dll, lumishell.dll |
| base64 | 0.23.1 | MIT OR Apache-2.0 | lumimermaid.dll |
| bit-set | 0.8.0 | Apache-2.0 OR MIT | lumimermaid.dll |
| bit-vec | 0.8.0 | Apache-2.0 OR MIT | lumimermaid.dll |
| bitflags | 2.11.1 | MIT OR Apache-2.0 | lumishell.dll |
| bitflags | 2.13.2 | MIT OR Apache-2.0 | lumimermaid.dll |
| block-buffer | 0.12.1 | MIT OR Apache-2.0 | lumimermaid.dll |
| bstr | 1.13.1 | MIT OR Apache-2.0 | lumiripgrep.dll |
| bytemuck | 1.25.2 | Zlib OR Apache-2.0 OR MIT | lumimermaid.dll |
| byteorder-lite | 0.1.0 | Unlicense OR MIT | lumimermaid.dll |
| cfg-if | 1.0.4 | MIT OR Apache-2.0 | lumishell.dll, lumiripgrep.dll |
| cfg-if | 1.0.5 | MIT OR Apache-2.0 | lumimermaid.dll |
| color_quant | 1.1.0 | MIT | lumimermaid.dll |
| concurrent-queue | 2.5.0 | Apache-2.0 OR MIT | lumishell.dll |
| const-oid | 0.10.2 | Apache-2.0 OR MIT | lumimermaid.dll |
| core_detect | 1.0.0 | MIT/Apache-2.0 | lumimermaid.dll, lumiripgrep.dll |
| core_maths | 0.1.1 | MIT | lumimermaid.dll |
| cpufeatures | 0.3.1 | MIT OR Apache-2.0 | lumimermaid.dll |
| crc32fast | 1.5.2 | MIT OR Apache-2.0 | lumimermaid.dll |
| crossbeam-channel | 0.5.15 | MIT OR Apache-2.0 | lumishell.dll |
| crossbeam-deque | 0.8.8 | MIT OR Apache-2.0 | lumiripgrep.dll |
| crossbeam-epoch | 0.9.21 | MIT OR Apache-2.0 | lumiripgrep.dll |
| crossbeam-utils | 0.8.21 | MIT OR Apache-2.0 | lumishell.dll |
| crossbeam-utils | 0.8.23 | MIT OR Apache-2.0 | lumiripgrep.dll |
| crypto-common | 0.2.2 | MIT OR Apache-2.0 | lumimermaid.dll |
| cssparser | 0.36.0 | MPL-2.0 | lumimermaid.dll |
| cssparser | 0.38.0 | MPL-2.0 | lumimermaid.dll |
| cursor-icon | 1.2.0 | MIT OR Apache-2.0 OR Zlib | lumishell.dll |
| data-url | 0.3.2 | MIT OR Apache-2.0 | lumimermaid.dll |
| derive_more | 2.1.1 | MIT | lumimermaid.dll |
| dfn3_rs | 0.1.2 | MIT OR Apache-2.0 | lumiaudio.dll |
| digest | 0.11.3 | MIT OR Apache-2.0 | lumimermaid.dll |
| dtoa | 1.0.11 | MIT OR Apache-2.0 | lumimermaid.dll |
| dtoa-short | 0.3.5 | MPL-2.0 | lumimermaid.dll |
| dugong | 0.8.0 | MIT OR Apache-2.0 | lumimermaid.dll |
| dugong-graphlib | 0.8.0 | MIT OR Apache-2.0 | lumimermaid.dll |
| encoding_rs | 0.8.41 | (Apache-2.0 OR MIT) AND BSD-3-Clause | lumiripgrep.dll |
| encoding_rs | 0.8.42 | (Apache-2.0 OR MIT) AND BSD-3-Clause | lumimermaid.dll |
| encoding_rs_io | 0.1.8 | MIT OR Apache-2.0 | lumiripgrep.dll |
| equivalent | 1.0.2 | Apache-2.0 OR MIT | lumimermaid.dll |
| euclid | 0.22.14 | MIT OR Apache-2.0 | lumimermaid.dll |
| fancy-regex | 0.14.0 | MIT | lumimermaid.dll |
| fastrand | 2.4.1 | Apache-2.0 OR MIT | lumishell.dll |
| fdeflate | 0.3.7 | MIT OR Apache-2.0 | lumimermaid.dll |
| flate2 | 1.1.10 | MIT OR Apache-2.0 | lumimermaid.dll |
| float-cmp | 0.9.0 | MIT | lumimermaid.dll |
| foldhash | 0.2.0 | Zlib | lumimermaid.dll |
| fontdb | 0.23.0 | MIT | lumimermaid.dll |
| form_urlencoded | 1.2.2 | MIT OR Apache-2.0 | lumimermaid.dll |
| futures-io | 0.3.32 | MIT OR Apache-2.0 | lumishell.dll |
| genogram-audio | 0.1.0 | MIT | lumiaudio.dll |
| gif | 0.14.2 | MIT OR Apache-2.0 | lumimermaid.dll |
| globset | 0.4.20 | Unlicense OR MIT | lumiripgrep.dll |
| granit-parser | 1.0.0 | MIT OR Apache-2.0 | lumimermaid.dll |
| grep-matcher | 0.1.9 | Unlicense OR MIT | lumiripgrep.dll |
| grep-regex | 0.1.14 | Unlicense OR MIT | lumiripgrep.dll |
| grep-searcher | 0.1.17 | Unlicense OR MIT | lumiripgrep.dll |
| hashbrown | 0.17.1 | MIT OR Apache-2.0 | lumimermaid.dll |
| home | 0.5.12 | MIT OR Apache-2.0 | lumishell.dll |
| htmlize | 1.1.0 | MIT OR Apache-2.0 | lumimermaid.dll |
| hybrid-array | 0.4.15 | MIT OR Apache-2.0 | lumimermaid.dll |
| icu_collections | 2.3.0 | Unicode-3.0 | lumimermaid.dll |
| icu_locale_core | 2.3.0 | Unicode-3.0 | lumimermaid.dll |
| icu_normalizer | 2.3.0 | Unicode-3.0 | lumimermaid.dll |
| icu_normalizer_data | 2.3.0 | Unicode-3.0 | lumimermaid.dll |
| icu_properties | 2.3.0 | Unicode-3.0 | lumimermaid.dll |
| icu_properties_data | 2.3.0 | Unicode-3.0 | lumimermaid.dll |
| icu_provider | 2.3.1 | Unicode-3.0 | lumimermaid.dll |
| idna | 1.1.0 | MIT OR Apache-2.0 | lumimermaid.dll |
| idna_adapter | 1.2.2 | Apache-2.0 OR MIT | lumimermaid.dll |
| ignore | 0.4.33 | Unlicense OR MIT | lumiripgrep.dll |
| image-webp | 0.2.4 | MIT OR Apache-2.0 | lumimermaid.dll |
| imagesize | 0.14.0 | MIT | lumimermaid.dll |
| indexmap | 2.14.2 | Apache-2.0 OR MIT | lumimermaid.dll |
| itoa | 1.0.18 | MIT OR Apache-2.0 | lumimermaid.dll, lumiripgrep.dll |
| itoa | 1.0.19 | MIT OR Apache-2.0 | lumiaudio.dll |
| json5 | 1.3.1 | MIT | lumimermaid.dll |
| kurbo | 0.13.1 | Apache-2.0 OR MIT | lumimermaid.dll |
| lalrpop-util | 0.23.1 | Apache-2.0 OR MIT | lumimermaid.dll |
| libc | 0.2.186 | MIT OR Apache-2.0 | lumishell.dll |
| libm | 0.2.16 | MIT | lumimermaid.dll |
| litemap | 0.8.3 | Unicode-3.0 | lumimermaid.dll |
| lock_api | 0.4.14 | MIT OR Apache-2.0 | lumishell.dll |
| log | 0.4.29 | MIT OR Apache-2.0 | lumishell.dll |
| log | 0.4.34 | MIT OR Apache-2.0 | lumimermaid.dll, lumiripgrep.dll |
| lol_html | 3.0.1 | BSD-3-Clause | lumimermaid.dll |
| manatee | 0.8.0 | MIT OR Apache-2.0 | lumimermaid.dll |
| memchr | 2.8.0 | Unlicense OR MIT | lumishell.dll |
| memchr | 2.8.3 | Unlicense OR MIT | lumimermaid.dll, lumiripgrep.dll |
| memchr | 2.8.4 | Unlicense OR MIT | lumiaudio.dll |
| memmap2 | 0.9.11 | MIT OR Apache-2.0 | lumimermaid.dll, lumiripgrep.dll |
| merman | 0.8.0 | MIT OR Apache-2.0 | lumimermaid.dll |
| merman-analysis | 0.8.0 | MIT OR Apache-2.0 | lumimermaid.dll |
| merman-ascii | 0.8.0 | MIT OR Apache-2.0 | lumimermaid.dll |
| merman-core | 0.8.0 | MIT OR Apache-2.0 | lumimermaid.dll |
| merman-editor-core | 0.8.0 | MIT OR Apache-2.0 | lumimermaid.dll |
| merman-elk-layered | 0.8.0 | EPL-2.0 | lumimermaid.dll |
| merman-export | 0.8.0 | MIT OR Apache-2.0 | lumimermaid.dll |
| merman-layout-elk | 0.8.0 | MIT OR Apache-2.0 | lumimermaid.dll |
| merman-render | 0.8.0 | MIT OR Apache-2.0 | lumimermaid.dll |
| mime | 0.3.17 | MIT OR Apache-2.0 | lumimermaid.dll |
| miniz_oxide | 0.8.9 | MIT OR Zlib OR Apache-2.0 | lumimermaid.dll |
| miniz_oxide | 0.9.1 | MIT OR Zlib OR Apache-2.0 | lumimermaid.dll |
| miow | 0.6.1 | MIT OR Apache-2.0 | lumishell.dll |
| multiversion | 0.9.0 | MIT OR Apache-2.0 | lumiripgrep.dll |
| new_debug_unreachable | 1.0.6 | MIT | lumimermaid.dll |
| nohash-hasher | 0.2.0 | Apache-2.0 OR MIT | lumimermaid.dll |
| num-complex | 0.4.6 | MIT OR Apache-2.0 | lumiaudio.dll |
| num-integer | 0.1.47 | MIT OR Apache-2.0 | lumiaudio.dll |
| num-traits | 0.2.19 | MIT OR Apache-2.0 | lumimermaid.dll, lumiaudio.dll |
| once_cell | 1.21.4 | MIT OR Apache-2.0 | lumishell.dll |
| opus-pure | 0.2.7 | BSD-3-Clause | lumiaudio.dll |
| owned_ttf_parser | 0.25.1 | Apache-2.0 | lumimermaid.dll |
| palette | 0.7.7 | MIT OR Apache-2.0 | lumimermaid.dll |
| palette_math | 0.7.7 | MIT OR Apache-2.0 | lumimermaid.dll |
| parking_lot | 0.12.5 | MIT OR Apache-2.0 | lumishell.dll |
| parking_lot_core | 0.9.12 | MIT OR Apache-2.0 | lumishell.dll |
| percent-encoding | 2.3.2 | MIT OR Apache-2.0 | lumimermaid.dll |
| phf | 0.11.3 | MIT | lumimermaid.dll |
| phf | 0.13.1 | MIT | lumimermaid.dll |
| phf | 0.14.0 | MIT | lumimermaid.dll |
| phf_shared | 0.11.3 | MIT | lumimermaid.dll |
| phf_shared | 0.13.1 | MIT | lumimermaid.dll |
| phf_shared | 0.14.0 | MIT | lumimermaid.dll |
| pico-args | 0.5.0 | MIT | lumimermaid.dll |
| pin-project-lite | 0.2.17 | Apache-2.0 OR MIT | lumishell.dll |
| piper | 0.2.5 | MIT OR Apache-2.0 | lumishell.dll |
| png | 0.18.1 | MIT OR Apache-2.0 | lumimermaid.dll |
| polling | 3.11.0 | Apache-2.0 OR MIT | lumishell.dll |
| polycool | 0.4.0 | MIT OR Apache-2.0 | lumimermaid.dll |
| potential_utf | 0.1.6 | Unicode-3.0 | lumimermaid.dll |
| precomputed-hash | 0.1.1 | MIT | lumimermaid.dll |
| primal-check | 0.3.4 | MIT OR Apache-2.0 | lumiaudio.dll |
| pulldown-cmark | 0.13.4 | MIT | lumimermaid.dll |
| quick-error | 2.0.1 | MIT/Apache-2.0 | lumimermaid.dll |
| quick-xml | 0.42.0 | MIT | lumimermaid.dll |
| ratex-font | 0.1.14 | MIT | lumimermaid.dll |
| ratex-font-loader | 0.1.14 | MIT | lumimermaid.dll |
| ratex-katex-fonts | 0.1.14 | MIT | lumimermaid.dll |
| ratex-layout | 0.1.14 | MIT | lumimermaid.dll |
| ratex-lexer | 0.1.14 | MIT | lumimermaid.dll |
| ratex-parser | 0.1.14 | MIT | lumimermaid.dll |
| ratex-svg | 0.1.14 | MIT | lumimermaid.dll |
| ratex-types | 0.1.14 | MIT | lumimermaid.dll |
| ratex-unicode-font | 0.1.14 | MIT | lumimermaid.dll |
| realfft | 3.5.1 | MIT | lumiaudio.dll |
| regex | 1.13.1 | MIT OR Apache-2.0 | lumimermaid.dll, lumiripgrep.dll |
| regex-automata | 0.4.14 | MIT OR Apache-2.0 | lumishell.dll |
| regex-automata | 0.4.18 | MIT OR Apache-2.0 | lumimermaid.dll, lumiripgrep.dll |
| regex-lite | 0.1.9 | MIT OR Apache-2.0 | lumimermaid.dll |
| regex-syntax | 0.8.10 | MIT OR Apache-2.0 | lumishell.dll |
| regex-syntax | 0.8.11 | MIT OR Apache-2.0 | lumimermaid.dll, lumiripgrep.dll |
| resvg | 0.47.0 | Apache-2.0 OR MIT | lumimermaid.dll |
| rgb | 0.8.53 | MIT | lumimermaid.dll |
| roughr-merman | 0.12.3 | MIT | lumimermaid.dll |
| roxmltree | 0.21.1 | MIT OR Apache-2.0 | lumimermaid.dll |
| rust-embed | 8.13.0 | MIT | lumimermaid.dll |
| rust-embed-utils | 8.13.0 | MIT | lumimermaid.dll |
| rustc-hash | 2.1.3 | Apache-2.0 OR MIT | lumimermaid.dll |
| rustfft | 6.4.1 | MIT OR Apache-2.0 | lumiaudio.dll |
| rustybuzz | 0.20.1 | MIT | lumimermaid.dll |
| ryu-js | 1.0.3 | Apache-2.0 OR BSL-1.0 | lumimermaid.dll |
| same-file | 1.0.6 | Unlicense/MIT | lumimermaid.dll, lumiripgrep.dll |
| scopeguard | 1.2.0 | MIT OR Apache-2.0 | lumimermaid.dll, lumishell.dll, lumiripgrep.dll |
| selectors | 0.37.0 | MPL-2.0 | lumimermaid.dll |
| serde | 1.0.228 | MIT OR Apache-2.0 | lumishell.dll |
| serde | 1.0.229 | MIT OR Apache-2.0 | lumimermaid.dll, lumiripgrep.dll |
| serde-saphyr | 1.0.0 | MIT OR Apache-2.0 | lumimermaid.dll |
| serde_core | 1.0.228 | MIT OR Apache-2.0 | lumishell.dll |
| serde_core | 1.0.229 | MIT OR Apache-2.0 | lumimermaid.dll, lumiripgrep.dll |
| serde_core | 1.0.230 | MIT OR Apache-2.0 | lumiaudio.dll |
| serde_json | 1.0.151 | MIT OR Apache-2.0 | lumiripgrep.dll |
| serde_json | 1.0.154 | MIT OR Apache-2.0 | lumimermaid.dll |
| serde_json | 1.0.157 | MIT OR Apache-2.0 | lumiaudio.dll |
| servo_arc | 0.4.3 | MIT OR Apache-2.0 | lumimermaid.dll |
| sha2 | 0.11.0 | MIT OR Apache-2.0 | lumimermaid.dll |
| simd-adler32 | 0.3.10 | MIT | lumimermaid.dll |
| simdutf8 | 0.1.5 | MIT OR Apache-2.0 | lumimermaid.dll, lumiripgrep.dll |
| simplecss | 0.2.2 | Apache-2.0 OR MIT | lumimermaid.dll |
| siphasher | 1.0.4 | MIT OR Apache-2.0 | lumimermaid.dll |
| slotmap | 1.1.1 | Zlib | lumimermaid.dll |
| smallvec | 1.15.1 | MIT OR Apache-2.0 | lumishell.dll |
| smallvec | 1.16.3 | MIT OR Apache-2.0 | lumimermaid.dll |
| stable_deref_trait | 1.2.1 | MIT OR Apache-2.0 | lumimermaid.dll |
| strength_reduce | 0.2.4 | MIT OR Apache-2.0 | lumiaudio.dll |
| strict-num | 0.1.1 | MIT | lumimermaid.dll |
| svgtypes | 0.16.1 | Apache-2.0 OR MIT | lumimermaid.dll |
| sys-locale | 0.3.2 | MIT OR Apache-2.0 | lumimermaid.dll |
| system-fonts | 0.1.2 | MIT OR Apache-2.0 | lumimermaid.dll |
| thiserror | 1.0.69 | MIT OR Apache-2.0 | lumimermaid.dll |
| thiserror | 2.0.21 | MIT OR Apache-2.0 | lumimermaid.dll |
| tiny-skia | 0.12.0 | BSD-3-Clause | lumimermaid.dll |
| tiny-skia-path | 0.12.0 | BSD-3-Clause | lumimermaid.dll |
| tinystr | 0.8.4 | Unicode-3.0 | lumimermaid.dll |
| tinyvec | 1.13.3 | Zlib OR Apache-2.0 OR MIT | lumimermaid.dll |
| transpose | 0.2.3 | MIT OR Apache-2.0 | lumiaudio.dll |
| ttf-parser | 0.25.1 | MIT OR Apache-2.0 | lumimermaid.dll |
| typenum | 1.20.1 | MIT OR Apache-2.0 | lumimermaid.dll |
| ucd-trie | 0.1.7 | MIT OR Apache-2.0 | lumimermaid.dll |
| unicase | 2.10.0 | MIT OR Apache-2.0 | lumimermaid.dll |
| unicode-bidi | 0.3.18 | MIT OR Apache-2.0 | lumimermaid.dll |
| unicode-bidi-mirroring | 0.4.0 | MIT/Apache-2.0 | lumimermaid.dll |
| unicode-ccc | 0.4.0 | MIT/Apache-2.0 | lumimermaid.dll |
| unicode-general-category | 1.1.0 | Apache-2.0 | lumimermaid.dll |
| unicode-linebreak | 0.1.5 | Apache-2.0 | lumimermaid.dll |
| unicode-normalization | 0.1.25 | MIT OR Apache-2.0 | lumimermaid.dll |
| unicode-properties | 0.1.4 | MIT/Apache-2.0 | lumimermaid.dll |
| unicode-script | 0.5.8 | MIT OR Apache-2.0 | lumimermaid.dll |
| unicode-segmentation | 1.13.3 | MIT OR Apache-2.0 | lumimermaid.dll |
| unicode-vo | 0.1.0 | MIT/Apache-2.0 | lumimermaid.dll |
| unicode-width | 0.2.0 | MIT OR Apache-2.0 | lumishell.dll |
| unicode-width | 0.2.2 | MIT OR Apache-2.0 | lumimermaid.dll |
| url | 2.5.8 | MIT OR Apache-2.0 | lumimermaid.dll |
| usvg | 0.47.0 | Apache-2.0 OR MIT | lumimermaid.dll |
| utf8_iter | 1.0.4 | Apache-2.0 OR MIT | lumimermaid.dll |
| vte | 0.15.0 | Apache-2.0 OR MIT | lumishell.dll |
| walkdir | 2.5.0 | Unlicense/MIT | lumimermaid.dll, lumiripgrep.dll |
| weezl | 0.1.12 | MIT OR Apache-2.0 | lumimermaid.dll |
| winapi-util | 0.1.11 | Unlicense OR MIT | lumimermaid.dll, lumiripgrep.dll |
| windows | 0.59.0 | MIT OR Apache-2.0 | lumishell.dll |
| windows | 0.61.3 | MIT OR Apache-2.0 | lumiaudio.dll |
| windows-collections | 0.2.0 | MIT OR Apache-2.0 | lumiaudio.dll |
| windows-core | 0.59.0 | MIT OR Apache-2.0 | lumishell.dll |
| windows-core | 0.61.2 | MIT OR Apache-2.0 | lumiaudio.dll |
| windows-future | 0.2.1 | MIT OR Apache-2.0 | lumiaudio.dll |
| windows-link | 0.1.3 | MIT OR Apache-2.0 | lumishell.dll, lumiaudio.dll |
| windows-link | 0.2.1 | MIT OR Apache-2.0 | lumimermaid.dll, lumishell.dll, lumiripgrep.dll |
| windows-numerics | 0.2.0 | MIT OR Apache-2.0 | lumiaudio.dll |
| windows-result | 0.3.4 | MIT OR Apache-2.0 | lumishell.dll, lumiaudio.dll |
| windows-strings | 0.3.1 | MIT OR Apache-2.0 | lumishell.dll |
| windows-strings | 0.4.2 | MIT OR Apache-2.0 | lumiaudio.dll |
| windows-sys | 0.59.0 | MIT OR Apache-2.0 | lumishell.dll |
| windows-sys | 0.61.2 | MIT OR Apache-2.0 | lumimermaid.dll, lumishell.dll, lumiripgrep.dll |
| windows-targets | 0.52.6 | MIT OR Apache-2.0 | lumishell.dll |
| windows-targets | 0.53.5 | MIT OR Apache-2.0 | lumishell.dll |
| windows-threading | 0.1.0 | MIT OR Apache-2.0 | lumiaudio.dll |
| windows_x86_64_msvc | 0.52.6 | MIT OR Apache-2.0 | lumishell.dll |
| windows_x86_64_msvc | 0.53.1 | MIT OR Apache-2.0 | lumishell.dll |
| writeable | 0.6.4 | Unicode-3.0 | lumimermaid.dll |
| xmlwriter | 0.1.0 | MIT | lumimermaid.dll |
| yoke | 0.8.3 | Unicode-3.0 | lumimermaid.dll |
| zerofrom | 0.1.8 | Unicode-3.0 | lumimermaid.dll |
| zerotrie | 0.2.5 | Unicode-3.0 | lumimermaid.dll |
| zerovec | 0.11.8 | Unicode-3.0 | lumimermaid.dll |
| zlib-rs | 0.6.8 | Zlib | lumimermaid.dll |
| zmij | 1.0.23 | MIT | lumimermaid.dll, lumiripgrep.dll, lumiaudio.dll |
| zune-core | 0.5.3 | MIT OR Apache-2.0 OR Zlib | lumimermaid.dll |
| zune-jpeg | 0.5.15 | MIT OR Apache-2.0 OR Zlib | lumimermaid.dll |

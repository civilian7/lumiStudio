# third_party

Native libraries the platform's units load at run time (copied into bin by build-studio.ps1 and lumi, where
programs run from while they are developed). An application ships one only if a package it requires names it.

| file | used by | package | origin |
|---|---|---|---|
| win64\lumishell.dll | Vcl.Shell (the terminal: TTerminal; alacritty_terminal) | vclterminal | third_party\src\shell (rata_shell), built by build.ps1 |
| win64\lumiwebview.dll | Vcl.Edge (TWebView: Edge WebView2, its loader linked in) - the Markdown viewer (the IDE's preview, Help, update notes) | vclwebview | third_party\src\webview (from SC's sc_webview), built by build.ps1 |
| win64\lumicompress.dll | System.Compress (zstd, brotli, lz4, lzma/xz, zlib/gzip/deflate; archives: 7z, zip, tar, tar.gz/zst/xz - libarchive) and System.Compress.Codec, .Blocks, .StreamPacker (packing on every core; LumiStream.cpp) | compress | third_party\src\compress (from SC's sc_compress), built by build.ps1 |
| win64\lumiripgrep.dll | System.RipGrep (Find in Files: ripgrep's grep-searcher, grep-regex, ignore) | ripgrep | third_party\src\ripgrep (from SC's sc_ripgrep), built by its build.ps1 |
| win64\lumiaudio.dll | System.Audio (recording speech from the microphone to Ogg Opus with the noise taken out, playing it: DeepFilterNet3, opus-pure, WASAPI) | audio | third_party\src\audio (from LumiGenogram; VENDOR.md), built by build.ps1 |
| win64\lumiquickjs.dll | System.Script.QuickJS.* (vclscript's TScriptPaintBox is over it; quickjs-ng 0.18.0 - without its std/os modules: js_std_*, js_init_module_std/os are not in it) | script | third_party\src\quickjs (from SC's sc_quickjs), built by build.ps1 |
| win64\lumiUPX.exe | lumi build, for a project with "compressProgram" (UPX 5.3.1, unmodified: its license asks for that; a program of its own, GPL) | - | https://github.com/upx/upx at upx.lock's commit, built by third_party\src\upx\build.ps1 |
| win64\lumimermaid.dll | Vcl.Mermaid (View > Model View: class diagram, unit graph; merman) | vclmermaid | third_party\src\mermaid, built by build.ps1 |
| win64\lumithorvg.dll | Vcl.ThorVG (Lottie animations: TLottieViewer, TLottieButton) | vcllottie | third_party\src\thorvg (ThorVG 1.0.7), built by build.ps1 |
| win64\lumisqlite.dll | the Data.Sql driver for SQLite (SQLite3 Multiple Ciphers, sqlite-vec, FTS5 icu/mecab-ko) | dbsql | third_party\src\db\sqlite3, built by build.ps1 |
| win64\lumipgsql.dll | the Data.Sql driver for PostgreSQL | dbsql | third_party\src\db\pgsql, built by build.ps1 |
| win64\libpq.dll | lumipgsql.dll (PostgreSQL client library 18.4) | dbsql | vcpkg libpq:x64-windows, copied by build.ps1 |
| win64\libssl-3-x64.dll, win64\libcrypto-3-x64.dll | Net.Tls.OpenSsl (the tlsbase package: HTTPS, WSS), Net.OpenSSL.Crypto (nettls) and libpq.dll (OpenSSL 3.6.5) | tlsbase, nettls, dbsql | vcpkg openssl:x64-windows (libpq's dependency), copied by build.ps1 |
| win64\lumimysql.dll | the Data.Sql driver for MySQL / MariaDB | dbsql | third_party\src\db\mysql, built by build.ps1 |
| win64\libmariadb.dll | lumimysql.dll (MariaDB Connector/C 3.4.11, Schannel) | dbsql | third_party\src\db\mysql\third_party\mariadb-connector-c (prebuilt, from MariaDB's MSI), copied by build.ps1 |
| win64\caching_sha2_password.dll | libmariadb.dll's authentication plugin for MySQL 8.0+'s default authentication (loaded from the folder of libmariadb.dll - lumimysql gives it as MYSQL_PLUGIN_DIR; tests\db\mysql_plugin_dir.py). The other plugins (sha256_password, MariaDB's client_ed25519 and parsec) are not shipped: an account using one of them cannot connect | dbsql | the same Connector/C folder (lib\plugin), copied by build.ps1 |
| win64\lumioracle.dll | the Data.Sql driver for Oracle | dbsql | third_party\src\db\oracle, built by build.ps1 |
| win64\lumiodbc.dll | the Data.Sql driver for ODBC (SQL Server and any ODBC data source) | dbsql | third_party\src\db\odbc, built by build.ps1 |

Oracle: lumioracle.dll delay-loads oci.dll, which is not shipped - the machine that connects to Oracle needs the
Oracle Instant Client (Basic or Basic Light, x64) installed and on PATH. lumioracle.dll itself loads without it.

## Building the database drivers

third_party\src\db holds the drivers' sources (C/C++, one CMake project each, taken from SC's dll\{sqlite3,pgsql,
mysql,oracle,odbc}, win64 only) and what they link: the SQLite3 Multiple Ciphers amalgamation and sqlite-vec,
mecab-ko's static library (prebuilt, sqlite3\mecab\README.md), MariaDB Connector/C (prebuilt) and the Oracle Instant
Client SDK (headers and oci.lib; terms in its SDK_LICENSE). Each library's license text is beside it.

sqlite3mc_amalgamation.c (SQLite3 Multiple Ciphers 2.5.1) has one change of ours, in sqlite3_rekey_v2 and marked "LUMI": after
a failed removal of the key the connection has its write cipher again, and a failure without a text has one. Without it
"PRAGMA rekey = ''" on a file another connection was using failed, and the next write destroyed the file. Keep it when
the amalgamation is updated (tests\dbsql checks it).

For Linux there are SQLite's and PostgreSQL's, third_party\linux64\liblumisqlite.so and liblumipgsql.so (not in Git, like
the DLLs; `lumi lib --target=linux64` copies them from there). They are built inside a Linux distribution (WSL) with gcc, by
third_party/src/db/linux/build.sh -o <checkout>/third_party/linux64, whose first lines say what it needs, and load with
glibc 2.34 or later. liblumipgsql.so opens the distribution's libpq.so.5, which is not shipped.

Prerequisites:

- Visual Studio 2022 or 2026 with "Desktop development with C++" (its bundled CMake is used; found with vswhere).
- For pgsql, vcpkg with libpq (classic mode). build.ps1 looks at -VcpkgRoot, VCPKG_ROOT, C:\tools\vcpkg and
  E:\tools\vcpkg:

  ```powershell
  <vcpkg>\vcpkg.exe install libpq --triplet x64-windows
  ```

Build all five, or one, into out\dbdrivers\<name>; each lumi<name>.dll and its client DLLs are copied into win64:

```powershell
powershell -ExecutionPolicy Bypass -File third_party\src\db\build.ps1
powershell -ExecutionPolicy Bypass -File third_party\src\db\build.ps1 -Only pgsql
```

The license texts go into About's Open Source Licenses through tools\licenses\gen_licenses.py (its FIXED table).

## WebView2, QuickJS and compression

third_party\src\webview, quickjs and compress are lumiwebview.dll's, lumiquickjs.dll's and lumicompress.dll's sources, taken from
SC (dll\webview, dll\quickjs) with everything they build from: the WebView2 SDK's headers and x64 static loader
(1.0.2903.40), zstd 1.5.6's decoder (for its tar+zstd web bundles),
quickjs-ng 0.18.0 (VENDOR.md), compress's six libraries (compress\third_party\README.md: versions,
SHA-256). Nothing is fetched. quickjs needs Visual Studio's "C++ Clang tools for Windows"
(clang-cl; the build stops without it).

```powershell
powershell -ExecutionPolicy Bypass -File third_party\src\build.ps1
powershell -ExecutionPolicy Bypass -File third_party\src\build.ps1 -Only quickjs
```

## ThorVG, Mermaid and the terminal

thorvg is ThorVG 1.0.7's source, cut down to what lumithorvg.dll builds from (VENDOR.md), with a CMake project of ours
in place of meson. mermaid is a thin C layer over the merman crate (VENDOR.md); shell is rata_shell, the terminal over
ConPTY and alacritty_terminal. Both are Rust: Cargo.lock fixes the crates, which come from crates.io or the local cargo
cache (--offline first), and Cargo.ps1 is the build that they and ripgrep share.

```powershell
powershell -ExecutionPolicy Bypass -File third_party\src\build.ps1 -Only thorvg
```

## ripgrep

third_party\src\ripgrep is lumiripgrep.dll's source: SC's sc_ripgrep (dll\ripgrep), its exports named lumi_ripgrep_*, with
one change - the file-name conditions filter the files the walk keeps, after .gitignore, instead of being ripgrep
overrides (an override wins over .gitignore: *.pas found the .pas files in an ignored out folder too). Cargo.lock
fixes the crates; they come from crates.io, or the local cargo cache (--offline first). Needs Rust
(x86_64-pc-windows-msvc) and Visual Studio's linker. The crates' licenses: docs\licenses\rust-crates.txt
(tools\licenses\gen_licenses.py --merge --crates lumiripgrep.dll=<cargo metadata json>).

```powershell
powershell -ExecutionPolicy Bypass -File third_party\src\ripgrep\build.ps1
```

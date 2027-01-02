# The platform on Linux

Builds the platform's packages that have a Linux version (RTL, `system`, `net`, `data`, `report`, `ai`) for x86_64-linux and runs their tests. Everything runs
inside a Linux distribution; on Windows that is WSL. `tests/run_tests.py` takes nothing from this folder.

```sh
bash tests/linux/run.sh toolchain     # the compiler, cloned from the workspace's MoonCompiler and built (5 min)
bash tests/linux/run.sh native        # the database drivers liblumisqlite.so and liblumipgsql.so (1 min)
bash tests/linux/run.sh verify        # a fresh build of all packages, then every test (1 to 2 min)
bash tests/linux/run.sh semantic      # the RTL's semantic programs of MoonCompiler (15 s)
```

From Windows, in Git Bash (it would change the path without the variable) or PowerShell:

```sh
MSYS_NO_PATHCONV=1 wsl -d <distribution> -u root -- bash /mnt/<drive>/<checkout>/tests/linux/run.sh verify
```

## On a machine of its own

`machine.sh` does the same on a Rocky Linux 9 machine or container reached through `ssh`, from Git Bash. HOST is a name of
`~/.ssh/config` whose user is root. What is built there asks for no newer glibc than 2.34, so it runs on Rocky Linux 9 and later:

```sh
bash tests/linux/machine.sh HOST setup            # once: the packages and the folders under /srv/lumi
bash tests/linux/machine.sh HOST send             # the commits of MoonCompiler (toolchain.lock), lumi and lumiServer
bash tests/linux/machine.sh HOST compiler         # MoonCompiler (10 min); the first time from /srv/lumi/boot/boot.tar.xz, or FPC 3.2.2
bash tests/linux/machine.sh HOST target FOLDER    # what Add-LinuxTarget.ps1 puts into a toolchain on Windows
bash tests/linux/machine.sh HOST native FOLDER    # the database drivers, for third_party/linux64
bash tests/linux/machine.sh HOST run verify       # run.sh there
bash tests/linux/machine.sh HOST server all       # lumiServer's tests/linux/run.sh there
```

Only commits are sent, never the changes that are not committed yet.

## One thing at a time

| Command | What it does |
| --- | --- |
| `build` | a fresh copy of the sources, all packages compiled; `out/tests/linux/build.log` |
| `sync` | after an edit: the changed sources, and what depends on them |
| `program NAME` | `programs/NAME.dpr` against what is compiled |
| `project FOLDER...` | a test project of `tests/`, as on Windows: `project net/conformance dbsql` |
| `packages` | the packages as shared libraries: loading, unloading, resources (`packages/`), and the platform's own up to `netserver` and `dbsql`. `--server` adds lumiServer's `server.fpk`; the server's own tests are in its repository (`tests/linux`) |
| `mcp` | `tests/net/mcp` |
| `postgres` | what needs a real PostgreSQL server, with one of its own |
| `codepages` | `systest` with the converters for the Korean code pages |
| `nonroot` | the file system test without root's rights (after `semantic`) |
| `undef [UNIT...]` | the Windows functions and DLLs the compiled units still name |

## What it expects

Rocky Linux 9 or 10 (or another distribution with glibc 2.34 or later), run as root, with Python 3.10 or later, `gcc`, `gcc-c++`, `binutils`, `make`,
`git`, `python3`, `openssl-libs` and `libidn2`. A few packages are unpacked and not installed, so that the distribution stays as
an ordinary server has it:

```sh
get() { mkdir -p "$1/rpm" "$1/root"; cd "$1/rpm"; shift; dnf download --arch x86_64 "$@"; rpm -K *.rpm
        cd ../root; for r in ../rpm/*.rpm; do rpm2cpio "$r" | cpio -idm --quiet; done; }
(get /root/linuxpkg/portcheck-gconv glibc-gconv-extra)      # codepages
(get /root/linuxpkg/portcheck-pg libpq libpq-devel libicu postgresql postgresql-server postgresql-private-libs)
```

| Variable | Without it |
| --- | --- |
| `LUMI_LINUX_WORK` | `/root/linuxpkg`: all of the below; nothing compiled goes into the checkout, only logs to `out/tests/linux` |
| `LINUXPKG_PORT` | `port` in it: the compiler's clone |
| `LUMI_LINUX_CHECK` | `portcheck` in it: the copy of the sources and what is compiled of them |
| `LUMI_LINUX_FONTS` | `/mnt/c/Windows/Fonts`: Windows' fonts, which `report/engine` measures with; without them it fails |
| `LUMI_LINUX_PG` | `portcheck-pg/root` in it: the unpacked PostgreSQL |
| `MOONCOMPILER`, `LUMI_SERVER_SOURCE` | the folders `MoonCompiler` and `lumiServer/source` of the workspace, looked for upwards |

Without lumiServer's sources the units of the server are left out.

The tests listen on 127.0.0.1 only. `postgres.sh` makes a new, empty server at a free port, with a password of its own, and
removes it at the end; no other server is asked for anything.

## What is known to fail

- `rtl/zipcrypto`: 2, the native library `lumicompress` is not built for Linux.
- `dbsql`: 1 where the project was not built on Windows before, whose build makes `sql/shop.mapper.xml`.
- `report/engine` and one of `sheet` without Windows' fonts.
- `semantic`: 12 of 117 (units that are not part of the port, among them `ffi.manager`).

In a test's own source `{$IFDEF MSWINDOWS}` leaves out what has no counterpart yet: MySQL, SQL Server and ODBC, the visual
controls, a report's script and barcodes.

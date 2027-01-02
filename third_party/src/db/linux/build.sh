#!/bin/bash
# Builds the native database drivers on Linux from the sources beside this folder, as liblumisqlite.so and
# liblumipgsql.so.   build.sh [-o FOLDER] [sqlite3] [pgsql]      both without a name; FOLDER: out/dbdrivers/linux
#
# Needs gcc and g++, and for pgsql PostgreSQL's client: libpq-fe.h and libpq.so (package libpq-devel; LIBPQ_ROOT names
# a folder with usr/include and usr/lib64 when the packages are unpacked and not installed). liblumipgsql.so needs libpq.so.5
# at run time, from the distribution. Both load where the platform's packages do: glibc 2.34 or later (older.cpp).
#
# Not in the Linux build of lumisqlite: FTS5's tokenizers icu (on Windows the system's) and mecab (its library here is
# compiled for Windows). A table that names one gets SQLite's error "no such tokenizer". MySQL, Oracle and ODBC are not
# ported.
set -eu
here=$(cd "$(dirname "$0")" && pwd); db=$(dirname "$here"); out=$(cd "$db/../../.." && pwd)/out/dbdrivers/linux
[ "${1:-}" = -o ] && { out=$2; shift 2; }
names=${*:-sqlite3 pgsql}
mkdir -p "$out"; out=$(cd "$out" && pwd); work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
# exceptions and threads as the sources expect, the texts of 16 bits (windows.h)
cxx="g++ -std=c++17 -O2 -fPIC -fvisibility=hidden -fshort-wchar -D_GLIBCXX_ASSERTIONS -I$here -include $here/windows.h -Wall"
gcc -O2 -fPIC -fno-builtin -fno-tree-loop-distribute-patterns -fvisibility=hidden -c "$here/wide.c" -o "$work/wide.o"
g++ -std=c++17 -O2 -fPIC -fno-builtin -fvisibility=hidden -Wall -c "$here/older.cpp" -o "$work/older.o"

# link NAME DEFFILE OBJECTS...: only what the .def names is visible
link() {
  local name=$1 def=$2; shift 2
  { echo '{ global:'; tr -d '\r' < "$def" | sed -n '/^EXPORTS/,$p' | sed '1d; s/;.*//; s/^ *//; s/[ =].*//' | grep . | sed 's/$/;/'; echo 'local: *; };'; } > "$work/$name.map"
  # -z defs: a function neither the sources nor the libraries have is an error here, not at the first call
  g++ -shared -Wl,-z,defs -Wl,-z,relro,-z,now -Wl,-soname,lib$name.so -Wl,--version-script="$work/$name.map" -o "$out/lib$name.so" "$@"
  if nm -D -u "$out/lib$name.so" | grep -E 'char_traitsIw|\bw(mem|cs)|\bv?[fs]?w(printf|scanf)|\b(f?(put|get)|unget)w(c|s|char)'; then echo "lib$name.so: takes functions for texts of 32 bits (above)"; rm "$out/lib$name.so"; exit 1; fi
  # a newer glibc or libstdc++ than the platform asks for: older.cpp has what is asked of it
  local newer; newer=$(objdump -T "$out/lib$name.so" | awk '/\*UND\*/ { print $(NF-1), $NF }' | tr -d '()' | awk '
    { split($1, v, /[_.]/) }
    /^GLIBC_/ && v[3] > 34 || /^GLIBCXX_/ && v[4] > 29 || /^CXXABI_/ && v[4] > 13 { printf " %s (%s)", $2, $1 }')
  [ -z "$newer" ] || { echo "lib$name.so needs a newer system:$newer"; rm "$out/lib$name.so"; exit 1; }
  # a name of the .def the library does not have: a declaration missing from the header, so not extern "C"
  local missing; missing=$(sed -n '2,/^local/p' "$work/$name.map" | grep -oE '^\w+;' | tr -d ';' | sort | comm -23 - <(nm -D --defined-only "$out/lib$name.so" | awk '{ print $3 }' | sort))
  [ -z "$missing" ] || { echo "lib$name.so does not have:" $missing; rm "$out/lib$name.so"; exit 1; }
  strip --strip-unneeded "$out/lib$name.so"
  ls -l "$out/lib$name.so"
}

for name in $names; do case $name in
sqlite3)
  src=$db/sqlite3
  # the engine's options are those of the Windows build; rand_s is Windows' random numbers
  defines=$(tr -d '\r' < "$src/CMakeLists.txt" | sed -n '/target_compile_definitions(sqlite3_obj/,/^)/p' | sed 's/#.*//' |
    grep -oE '(SQLITE|CODEC)[A-Z0-9_]*=[A-Z0-9_]+' | grep -v RAND_S | sed 's/^/-D/')
  jobs=
  for f in lumisqlite3mc dbdata sqlite3recover sqlite-vec; do
    more=; [ $f = sqlite-vec ] && more='-DSQLITE_CORE=1 -DSQLITE_VEC_STATIC=1'
    gcc -O2 -fPIC -fvisibility=hidden -w $defines $more -I"$src" -c "$src/$f.c" -o "$work/$f.o" & jobs="$jobs $!"
  done
  for f in lumisqlite lumisqlite_meta lumisqlite_util lumisqlite_vtab; do
    $cxx -DLUMI_SQLITE3_EXPORTS -DSQLITE_CORE=1 -DLUMI_NO_MECAB -DLUMI_NO_ICU -I"$src" -c "$src/$f.cpp" -o "$work/$f.o" & jobs="$jobs $!"
  done
  for j in $jobs; do wait $j; done
  link lumisqlite "$src/lumisqlite.def" "$work"/{lumisqlite3mc,dbdata,sqlite3recover,sqlite-vec,lumisqlite,lumisqlite_meta,lumisqlite_util,lumisqlite_vtab,wide,older}.o -lpthread -lm -ldl ;;
pgsql)
  src=$db/pgsql; root=${LIBPQ_ROOT:-}
  jobs=
  for f in lumipgsql lumipgsql_util; do
    $cxx -DLUMI_PGSQL_EXPORTS -I"$src" -I"$root/usr/include" -c "$src/$f.cpp" -o "$work/$f.o" & jobs="$jobs $!"
  done
  for j in $jobs; do wait $j; done
  link lumipgsql "$src/lumipgsql.def" "$work"/{lumipgsql,lumipgsql_util,wide,older}.o -L"$root/usr/lib64" -Wl,-rpath-link,"$root/usr/lib64" -lpq ;;
*) echo "build.sh: no driver $name (sqlite3, pgsql)"; exit 2 ;;
esac; done

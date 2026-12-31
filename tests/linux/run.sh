#!/bin/bash
# The Linux build of the platform and its tests, inside a Linux distribution (README.md).  run.sh COMMAND [arguments]
export PATH=/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export LUMI_TESTS=$(cd "$(dirname "$0")" && pwd); export LUMI_ROOT=$(cd "$LUMI_TESTS/../.." && pwd)
up() { local d=$LUMI_ROOT; while [ "$d" != / ]; do d=$(dirname "$d"); [ -e "$d/$1" ] && { echo "$d/$1"; return; }; done; }
export LUMI_LINUX_WORK=${LUMI_LINUX_WORK:-/root/linuxpkg}                 # the compiler's clone and what is compiled
export LINUXPKG_PORT=${LINUXPKG_PORT:-$LUMI_LINUX_WORK/port}
export LUMI_LINUX_CHECK=${LUMI_LINUX_CHECK:-$LUMI_LINUX_WORK/portcheck}   # sources and compiled units of this run
SERVER=${LUMI_SERVER_SOURCE:-$(up lumiServer/source)}; MOON=${MOONCOMPILER:-$(up MoonCompiler)}
W=$LUMI_ROOT; H=$LUMI_TESTS; S=$LUMI_LINUX_CHECK; L=$S/src/lumi; P=$LINUXPKG_PORT/toolchain/bin/ppcx64
# the database drivers (native) and the libraries they need (libpq, unpacked): where a delayed import finds them
NATIVE=$LUMI_LINUX_WORK/portcheck-native; PG=$LUMI_LINUX_WORK/portcheck-pg/root; export LD_LIBRARY_PATH=$NATIVE:$PG/usr/lib64
OUT=$W/out/tests/linux; mkdir -p "$OUT"
units() { dirname "$(find "$LINUXPKG_PORT/toolchain/lib" -name system.ppu | head -1)"; }

# the compiler of MoonCompiler's linux-packages branch, cloned from the workspace and built in the distribution
toolchain() {
  git config --global --add safe.directory '*'
  [ -d "$LINUXPKG_PORT" ] || git clone -q "$MOON" "$LINUXPKG_PORT" || return 1
  cd "$LINUXPKG_PORT" && git fetch -q "$MOON" "${1:-linux-packages}" && git checkout -q FETCH_HEAD || return 1
  git log --oneline -1
  ./build compiler > "$OUT/toolchain.log" 2>&1; echo "build exit $?"
  grep -aE "Error:|Fatal:|Error [0-9]" "$OUT/toolchain.log" | head -20 | cut -c1-250
}

# liblumisqlite.so and liblumipgsql.so
native() { LIBPQ_ROOT=${LIBPQ_ROOT-$PG} bash $W/third_party/src/db/linux/build.sh -o $NATIVE "$@"; }

# a fresh copy of the sources, the RTL, every package of the server's closure (build.py)
build() {
  rm -rf $S/src $S/rtlout $S/pkgout $S/base; mkdir -p $S/src/common $S/base $S/rtlout
  cp -r $W/source $L; cp -r $W/tools/common/. $S/src/common/; cp $W/platform.cfg $S/src/
  [ -n "$SERVER" ] && cp -r "$SERVER" $S/src/server
  local U=$(units)
  for u in system objpas sysinit sysdelay fpintres unix unixtype unixutil baseunix syscall cthreads ctypes linux errors dl initc pthreads cwstring unixcp dynlibs; do cp -f $U/$u.ppu $U/$u.o $S/base/ 2>/dev/null; done
  cp -f $U/*.o $U/*.a $S/base/ 2>/dev/null
  cp -f $U/../rtl-extra/sockets.* $S/base/; cp -f $U/si_*.ppu $S/base/; cp -f $U/../libpcre/libmoonpcre2.a $S/base/
  python3 -I $H/build.py "$@"
}

# the changed sources over the copy of the last build, and what they change compiled again
sync() { cp -ru $W/source/. $L/; cp $W/platform.cfg $S/src/; python3 -I $H/build.py "$@"; }

folders() { F="-Fu$S/rtlout -Fu$S/pkgout -Fu$S/base -Fo$S/base -Fl$S/base"; for d in system rtl rtl/data net data report ai; do F="$F -Fu$L/$d -Fi$L/$d"; done; }

# program NAME: links programs/NAME.dpr against what build compiled and runs it in a folder of its own
program() {
  local T=$S/test/$1; rm -rf $T; mkdir -p $T; tr -d '\r' < $H/programs/$1.dpr > $T/$1.dpr; folders
  cd $T && $P -n @$S/platform.cfg -Cg -dMOONCOMPILER_VANILLA_RUNTIME $F -FNSystem -FNData -FU$T -FE$T $1.dpr > build.log 2>&1
  local code=$?; grep -E "Error|Fatal|undefined" build.log | head -20; [ $code = 0 ] || return $code
  S=$S timeout 120 ./$1 < /dev/null; code=$?; echo "run exit $code"; return $code
}

# what is measured of texts is measured with Windows' fonts: those of the Windows this distribution runs on, else the ones
# of LUMI_LINUX_FONTS. The variables are those tests/ai expects (ClaudeCodeTests)
surroundings() {
  local from=${LUMI_LINUX_FONTS:-/mnt/c/Windows/Fonts} to=$S/share/fonts f; mkdir -p $to
  for f in malgun.ttf malgunbd.ttf arial.ttf arialbd.ttf ariali.ttf arialbi.ttf batang.ttc gulim.ttc seguisym.ttf \
    georgia.ttf verdana.ttf times.ttf cour.ttf cambria.ttc constan.ttf candara.ttf impact.ttf; do
    [ -f $to/$f ] || cp "$from/$f" $to/ 2>/dev/null; done
  export XDG_DATA_HOME=$S/share LANG=ko_KR.UTF-8 ANTHROPIC_API_KEY=sk-other CLAUDECODE=1 CLAUDE_CONFIG_DIR=/kept/here
}

# project FOLDER... (rtl/hash): builds the console test programs of tests/FOLDER and runs them
project() {
  local n c; folders
  for t in "$@"; do
    case $t in rtl/xlsx/*|sheet|report/*|ai) surroundings ;; esac
    local T=$S/projtest/$(echo $t | tr / _); rm -rf $T; T=$T/tests/$t; mkdir -p $T; cp -r $W/tests/$t/. $T/; cd $T
    # the folders its project file names ("paths")
    local X=$(python3 -I -c 'import glob, json, os, sys
for f in glob.glob(sys.argv[1] + "/*.lumiproj"):
    for p in json.load(open(f, encoding="utf-8-sig")).get("paths", []): print("-Fu" + os.path.normpath(os.path.join(sys.argv[1], p.replace("\\", "/"))))' $W/tests/$t)
    for f in *.fpr *.dpr; do [ -f "$f" ] || continue
      n=${f%.*}
      if $P -n @$S/platform.cfg -Cg -dMOONCOMPILER_VANILLA_RUNTIME $F -Fu$T $X -Fu$W/tests/common -Fi$W/tests/common -Fu$W/tests/rtl/hash -FNSystem -FNData -FU$T -FE$T -o$T/$n.bin $f > $n.log 2>&1; then
        S=$S timeout 300 ./$n.bin < /dev/null > $n.out 2>&1; c=$?
        echo "$t/$n exit $c ok=$(grep -acE '^ *ok|"status":"pass"' $n.out) fail=$(grep -acE '^ *FAIL|"status":"(fail|error)' $n.out)"
        [ $c = 0 ] || { grep -aE '^ *FAIL|"status":"(fail|error)|Error|E[A-Z][A-Za-z]+:' $n.out | head -20; tail -4 $n.out; }
      else echo "$t/$n BUILD"; grep -aE 'Error|Fatal|undefined' $n.log | head -6; fi
    done
  done
}

# tests/net/mcp's program, asked by its script
mcp() {
  project net/mcp > /tmp/mcp.out 2>&1; python3 -I $W/tests/net/mcp/test_mcp.py $S/projtest/net_mcp/tests/net/mcp/McpApp.bin > /tmp/mcp.out 2>&1; local c=$?
  echo "mcp exit $c ok=$(grep -c '^ok' /tmp/mcp.out)"; grep -vE '^ok' /tmp/mcp.out; return $c
}

# what talks to PostgreSQL, with a server of its own (postgres.sh)
postgres() { bash $H/postgres.sh bash $H/run.sh program dbtest && bash $H/postgres.sh bash $H/run.sh project dbsql; }

# systest again with glibc's converters for the Korean code pages (glibc-gconv-extra), unpacked, not installed
codepages() {
  local G=$(dirname "$(find $LUMI_LINUX_WORK/portcheck-gconv -name UHC.so 2>/dev/null | head -1)")
  [ -f "$G/UHC.so" ] || { echo "codepages: no glibc-gconv-extra under $LUMI_LINUX_WORK/portcheck-gconv"; return 1; }
  cd $S/test && GCONV_PATH=$G ./systest/systest > /tmp/systest.out; local c=$?
  echo "code pages exit $c ok=$(grep -c '^ok' /tmp/systest.out)"; grep -E '^FAIL' /tmp/systest.out; return $c
}

# the file system test as a user without root's rights (after semantic)
nonroot() {
  local n=filesystem_operations_contract_semantic T=$(mktemp -d /tmp/nonroot.XXXXXX); cp $S/semantic/$n/$n $T/t; chmod 777 $T
  (cd $T && setpriv --reuid=65534 --regid=65534 --clear-groups env HOME=$T TMPDIR=$T ./t); echo "exit $?"; rm -rf "$T"
}

# everything after a fresh build: each program has a folder of its own, so they run at the same time
PROGRAMS="timertest filetest systest proctest pipetest crypttest ownertest settest relaytest comptest nettest"
PROJECTS="rtl/rttiinvoke rtl/crypt rtl/utilities rtl/logrelay system/settinglists system/objectjson rtl/zipcrypto net/conformance net/adopt net/bodybegin net/params net/serverunits db/decimalfields db/memdataset db/jsondataset db/restdataset dbsql dbcommit dbnumbers dbredact dbtimeout rtl/xlsx/engine rtl/xlsx/xlreport rtl/xlsx/xls sheet report/engine report/sources ai"
verify() {
  local T=/tmp/verify s=$(date +%s); rm -rf $T; mkdir -p $T
  echo "compiler $(cd $LINUXPKG_PORT && git log --oneline -1)"
  build > $OUT/build.log 2>&1; echo "compile $? ok=$(grep -c ' OK' $OUT/build.log) $(($(date +%s) - s)) s"
  grep -E 'FAIL|Error|Fatal' $OUT/build.log | head
  one() { program $1 > $T/$1.out 2>&1; echo "$1 rc=$? ok=$(grep -c '^ok' $T/$1.out)" > $T/$1.sum; grep -v '^ok' $T/$1.out | grep -E '^FAIL|run exit [^0]|Error|Fatal|undefined' >> $T/$1.sum; }
  for t in $PROGRAMS; do one $t & done
  (python3 -I $H/packages.py 2>&1 | tee $T/packages.out | grep -E 'exit|FAIL|Error|^    [^u]' > $T/packages.sum) &
  for p in $PROJECTS; do (n=$(echo $p | tr / _); project $p > $T/$n.out 2>&1; grep -a "exit\|BUILD" $T/$n.out > $T/z_$n.sum) & done
  mcp > $T/z_mcp.sum &
  (bash $H/postgres.sh bash $H/run.sh program dbtest > $T/dbtest.out 2>&1; echo "dbtest exit $? ok=$(grep -c '^ok' $T/dbtest.out)"; grep -v '^ok' $T/dbtest.out) > $T/z_dbtest.sum &
  wait; codepages > $T/zz.sum; cat $T/*.sum; cp $T/*.out $OUT/; echo "$(($(date +%s) - s)) s"
}

c=$1; shift
case $c in
  toolchain|native|build|sync|program|project|codepages|nonroot|verify|mcp|postgres) $c "$@" ;;
  packages|semantic|undef) python3 -I $H/$c.py "$@" ;;
  *) echo "run.sh toolchain|native|build|sync|verify|program NAME|project FOLDER...|packages|semantic [NAME...]|codepages|nonroot|mcp|postgres|undef [UNIT...]"; exit 2 ;;
esac

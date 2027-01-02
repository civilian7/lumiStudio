#!/bin/bash
# A Linux machine of its own for the builds and tests of this folder, used from Windows through ssh.
#   machine.sh HOST setup                 the packages it needs (Rocky Linux 9, as root) and the folders
#   machine.sh HOST send                  the commits this workspace has: MoonCompiler, lumi and, if there, lumiServer
#   machine.sh HOST compiler [REF]        builds MoonCompiler (REF: what toolchain.lock names) there
#   machine.sh HOST target FOLDER         makes the folder Add-LinuxTarget.ps1 takes and brings it to FOLDER
#   machine.sh HOST native FOLDER         builds the database drivers and brings them to FOLDER (third_party/linux64)
#   machine.sh HOST run COMMAND...        tests/linux/run.sh there; server COMMAND...: that of lumiServer
# What is built there asks for no newer glibc than the machine's: 2.34 on Rocky Linux 9.
# HOST is a name of ~/.ssh/config or root@address. LUMI_COMMIT: the lumi commit to send, without it HEAD.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); root=$(cd "$here/../.." && pwd)
[ $# -ge 2 ] || { sed -n '2,11p' "$0"; exit 2; }
host=$1 command=$2; shift 2
far() { ssh -q "$host" "$@"; }
up() { local d=$root; while [ "$d" != "$(dirname "$d")" ]; do d=$(dirname "$d"); [ -e "$d/$1" ] && { echo "$d/$1"; return; }; done; return 1; }
B=/srv/lumi W=/srv/lumi/work
surroundings="export LUMI_LINUX_WORK=$B/build LINUXPKG_PORT=$W/MoonCompiler PATH=/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

# a commit of a repository here, checked out there; what Git ignores there (the built compiler) stays
send() {
  local name=$1 from=$2 ref=$3
  GIT_SSH_COMMAND='ssh -q' git -C "$from" push -q -f "$host:$B/$name.git" "$ref^{commit}:refs/heads/work"
  far "set -e; [ -d $W/$name ] || git clone -q --no-checkout $B/$name.git $W/$name; cd $W/$name; git fetch -q origin work
       git checkout -q -f --detach FETCH_HEAD; git clean -fdq; echo \"$name \$(git log --oneline -1)\""
}

case $command in
  setup)
    far "set -e; dnf -y -q install epel-release dnf-plugins-core; crb enable > /dev/null
      dnf -y -q install git make gcc gcc-c++ binutils python3 perl tar xz cpio rsync which diffutils patch file acl sudo procps-ng util-linux \
        libffi-devel freetype-devel dejavu-sans-fonts libidn2 openssl openssl-libs \
        glibc-langpack-ko mingw64-gcc mingw64-gcc-c++ python3.12
      # the tests are written for a newer Python than Rocky Linux 9's 3.9, which its own programs keep
      ln -sf /usr/bin/python3.12 /usr/local/bin/python3
      git config --global --replace-all safe.directory '*'; mkdir -p $B/build $B/dl $W
      for r in MoonCompiler lumi lumiServer; do [ -d $B/\$r.git ] || git init -q --bare $B/\$r.git; done
      # unpacked, not installed (README.md): the machine stays as an ordinary server has it
      get() { [ -f \$1/done ] && return; rm -rf \$1/root; mkdir -p \$1/rpm \$1/root; cd \$1/rpm; shift; dnf -q download --arch x86_64 \"\$@\"
              cd ../root; for r in ../rpm/*.rpm; do rpm2cpio \$r | cpio -idmu --quiet; done; touch ../done; }
      (get $B/build/portcheck-gconv glibc-gconv-extra)
      (get $B/build/portcheck-pg libpq libpq-devel libicu postgresql postgresql-server postgresql-private-libs)
      cat /etc/redhat-release; ldd --version | head -1" ;;
  send)
    lock=$(sed -n 's/^commit=//p' "$root/toolchain.lock" | tr -d '\r')
    send MoonCompiler "$(up MoonCompiler)" "$lock"; send lumi "$root" "${LUMI_COMMIT:-HEAD}"
    if server=$(up lumiServer); then send lumiServer "$server" HEAD; fi ;;
  compiler)
    # it builds itself; the first time from the Linux toolchain in $B/boot, or FPC 3.2.2
    far "set -e; cd $W/MoonCompiler; if [ -n '${1:-}' ]; then git checkout -q -f --detach '${1:-}'; fi
      if [ ! -d toolchain ] && [ -f $B/boot/boot.tar.xz ]; then tar xJf $B/boot/boot.tar.xz; fi
      git log --oneline -1; ./build compiler > $B/compiler.log 2>&1 || { grep -aE 'Error:|Fatal:' $B/compiler.log | head; tail -5 $B/compiler.log; exit 1; }
      echo compiler built" ;;
  target)
    far "set -e; cd $W/MoonCompiler; rm -rf $B/target; a=\$(ls $B/dl/binutils-*.tar.xz 2>/dev/null | head -1)
      scripts/linux-target/make_target.sh toolchain $B/target \$a > $B/target.log 2>&1 || { tail -5 $B/target.log; exit 1; }
      git rev-parse HEAD > $B/target/COMMIT"
    [ ! -e "$1" ] || { echo "$1 exists" >&2; exit 1; }
    mkdir -p "$1"; far "tar c -C $B/target . | gzip -1" | tar xz -C "$1"; echo "target $(cat "$1/COMMIT")" ;;
  native)
    far "LIBPQ_ROOT=$B/build/portcheck-pg/root bash $W/lumi/third_party/src/db/linux/build.sh -o $B/build/portcheck-native"
    mkdir -p "$1"; far "tar c -C $B/build/portcheck-native ." | tar x -C "$1" ;;
  run) far "$surroundings; bash $W/lumi/tests/linux/run.sh $*" ;;
  server) far "$surroundings; export LUMI_SERVER_WORK=$B/build/server; bash $W/lumiServer/tests/linux/run.sh $*" ;;
  *) sed -n '2,11p' "$0"; exit 2 ;;
esac

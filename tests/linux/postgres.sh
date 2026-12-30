#!/bin/bash
# Runs a command with a PostgreSQL server of its own: a new, empty one that listens on 127.0.0.1 alone, at a free port,
# and is gone afterwards.  postgres.sh COMMAND [arguments]; LUMI_TEST_DATABASE is its address for the command.
#
# The server's packages are unpacked, not installed, at $LUMI_LINUX_PG (README.md). It does not run as root: it is
# copied to a folder every user can read, and runs as "nobody".
set -u
root=${LUMI_LINUX_PG:-${LUMI_LINUX_WORK:-/root/linuxpkg}/portcheck-pg/root}
[ -x "$root/usr/bin/postgres" ] || { echo "postgres.sh: no PostgreSQL unpacked at $root"; exit 1; }
work=$(mktemp -d /tmp/lumi-pg.XXXXXX); chmod 755 "$work"
as() { setpriv --reuid=65534 --regid=65534 --clear-groups env HOME="$work/home" LD_LIBRARY_PATH="$work/usr/lib64" LC_ALL=C.UTF-8 TZ=UTC "$@"; }
server=
# "fast": connections still open are ended
trap '[ -n "$server" ] && { kill -INT $(head -1 "$work/home/data/postmaster.pid"); wait $server; } 2>/dev/null; rm -rf "$work"' EXIT
mkdir -p "$work/usr/share" "$work/home"
cp -r "$root/usr/bin" "$root/usr/lib64" "$work/usr/"; cp -r "$root/usr/share/pgsql" "$work/usr/share/"
password=$(head -c 12 /dev/urandom | od -An -tx1 | tr -d ' \n'); printf %s "$password" > "$work/home/password"
chown -R 65534:65534 "$work/home"
port=$(python3 -I -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
as "$work/usr/bin/initdb" -D "$work/home/data" -U lumi --pwfile="$work/home/password" -A scram-sha-256 -E UTF8 --no-sync > "$work/home/initdb.log" 2>&1 ||
  { cat "$work/home/initdb.log"; exit 1; }
as "$work/usr/bin/postgres" -D "$work/home/data" -c listen_addresses=127.0.0.1 -p $port -c unix_socket_directories= -c fsync=off > "$work/home/server.log" 2>&1 &
server=$!
for i in $(seq 100); do as "$work/usr/bin/pg_isready" -q -h 127.0.0.1 -p $port && break; sleep 0.1; done
PGPASSWORD=$password as "$work/usr/bin/createdb" -h 127.0.0.1 -p $port -U lumi lumi_test || { cat "$work/home/server.log"; exit 1; }
LUMI_TEST_DATABASE="postgresql://lumi:$password@127.0.0.1:$port/lumi_test" "$@"
code=$?
[ $code = 0 ] || tail -5 "$work/home/server.log"
exit $code

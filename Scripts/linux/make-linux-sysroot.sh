#!/usr/bin/env bash
# Builds the minimal Linux sysroot that dcclinux64 needs to link a console
# test executable, from the libraries of the Linux this runs on: a VM, WSL or
# a Docker container. The result replaces the SDK that RAD Studio imports
# through PAServer, for building tests only.
#
#   make-linux-sysroot.sh [output.tar.gz]
#
# Run it on the oldest distribution the tests must run on: an executable
# linked against a newer glibc does not start on an older one.
set -euo pipefail

OUT="${1:-linux-sysroot.tar.gz}"
ARCH=x86_64-linux-gnu
LIB="/usr/lib/$ARCH"

# The C runtime objects (crt1.o, crti.o) come from libc6-dev
if [ ! -e "$LIB/crt1.o" ]; then
  if command -v apt-get >/dev/null 2>&1 && [ "$(id -u)" = "0" ]; then
    apt-get update -qq
    DEBIAN_FRONTEND=noninteractive apt-get install -y -qq libc6-dev zlib1g-dev >/dev/null
  else
    echo "crt1.o not found: install libc6-dev (Debian/Ubuntu) or glibc-devel" >&2
    exit 1
  fi
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
S="$WORK/sysroot"
mkdir -p "$S/usr/lib/$ARCH" "$S/lib/$ARCH" "$S/lib64"

copy() { # copy <file in $LIB> [target name]
  if [ -e "$LIB/$1" ]; then cp -L "$LIB/$1" "$S/usr/lib/$ARCH/${2:-$1}"; fi
}

for f in crt1.o Scrt1.o crti.o crtn.o \
         libc.so libc.so.6 libc_nonshared.a \
         libm.so libm.so.6 libmvec.so.1 \
         libdl.so libdl.so.2 libdl.a \
         libpthread.so libpthread.so.0 libpthread.a libpthread_nonshared.a \
         librt.so librt.so.1 librt.a \
         libgcc_s.so.1 libz.so libz.so.1; do
  copy "$f"
done

# Since glibc 2.34 libdl, libpthread and librt live in libc, and only the
# runtime names are installed; the linker asks for the development names
[ -e "$S/usr/lib/$ARCH/libdl.so" ]       || copy libdl.so.2 libdl.so
[ -e "$S/usr/lib/$ARCH/libpthread.so" ]  || copy libpthread.so.0 libpthread.so
[ -e "$S/usr/lib/$ARCH/librt.so" ]       || copy librt.so.1 librt.so
[ -e "$S/usr/lib/$ARCH/libgcc_s.so" ]    || copy libgcc_s.so.1 libgcc_s.so

# The libc.so and libm.so linker scripts name these absolute paths
for f in libc.so.6 libm.so.6 libmvec.so.1; do
  [ -e "$LIB/$f" ] && cp -L "$LIB/$f" "$S/lib/$ARCH/"
done
cp -L /lib64/ld-linux-x86-64.so.2 "$S/lib64/"
cp -L /lib64/ld-linux-x86-64.so.2 "$S/lib/$ARCH/"

tar -C "$S" -czf "$OUT" .
echo "Sysroot: $OUT ($(ldd --version | head -1))"

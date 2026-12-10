#!/bin/bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=$(realpath -m "${1:?out dir}")
export DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8 DEBEMAIL=maxjividen@gmail.com DEBFULLNAME=maxjivi05
export DEB_BUILD_OPTIONS="nocheck noddebs parallel=$(nproc)"
sed -i 's/^Types: deb$/Types: deb deb-src/' /etc/apt/sources.list.d/ubuntu.sources
apt-get update -qq
apt-get install -y -qq build-essential devscripts equivs patch >/dev/null
mkdir -p "$out"
work=$(mktemp -d)
cd "$work"

if [ -n "${ASL_MESA_DEBS_DIR:-}" ]; then
  test -d "$ASL_MESA_DEBS_DIR"
  count=0
  for deb in "$ASL_MESA_DEBS_DIR"/*.deb; do
    [ "$(dpkg-deb -f "$deb" Source | cut -d' ' -f1)" = mesa ] || continue
    cp "$deb" "$out/"
    count=$((count + 1))
  done
  [ "$count" -gt 0 ] || { echo "No Mesa packages in the trusted base image" >&2; exit 1; }
else
apt-get source -qq mesa
cd mesa-*/
sed -i '0,/GALLIUM_DRIVERS += freedreno/s//GALLIUM_DRIVERS += freedreno\n\tconfflags_GALLIUM += -Dfreedreno-kmds=msm,kgsl/' debian/rules
grep -q 'freedreno-kmds=msm,kgsl' debian/rules
for p in "$here"/patches/mesa/*.patch; do patch -p1 --forward < "$p"; done
dch -l +droiddeck -D resolute "Enable the KGSL kernel interface for freedreno and Turnip."
apt-get build-dep -y -qq ./ >/dev/null
dpkg-buildpackage -b -uc -us >"$work/mesa.log" 2>&1 || { tail -80 "$work/mesa.log"; exit 1; }
cd "$work"
fi
cd "$work"

apt-get source -qq kwin
cd kwin-*/
for p in "$here"/patches/kwin/*.patch; do patch -p1 --forward < "$p"; done
dch -l +droiddeck -D resolute "Scale nested outputs, open the selected render node, forward scroll details."
dch -l +asl -D resolute "Publish the EGL write fence before submitting nested Wayland frames."
apt-get build-dep -y -qq ./ >/dev/null
dpkg-buildpackage -b -uc -us >"$work/kwin.log" 2>&1 || { tail -80 "$work/kwin.log"; exit 1; }
cd "$work"

for deb in *.deb; do
  case $deb in *-dbgsym_*) continue ;; esac
  cp "$deb" "$out/"
done
ls -l "$out"

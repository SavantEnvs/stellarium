#!/usr/bin/env bash
#
# mayhem/build.sh — build Stellarium's fuzz harnesses and the unit tests test.sh runs.
#
# Stellarium is a Qt6 GUI application; a full CMake build pulls in OpenGL, Charts, CPM network
# fetches (md4c, QXlsx, ShowMySky, ...) and takes far longer than the parsers we fuzz need. The
# parsers live in self-contained translation units of src/core plus the bundled libraries in
# src/external (zlib, qtcompress, glues), so this script compiles exactly those upstream files
# (unmodified) against the apt Qt6 — the same files upstream's own unit tests link through stelMain —
# plus the plugin sources holding the network/file parsers (RemoteSync SyncMessages/SyncProtocol,
# Satellites.cpp, SolarSystemEditor.cpp) and StelLocation/StelLocationMgr/StelCore for the location readers.
#   * fuzz build: those sources + bundled zlib/qtcompress/glues with $SANITIZER_FLAGS, $DEBUG_FLAGS
#     and -fsanitize=fuzzer-no-link, so the fuzzed code is instrumented and carries DWARF 3.
#   * test build: the same sources with normal flags, linked into upstream's QtTest unit tests
#     (src/tests/test*.cpp) for mayhem/test.sh.
# Unused functions (those that need a running StelApp) are dropped by --gc-sections.
# Idempotent and offline: everything comes from the tree and apt packages baked into the image.
set -euo pipefail

[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
: "${SRC:=/mayhem}"
export SANITIZER_FLAGS DEBUG_FLAGS CC CXX LIB_FUZZING_ENGINE MAYHEM_JOBS COVERAGE_FLAGS

cd "$SRC"
B="$SRC/mayhem/build"          # gitignored by upstream's `build` pattern
mkdir -p "$B/gen/core" "$B/fuzz" "$B/test"

QT_CFLAGS="$(pkg-config --cflags Qt6Core Qt6Gui Qt6OpenGL Qt6Network Qt6Positioning Qt6Widgets Qt6Concurrent)"
# Satellites.cpp includes <private/qzipreader_p.h> (qt6-base-private-dev).
QT_INC="$(pkg-config --variable=includedir Qt6Core)"; QT_VER="$(pkg-config --modversion Qt6Core)"
QT_CFLAGS="$QT_CFLAGS -I$QT_INC/QtCore/$QT_VER -I$QT_INC/QtCore/$QT_VER/QtCore"
QT_LIBS="$(pkg-config --libs Qt6Core Qt6Gui Qt6OpenGL Qt6Network Qt6Positioning Qt6Widgets Qt6Concurrent)"
QT_TEST_CFLAGS="$(pkg-config --cflags Qt6Test)"
QT_TEST_LIBS="$(pkg-config --libs Qt6Test)"
MOC="$(pkg-config --variable=libexecdir Qt6Core)/moc"
[ -x "$MOC" ] || MOC=/usr/lib/qt6/libexec/moc

# Version constants, generated from src/core/StelVersion.cpp.in the way CMake configures it.
MAJOR=$(sed -n 's/^SET(STELLARIUM_MAJOR \([0-9]*\)).*/\1/p' CMakeLists.txt)
MINOR=$(sed -n 's/^SET(STELLARIUM_MINOR \([0-9]*\)).*/\1/p' CMakeLists.txt)
sed -e "s/@PACKAGE_VERSION@/${MAJOR}.${MINOR}.0/" -e "s/@STELLARIUM_MAJOR@/${MAJOR}/" \
    -e "s/@STELLARIUM_MINOR@/${MINOR}/" -e "s/@STELLARIUM_PATCH@/0/" \
    -e "s/@STELLARIUM_PUBLIC_VERSION@/${MAJOR}.${MINOR}/" -e "s/@STELLARIUM_BUIDING_VERSION@/${MAJOR}.${MINOR}.0/" \
    -e "s/@STELLARIUM_HAS_REVISION@/false/" -e "s/@REVISION@//" -e "s/@GIT_BRANCH@//" \
    -e 's/@[A-Z_]*@//g' \
    src/core/StelVersion.cpp.in > "$B/gen/core/StelVersion.cpp.new"
cmp -s "$B/gen/core/StelVersion.cpp.new" "$B/gen/core/StelVersion.cpp" 2>/dev/null \
  && rm -f "$B/gen/core/StelVersion.cpp.new" || mv "$B/gen/core/StelVersion.cpp.new" "$B/gen/core/StelVersion.cpp"

CXX_SRCS=(
  src/core/StelUtils.cpp src/core/VecMath.cpp src/core/GeomMath.cpp src/core/StelIniParser.cpp src/core/StelJsonParser.cpp
  src/core/StelOBJ.cpp src/core/StelSphereGeometry.cpp src/core/OctahedronPolygon.cpp
  src/core/StelVertexArray.cpp src/external/qtcompress/qzip.cpp "$B/gen/core/StelVersion.cpp"
  src/core/StelLocation.cpp src/core/StelLocationMgr.cpp src/core/StelCore.cpp
  plugins/RemoteSync/src/SyncMessages.cpp plugins/RemoteSync/src/SyncProtocol.cpp
  plugins/Satellites/src/Satellites.cpp plugins/SolarSystemEditor/src/SolarSystemEditor.cpp
)
# Extra sources only upstream's computation tests (dates, precession, sidereal time, refraction, spherical
# index, NavStars) link through stelMain; compiled into the test library only.
TEST_SRCS=(
  src/core/planetsephems/precession.c src/core/planetsephems/sidereal_time.c src/core/modules/Orbit.cpp
  src/core/StelLocaleMgr.cpp src/core/RefractionExtinction.cpp src/core/StelSphericalIndex.cpp
  plugins/NavStars/src/NavStarsCalculator.cpp src/core/StelFileMgr.cpp
)
C_SRCS=( src/external/zlib/*.c src/external/glues_stel/source/glues_error.c src/external/glues_stel/source/libtess/*.c )
INCS=( -I"$SRC/src" -I"$SRC/src/core" -I"$SRC/src/core/modules" -I"$SRC/src/core/planetsephems"
       -I"$SRC/src/external/zlib" -I"$SRC/src/external/qtcompress"
       -I"$SRC/src/external/glues_stel/source" -I"$SRC/src/external/glues_stel/source/libtess"
       -I"$SRC/plugins/RemoteSync/src" -I"$SRC/src/gui"
       -I"$SRC/plugins/Satellites/src" -I"$SRC/plugins/Satellites/src/gui" -I"$SRC/plugins/Satellites/src/gsatellite"
       -I"$SRC/plugins/SolarSystemEditor/src" -I"$SRC/plugins/SolarSystemEditor/src/gui" -I"$SRC/plugins/NavStars/src" )
# The plugin defines mirror the ADD_DEFINITIONS in CMakeLists.txt and plugins/{RemoteSync,Satellites,SolarSystemEditor}/CMakeLists.txt.
RS_VER=( $(sed -n 's/^SET(REMOTESYNC_\(MAJOR\|MINOR\|PATCH\) \([0-9]*\)).*/\2/p' plugins/RemoteSync/CMakeLists.txt) )
SAT_VER=$(sed -n 's/^SET(SATELLITES_VERSION "\([^"]*\)").*/\1/p' plugins/Satellites/CMakeLists.txt)
STEL_URL=$(sed -n 's/^SET(STELLARIUM_URL "\([^"]*\)").*/\1/p' CMakeLists.txt)
STEL_DEV_URL=$(sed -n 's/^SET(STELLARIUM_DEV_URL "\([^"]*\)").*/\1/p' CMakeLists.txt)
DEFS=( -DSTELLARIUM_SERIES=\"${MAJOR}.0\"
       -DREMOTESYNC_MAJOR="${RS_VER[0]}" -DREMOTESYNC_MINOR="${RS_VER[1]}" -DREMOTESYNC_PATCH="${RS_VER[2]}"
       -DSTELLARIUM_URL=\"${STEL_URL}\" -DSTELLARIUM_DEV_URL=\"${STEL_DEV_URL}\"
       -DSATELLITES_PLUGIN_VERSION=\"${SAT_VER}\" -DSATELLITES_PLUGIN_LICENSE=\"GNU\ GPLv2\ or\ later\" -DSATELLITES_PLUGIN_IRIDIUM=0
       -DSOLARSYSTEMEDITOR_PLUGIN_LICENSE=\"GNU\ GPLv2\ or\ later\" )

# compile_one <outdir> <flags> <src> : compiles one source into <outdir>/<name>.o
compile_one() {
  local out="$1" flags="$2" f="$3"
  # shellcheck disable=SC2086
  case "$f" in
    *.c)   $CC -c $flags $QT_CFLAGS "${INCS[@]}" "$f" -o "$out/c_$(basename "$f" .c).o" ;;
    *.cpp) $CXX -std=c++17 -c $flags $QT_CFLAGS "${INCS[@]}" "${DEFS[@]}" "$f" -o "$out/$(basename "$f" .cpp).o" ;;
  esac
}
# compile_set <outdir> <flags> [extra srcs...] : compiles every library source, MAYHEM_JOBS at a time
compile_set() {
  local out="$1" flags="$2" f pids=() rc=0 p
  for f in "${C_SRCS[@]}" "${CXX_SRCS[@]}" "${@:3}"; do
    compile_one "$out" "$flags" "$f" & pids+=($!)
    if [ "${#pids[@]}" -ge "$MAYHEM_JOBS" ]; then
      for p in "${pids[@]}"; do wait "$p" || rc=1; done; pids=()
    fi
  done
  for p in "${pids[@]}"; do wait "$p" || rc=1; done
  return $rc
}

# 1) Fuzz build of the project sources (instrumented). No QT_NO_DEBUG here: Q_ASSERT stays live, so a
#    reachable invariant violation in the fuzzed code aborts (qFatal) instead of being compiled out.
FUZZ_FLAGS="-O1 -fPIC -ffunction-sections -fdata-sections $SANITIZER_FLAGS $DEBUG_FLAGS -fsanitize=fuzzer-no-link"
compile_set "$B/fuzz" "$FUZZ_FLAGS"
rm -f "$B/libstelfuzz.a"; ar rcs "$B/libstelfuzz.a" "$B"/fuzz/*.o

$CXX -c -fPIC $SANITIZER_FLAGS $DEBUG_FLAGS "$SRC/mayhem/lsan_off.cc" -o "$B/lsan_off.o"
$CC -c $SANITIZER_FLAGS $DEBUG_FLAGS "$STANDALONE_FUZZ_MAIN" -o "$B/standalone_main.o"

# 2) Harnesses: libFuzzer binary + standalone reproducer each.
for h in uncompress qzip obj mtl region_json ini location remotesync satellites mpc_designation; do
  src="$SRC/mayhem/harnesses/fuzz_$h.cpp"
  $CXX -std=c++17 -c -O1 -fPIC $SANITIZER_FLAGS $DEBUG_FLAGS -fsanitize=fuzzer-no-link "${DEFS[@]}" $QT_CFLAGS "${INCS[@]}" \
       "$src" -o "$B/fuzz_$h.o"
  $CXX $SANITIZER_FLAGS $DEBUG_FLAGS $LIB_FUZZING_ENGINE -Wl,--gc-sections -Wl,-z,start-stop-gc "$B/fuzz_$h.o" "$B/lsan_off.o" \
       "$B/libstelfuzz.a" $QT_LIBS -o "$SRC/fuzz_$h"
  $CXX $SANITIZER_FLAGS $DEBUG_FLAGS -Wl,--gc-sections -Wl,-z,start-stop-gc "$B/standalone_main.o" "$B/fuzz_$h.o" "$B/lsan_off.o" \
       "$B/libstelfuzz.a" $QT_LIBS -o "$SRC/fuzz_$h-standalone"
done

# 3) Upstream unit tests with normal flags (no sanitizers) for mayhem/test.sh.
# QT_NO_DEBUG for the tests only, as in upstream release builds (Qt adds it for every non-Debug config).
# StelFileMgr.cpp takes its search paths from the defines CMakeLists.txt sets on Linux (CMAKE_INSTALL_PREFIX/SDATALOC =
# /usr/local/share/stellarium and, as in a Debug build, the source tree); testStelFileMgr builds its own temp tree.
TEST_FLAGS="-O1 -fPIC -ffunction-sections -fdata-sections -DQT_NO_DEBUG $COVERAGE_FLAGS"
TEST_FLAGS="$TEST_FLAGS -DINSTALL_DATADIR=\"/usr/local/share/stellarium\" -DINSTALL_DATADIR_FOR_DEBUG=\"$SRC\" -DSTELLARIUM_SOURCE_DIR=\"$SRC\""
compile_set "$B/test" "$TEST_FLAGS" "${TEST_SRCS[@]}"
rm -f "$B/libsteltest.a"; ar rcs "$B/libsteltest.a" "$B"/test/*.o
mkdir -p "$B/tests"
for tp in src/tests/testStelJsonParser src/tests/testStelIniParser src/tests/testStelSphereGeometry src/tests/testConversions \
          src/tests/testGeomMath src/tests/testStelVertexArray plugins/Satellites/src/test/testSatellites \
          src/tests/testDates src/tests/testDeltaT src/tests/testComputations src/tests/testComparisons src/tests/testVecMath \
          src/tests/testPrecession src/tests/testSiderealTime src/tests/testRefraction src/tests/testExtinction \
          src/tests/testAirmass src/tests/testStelSphericalIndex plugins/NavStars/src/test/testNavStars src/tests/testStelFileMgr; do
  t=$(basename "$tp")
  "$MOC" "${INCS[@]}" $tp.hpp -o "$B/tests/moc_$t.cpp"
  $CXX -std=c++17 $TEST_FLAGS $QT_CFLAGS $QT_TEST_CFLAGS "${INCS[@]}" "${DEFS[@]}" -I"$B/tests" \
       $tp.cpp "$B/tests/moc_$t.cpp" -Wl,--gc-sections -Wl,-z,start-stop-gc "$B/libsteltest.a" \
       $QT_TEST_LIBS $QT_LIBS -o "$B/tests/$t"
done
echo "build.sh: done"

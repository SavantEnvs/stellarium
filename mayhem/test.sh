#!/usr/bin/env bash
#
# mayhem/test.sh — RUN Stellarium's own QtTest unit tests (upstream's ctest suites), built by
# mayhem/build.sh with normal flags. exit 0 = pass. Every QCOMPARE/QVERIFY is a known-answer
# assertion; counts come from each binary's "Totals:" line.
#
# Run: every upstream suite that builds offline against the sources build.sh compiles (parsers,
# geometry, StelUtils dates/conversions/computations/comparisons, DeltaT, VecMath, GeomMath,
# precession, sidereal time, refraction/extinction/airmass, spherical index, Satellites, NavStars,
# StelFileMgr search paths on the temp tree the test builds itself).
# Not run, and why:
#  * testSimbadSearcher: queries the SIMBAD web service (network).
#  * testEphemeris, testStelSkyCultureMgr: EphemWrapper.cpp and StelSkyCultureMgr.cpp call StelApp
#    (StelApp::getInstance(), StelTranslator/StelLocaleMgr), which needs the full stelMain library.
#  * testStelTextureLoadQueue, testStelSkyImageTile, testStelProjector, testAstrometry: need the full
#    stelMain library (StelApp, StelTranslator, texture manager, StarMgr/ZoneArray catalogues).
#  * testCalendars, testSolarSystemEditor, testRemoteControl: the plugin code they link references
#    StelApp/StelObjectMgr (GETSTELMODULE), MinorPlanet/Comet or the RemoteControl HTTP server.
#  * testHistoricalSupernovae: declares no test functions (0 tests).
#  * testJavaScripting: only built with ENABLE_SCRIPTING (QtQml + StelApp script manager).
#  * TelescopeControl Alpaca/ASCOM/INDI tests: need the TelescopeControl plugin libraries (Alpaca
#    HTTP client, libindi for ENABLE_INDI, ASCOM is Windows-only).
#
# IMPORTANT:
#  * Must assert BEHAVIOR/OUTPUT, not just exit status. The oracle has to check asserted values /
#    golden-output diffs / known-answer results — so a PATCH that "fixes" a bug by making the program
#    exit(0) (or any no-op) FAILS here. Running inputs and checking only "exit 0 / didn't crash" is
#    NOT a functional test (it's trivially reward-hackable) — use the project's real assertion suite.
#  * Do NOT build here — mayhem/build.sh already compiled the test suite (with the project's normal
#    flags). This script only RUNS the pre-built tests and reports counts. If the test runner is
#    missing, that's a build.sh bug — fail loudly rather than silently rebuilding.
#  * REQUIRED OUTPUT — a CTRF (https://ctrf.io) summary so Mayhem/the PATCH grader reads the counts:
#      - writes a CTRF JSON report to ${CTRF_REPORT:-$SRC/ctrf-report.json}, and
#      - prints a one-line `CTRF {...}` marker to stdout (same JSON, compact).
#    Only `results.summary` (with tests/passed/failed/pending/skipped/other) is required.
#    Use the emit_ctrf helper below; it computes tests = passed+failed+skipped and sets the exit
#    code (0 iff failed==0). Map your framework's output to passed/failed/skipped.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${MAYHEM_JOBS:=$(nproc)}"   # build parallelism; env-overridable, falls back to nproc (use -j"$MAYHEM_JOBS")
cd "$SRC"

# emit_ctrf <tool> <passed> <failed> [skipped] [pending] [other]
# Writes a CTRF report (file + stdout `CTRF {...}` marker) and returns non-zero iff failed>0.
emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}

B="$SRC/mayhem/build/tests"
TESTS=(testStelJsonParser testStelIniParser testStelSphereGeometry testStelVertexArray testConversions testGeomMath testSatellites
       testDates testDeltaT testComputations testComparisons testVecMath testPrecession testSiderealTime
       testRefraction testExtinction testAirmass testStelSphericalIndex testNavStars testStelFileMgr)
passed=0 failed=0 skipped=0
export QT_QPA_PLATFORM=offscreen
for t in "${TESTS[@]}"; do
  if [ ! -x "$B/$t" ]; then
    echo "test.sh: missing $B/$t (build.sh did not build it)" >&2
    failed=$((failed + 1)); continue
  fi
  out="$(cd "$B" && "./$t" 2>&1)"; rc=$?
  echo "$out" | grep -E "^(FAIL|Totals)" | sed "s/^/[$t] /"
  line="$(echo "$out" | grep -E '^Totals: [0-9]+ passed, [0-9]+ failed, [0-9]+ skipped' | tail -1)"
  if [ -z "$line" ]; then
    echo "test.sh: $t produced no QtTest totals (rc=$rc)" >&2
    failed=$((failed + 1)); continue
  fi
  p=$(echo "$line" | sed -E 's/^Totals: ([0-9]+) passed.*/\1/')
  f=$(echo "$line" | sed -E 's/^Totals: [0-9]+ passed, ([0-9]+) failed.*/\1/')
  s=$(echo "$line" | sed -E 's/^Totals: [0-9]+ passed, [0-9]+ failed, ([0-9]+) skipped.*/\1/')
  [ "$rc" -ne 0 ] && [ "$f" -eq 0 ] && f=1
  passed=$((passed + p)); failed=$((failed + f)); skipped=$((skipped + s))
done
emit_ctrf "qtest" "$passed" "$failed" "$skipped"

#!/usr/bin/env bash
#
# Build and install the pinned toffy into $RUNNER_TEMP/toffy-stage, then prove the prefix is usable.
#
# This used to be a separate CI job that handed the prefix to the build job through
# actions/upload-artifact. That is gone, and the reason is not style: GitHub-hosted runners reject a
# workflow file at job setup for CONTAINING actions/upload-artifact@v3 — before evaluating any `if:`,
# and including references nested inside a composite action, which are all resolved when the step
# starts — while the self-hosted act_runner used by Forgejo does not support @v4. There is no way to
# write one file that both runners accept, so the file contains neither version and every job builds
# what it needs. Cost: a few minutes per matrix cell. Benefit: no artifact API in the dependency path
# at all, and each job is self-contained — which is also what makes a red cell interpretable.
#
# toffy's version comes from `git describe`, so the clone is full-history-with-tags. A shallow clone
# has no tags, toffy then configures as `-128-NOTFOUND`, and that string becomes its SONAME and its
# package-config version; the consumer's find_package(toffy 2.0) fails with "not compatible" and the
# diagnosis points at the consumer. Measured, twice, in two repositories.
set -euxo pipefail

: "${TOFFY_REF:?TOFFY_REF must be set (a tag, not a branch)}"
: "${RUNNER_TEMP:?RUNNER_TEMP must be set}"

TOFFY_SRC="${RUNNER_TEMP}/toffy"
TOFFY_BUILD="${RUNNER_TEMP}/toffy-build"
TOFFY_STAGE="${RUNNER_TEMP}/toffy-stage"

if [ ! -d "$TOFFY_SRC" ]; then
  git clone --branch "${TOFFY_REF}" https://github.com/voxel-dot-at/toffy.git "$TOFFY_SRC"
fi
git -C "$TOFFY_SRC" describe --tags

cmake -S "$TOFFY_SRC" -B "$TOFFY_BUILD" -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTS=OFF
cmake --build "$TOFFY_BUILD" -j "$(nproc)"
cmake --install "$TOFFY_BUILD" --prefix "$TOFFY_STAGE"

# Asserted, not assumed: a prefix that silently lacks the package config turns into a
# find_package() error several steps later that names a version mismatch — a packaging story for a
# build that actually failed here.
test -d "$TOFFY_STAGE/lib/cmake/toffy"
ls "$TOFFY_STAGE"/lib/libtoffy.so*
if ls "$TOFFY_STAGE"/lib | grep -q NOTFOUND; then
  echo '::error::staged toffy has a NOTFOUND version — git_describe found no tag' >&2
  exit 1
fi

# The repository's only test binary. It was already built; what it never had was a way
# to be *run* by anything other than a human who knew its path — see the `enable_testing()`
# in the top-level CMakeLists and P1-14.

add_executable(test_sync test_sync.cpp)
target_link_libraries(test_sync ${LIBS})

# Registered as `sync`, not `test_sync`: ctest numbers and names what it runs, and the
# name is what shows up in the report line. The executable keeps its file name.
add_test(NAME sync COMMAND test_sync)

# The realistic failure of this test is a hang, not a nonzero exit. `onReady()` carries
# `OATPP_ASSERT(m_lockGuard.owns_lock())` (tests/test_sync.cpp:70) — an assert aborts, so
# a lock violation does report itself — but the synchronisation under test is
# `m_cv->wait(...)`, and that wait has no predicate timeout of its own. A lost wakeup
# therefore never returns, and an unregistered, untimed hang is indistinguishable from a
# build that is still running: the difference between "slow" and "never" is not something
# a human should have to discover by watching a screen.
#
# Measured budget: 4.0 s native (Release, aarch64, three consecutive runs). 120 s is the
# figure `image/build.sh` already applied to these binaries when it ran them directly, and
# it has to survive an ASan/UBSan build as well as a loaded CI runner — the point of a
# timeout is to fire on a hang, not on a slow machine.
set_tests_properties(sync PROPERTIES TIMEOUT 120)

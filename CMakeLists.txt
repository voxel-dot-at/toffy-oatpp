cmake_minimum_required (VERSION 3.10)

# Declared since the copy-paste that brought it here and read by nothing until now
# (measured: one occurrence in the whole tree, the `option()` itself — the same shape
# ENABLE_CLIENT had until it was made to decide something).
#
# It now decides whether `tests/` is configured, and it defaults **ON** rather than to
# its old OFF, because OFF was never what happened: `add_subdirectory(tests)` was
# unconditional, so every build in existence configured and built the test binary.
# Wiring the option at its recorded default would have silently switched the suite off
# for everyone who does not pass the flag — which is everybody.
option(BUILD_TESTS "build and register the test suite" ON)
option(ENABLE_CLIENT "Enable client code to be built" ON)
option(LINK_ABSL "explicitely link abseil components" ON)

# The swagger UI is a debugging surface — it is how a human finds the endpoints of a
# box they are standing in front of, and it is not what a machine client uses. Off,
# the build drops oatpp-swagger entirely: no find_package, no link line, no
# find_dependency in the installed package config, and no `SwaggerComponent` in
# `AppComponent`. Default ON because that is what every existing consumer gets today;
# CI and production images are the builds that want to say OFF, and the reason they
# can is that oatpp-swagger has no release to pin to — upstream's newest tag is 1.3.1
# while this build asks for 1.4.0, which exists only as a master commit (measured
# 2026-10-30, and the reason toffy's consumer job pins a SHA and asserts the version
# string). A dependency that can only be pinned by SHA should not be one that a
# production build cannot do without.
option(TOFFYOATPP_WITH_SWAGGER "build the swagger-ui endpoints (debug/diagnostic)" ON)

project (toffy_oatpp)

set (toffy_oatpp_VERSION_MAJOR 0)
set (toffy_oatpp_VERSION_MINOR 1)
set (toffy_oatpp_VERSION_REVISION 1)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

SET(CMAKE_COLOR_MAKEFILE ON)
SET(CMAKE_VERBOSE_MAKEFILE OFF)


################################################################################
# Cmake module definitions
################################################################################

set(${PROJECT}_LIBRARIES ${PROJECT})

################################################################################
# Cmake modules
################################################################################

#Including local extra cmake modules
list(APPEND CMAKE_MODULE_PATH "${PROJECT_SOURCE_DIR}/cmake")

#Function for generation of export macros for libraries
include(GenerateExportHeader) #(toffy_export.h - TOFFY_EXPORT)

# Include module with fuction 'write_basic_package_version_file' for ToffyConfig.cmake
include(CMakePackageConfigHelpers)

# Build dir for generated config, export and package files
set(generated_dir "${CMAKE_CURRENT_BINARY_DIR}/generated")
include_directories("${CMAKE_CURRENT_BINARY_DIR}/generated")


################################################################################
# Install options
################################################################################
MESSAGE(STATUS "CMAKE_INSTALL_PREFIX: " ${CMAKE_INSTALL_PREFIX})

set(INSTALL_LIB_DIR lib/ CACHE PATH "Installation directory for libraries")
set(INSTALL_BIN_DIR bin/ CACHE PATH "Installation directory for executables")
set(INSTALL_INCLUDE_DIR include/${PROJECT_NAME} CACHE PATH "Installation directory for header files")
if(WIN32 AND NOT CYGWIN)
  set(DEF_INSTALL_CMAKE_DIR cmake)
else()
  set(DEF_INSTALL_CMAKE_DIR lib/cmake/${PROJECT_NAME})
endif()
set(INSTALL_CMAKE_DIR ${DEF_INSTALL_CMAKE_DIR} CACHE PATH "Installation directory for CMake files")

################################################################################
#Version stuff
################################################################################

# Make a version file containing the current version from git.
include(GetGitRevisionDescription)
git_describe(VERSION --tag --long)

##parse the version information into pieces.
string(REGEX REPLACE "^v([0-9]+)\\..*" "\\1" PROJECT_VERSION_MAJOR "${VERSION}")
string(REGEX REPLACE "^v[0-9]+\\.([0-9]+).*" "\\1" PROJECT_VERSION_MINOR "${VERSION}")
string(REGEX REPLACE "^v[0-9]+\\.[0-9]+\\.([0-9]+).*" "\\1" PROJECT_VERSION_PATCH "${VERSION}")
string(REGEX REPLACE "^v[0-9]+\\.[0-9]+\\.[0-9]+(.*)" "\\1" PROJECT_VERSION_TWEAK "${VERSION}")
set(PROJECT_VERSION "${PROJECT_VERSION_MAJOR}.${PROJECT_VERSION_MINOR}.${PROJECT_VERSION_PATCH}")
set(PROJECT_DESCRIPTION "Toffy 3D computer vision framework")

set(PROJECT_VERSION_FULL "${PROJECT_VERSION}${PROJECT_VERSION_TWEAK}")

message (STATUS "version: " ${VERSION} )
message (STATUS ${PROJECT_NAME}" version: " ${PROJECT_VERSION_FULL} )

# Generate Config file y_config.h
set(config_h_in "${CMAKE_CURRENT_SOURCE_DIR}/cmake/${PROJECT_NAME}_config.h.in")
set(config_h "${generated_dir}/include/${PROJECT_NAME}/${PROJECT_NAME}_config.h")
configure_file("${config_h_in}" "${config_h}")

list(APPEND headers ${config_h})
install(
   FILES ${config_h}
   DESTINATION "${INSTALL_INCLUDE_DIR}/common"
)

################################################################################
# Install Stuff
################################################################################

#######################################
# Config cmake
#######################################
set(version_config "${generated_dir}/${PROJECT_NAME}ConfigVersion.cmake") #output
set(project_config "${generated_dir}/${PROJECT_NAME}Config.cmake") #output

#Targets name
#   * ${INSTALL_CMAKE_DIR}/${targets_export_name}.cmake
set(targets_export_name "${PROJECT_NAME}Targets")
set(namespace "${PROJECT_NAME}::")

install(
    EXPORT "${targets_export_name}"
    NAMESPACE "${namespace}"
    DESTINATION "${INSTALL_CMAKE_DIR}/"
)

# Set version required to config
write_basic_package_version_file(
    "${version_config}"
    VERSION ${PROJECT_VERSION}
    COMPATIBILITY SameMajorVersion
)

# '<PROJECT-NAME>Config.cmake' is generated further down, after the find_package
# calls: the template records the dependency versions this library was built against,
# and those variables do not exist yet at this point in the file.

# Instal config
#   * <prefix>/lib/cmake/toffy/toffyConfig.cmake --> ${project_config}
#   * <prefix>/lib/cmake/toffy/toffyConfigVersion.cmake --> ${version_config}
install(
    FILES "${project_config}" "${version_config}"
    DESTINATION "${INSTALL_CMAKE_DIR}"
)

install(
    EXPORT "${targets_export_name}"
    NAMESPACE "${namespace}"
    DESTINATION "${INSTALL_CMAKE_DIR}/"
)


INSTALL( PROGRAMS ${binaries}
    DESTINATION ${INSTALL_BIN_DIR}
)

################################################################################
#
################################################################################

#
# needed for architecture-specific extensions like gpio trigger etc.
#
if(UNIX AND NOT APPLE)
    set(LINUX TRUE)
    add_definitions(-DLINUX=1 )
endif()

find_package(PCL REQUIRED COMPONENTS common visualization filters sample_consensus segmentation features surface )
if (PCL_FOUND)
    include_directories(${PCL_INCLUDE_DIRS})
    add_definitions(${PCL_DEFINITIONS})
    list(APPEND LIBS ${PCL_LIBRARIES})
    message (STATUS "PCL_INCLUDE_DIRS: " ${PCL_INCLUDE_DIRS})
    message (STATUS "PCL_LIBRARIES: " ${PCL_LIBRARIES})
    add_definitions(-DPCL_FOUND)
    include_directories( ${PCL_INCLUDE_DIRS} )
    message (STATUS "PCL_FOUND: " ${PCL_FOUND})
else()
    set(WITHOUT_PCL 1)
endif()


find_package( OpenCV COMPONENTS core imgproc highgui calib3d videoio REQUIRED )
if (OpenCV_FOUND)
    include_directories(${OpenCV_INCLUDE_DIRS})
    add_definitions(${OpenCV_DEFINITIONS})
    list(APPEND LIBS ${OpenCV_LIBRARIES})
    message (STATUS "OpenCV_INCLUDE_DIRS: " ${OpenCV_INCLUDE_DIRS})
    message (STATUS "OpenCV_LIBRARIES: " ${OpenCV_LIBRARIES})
    add_definitions(-DOpenCV_FOUND)
    message (STATUS "OpenCV_FOUND: " ${OpenCV_FOUND})
endif()

find_package(toffy 2.0 REQUIRED )
if (toffy_FOUND)
    include_directories(${toffy_INCLUDE_DIRS})
    # toffy__DEFINITIONS (double underscore) expanded to nothing, so none of this ever
    # reached the target. What it carries, from toffyConfig.cmake:
    #   -DEIGEN_DONT_VECTORIZE -DEIGEN_DISABLE_UNALIGNED_ARRAY_ASSERT
    #   -DEIGEN_SUPPORT_STAGE=99 -DBOOST_ALL_DYN_LINK -DBOOST_ALL_NO_LIB
    # The Eigen flags change object layout, so this was an ABI mismatch between
    # libtoffy_oatpp.so and every other component in a process that links both it and
    # libtoffy -- boxes applies them, toffy_oatpp did not.
    add_definitions(${toffy_DEFINITIONS})
    list(APPEND LIBS ${toffy_LIBRARIES})
endif()

################################################################################
# Is BTA in the toffy we are building against?  (P1-13)
#
# The BTA adapter controller includes <toffy/bta/bta.hpp> and <toffy/bta/
# BtaWrapper.hpp>, and toffy installs those only when it was built with the
# proprietary SDK — so against a BTA-less toffy this library did not compile at
# all, which is the first thing toffy's own consumer gate found (P0-2). The flag
# comes from toffyConfig.cmake (`toffy_WITH_BTA`, 0 or 1, always defined there);
# `find_package(toffy 2.0 REQUIRED COMPONENTS BTA)` is the alternative for a build
# that cannot work without it, and fails with CMake's own message.
#
# What the flag does to the API: the /api/bta* endpoints are **absent**, not
# 503-ing. That is not a shortcut — webApi.cpp already refuses to register the
# controller when there is no bta filter in the bank (`if (systemState->bta)`), so
# "no BTA hardware, therefore no BTA endpoints" is the existing contract and
# compile-time absence is the same statement one level earlier. An endpoint that
# answers 503 would advertise in swagger a camera this build can never talk to.
################################################################################
if (DEFINED toffy_WITH_BTA)
    set(TOFFYOATPP_WITH_BTA ${toffy_WITH_BTA})
    set(_bta_provenance "toffyConfig.cmake: toffy_WITH_BTA=${toffy_WITH_BTA}")
else()
    # A toffy older than the flag. Undefined must NOT read as "no": that would
    # silently drop the BTA endpoints from a build whose toffy has them, and a
    # silently missing feature is the bug this whole item is about. Probe instead,
    # and say that we probed. The loop is not decoration: toffy_INCLUDE_DIRS is a
    # list (and in practice carries an empty leading element), and `if(EXISTS)` on
    # a list is a question that has no answer — so test each entry and report the
    # one that decided it.
    set(_bta_hdr "")
    foreach(_toffy_inc IN LISTS toffy_INCLUDE_DIRS)
        if (_toffy_inc AND EXISTS "${_toffy_inc}/toffy/bta/bta.hpp")
            set(_bta_hdr "${_toffy_inc}/toffy/bta/bta.hpp")
            break()
        endif()
    endforeach()
    if (_bta_hdr)
        set(TOFFYOATPP_WITH_BTA 1)
    else()
        set(TOFFYOATPP_WITH_BTA 0)
    endif()
    set(_bta_provenance "this toffy does not export toffy_WITH_BTA — probed (${_bta_hdr})")
endif()
message(STATUS "BTA adapter endpoints: ${TOFFYOATPP_WITH_BTA} (${_bta_provenance})")


# Boost
# no `thread` component: nothing here uses boost::thread or boost::mutex -- the
# concurrency is std::thread/std::condition_variable, and toffy dropped
# <boost/thread.hpp> from its installed headers in P2-7. The component was only ever
# pulling libboost_thread into the link line.
find_package(Boost COMPONENTS program_options system
        filesystem date_time serialization chrono REQUIRED)
include_directories(${Boost_INCLUDE_DIRS})
list(APPEND LIBS ${Boost_LIBRARIES})

add_definitions(-DBOOST_ALL_DYN_LINK )


# OAT++
find_package(oatpp          1.4.0 REQUIRED)

# A static oatpp is the Windows configuration. On Linux this library links the
# shared one, and the check is here because the failure is not a configure error:
# oatpp upstream builds **static** by default (`option(BUILD_SHARED_LIBS "Build
# shared libraries" OFF)` in the pinned 1.4.0's CMakeLists.txt), and linking that
# static, non-PIC oatpp into a DSO dies at link naming neither oatpp nor the flag:
#
#     /usr/bin/ld: /usr/local/lib/oatpp-1.4.0/liboatpp.a(Environment.cpp.o):
#       relocation R_X86_64_TPOFF32 against symbol
#       `_ZN5oatpp11Environment25m_threadLocalObjectsCountE' can not be used when
#       making a shared object; recompile with -fPIC
#     /usr/bin/ld: failed to set dynamic section sizes: bad value
#
# Every CI cell died that way on 2026-11-02 — all four configurations, both this
# repository's workflow and toffy's consumer cell — while every local build passed,
# because the local prefix has `liboatpp.so` and the CI installed `liboatpp.a`.
# It is not only a link-time nuisance: `boxes` links oatpp itself, so an embedded
# static copy would give one process two `oatpp::Environment`s — the object counters
# and component registries in the symbol above are exactly the state that must not
# be duplicated.
get_target_property(_oatpp_type oatpp::oatpp TYPE)
if (NOT WIN32 AND _oatpp_type STREQUAL "STATIC_LIBRARY")
    message(FATAL_ERROR
        "error: toffy_oatpp is a shared library and the oatpp it found is static "
        "(oatpp::oatpp TYPE=STATIC). Rebuild oatpp with -DBUILD_SHARED_LIBS=ON: "
        "a static oatpp cannot go into a DSO (TLS relocation error at link), and "
        "static is the Windows configuration, not a Linux option.")
endif()
message(STATUS "oatpp: ${_oatpp_type}")

include_directories(${oatpp_INCLUDE_DIRS})
link_directories(${oatpp_LIBRARIES_DIRS})

list(APPEND LIBS oatpp::oatpp  oatpp::oatpp-test)
message("OAT INC " ${oatpp_INCLUDE_DIRS})

# Numeric form, always defined. `option()` yields ON/OFF, and `-D…=ON` on a command
# line is not `1`: the preprocessor reads the token `ON` as an undefined identifier,
# so `#if TOFFYOATPP_WITH_SWAGGER` is false in a swagger-ON build. Measured — the
# first version of this block produced `-DTOFFYOATPP_WITH_SWAGGER=ON`, compiled the
# swagger component out of the default build, and still linked oatpp-swagger, so both
# configurations built and only `nm` could tell them apart. Same reason toffy's
# TOFFY_WITH_BTA is documented as "always defined, 0 or 1".
if (TOFFYOATPP_WITH_SWAGGER)
    set(TOFFYOATPP_WITH_SWAGGER_FLAG 1)
else()
    set(TOFFYOATPP_WITH_SWAGGER_FLAG 0)
endif()

if (TOFFYOATPP_WITH_SWAGGER)
    find_package(oatpp-swagger  1.4.0 REQUIRED)
    include_directories("${oatpp-swagger_INCLUDE_DIRS}")
    link_directories(${oatpp-swagger_LIBRARIES_DIRS})
    list(APPEND LIBS oatpp::oatpp-swagger)
    message("OAT INC " ${oatpp-swagger_INCLUDE_DIRS})

    add_definitions(
            ## define path to swagger-ui static resources folder
            -DOATPP_SWAGGER_RES_PATH="${oatpp-swagger_INCLUDE_DIRS}/../bin/oatpp-swagger/res"
    )
    # What the installed package config will say to look for. Substituted into
    # cmake/Config.cmake.in as a whole statement, because with swagger off the
    # version variable does not exist and `find_dependency(oatpp-swagger )` is a
    # consumer's confusing error waiting to happen, not a skipped dependency.
    set(TOFFY_OATPP_SWAGGER_FIND_DEP
        "find_dependency(oatpp-swagger ${oatpp-swagger_VERSION})")
else()
    # Not a soft failure: if a caller asked for swagger and it is off, the
    # configure says so once, here, rather than the application discovering that
    # /swagger/ui 404s in the field.
    set(TOFFY_OATPP_SWAGGER_FIND_DEP "# oatpp-swagger is not a dependency of this build")
    message(STATUS "swagger-ui: OFF — oatpp-swagger is not required, not linked and not declared")
endif()

# Now that the dependency versions are known, generate the package config from them.
#   * toffy_oatpp's config used to declare no dependency at all, so every consumer had
#     to repeat find_package(toffy <ver>) by hand -- and drift out of step with it.
#   * the version recorded is the one this library was compiled against, which with
#     toffy's full-version SOVERSION is the only version it can link to.
configure_package_config_file("cmake/Config.cmake.in"
    "${project_config}"
    INSTALL_DESTINATION "${INSTALL_CMAKE_DIR}"
)

################################################################################

# (a `list(APPEND DEFINITIONS -DEIGEN_DONT_VECTORIZE …)` used to sit here: never passed
#  to add_definitions, never read by anything. The same flags now arrive through
#  ${toffy_DEFINITIONS}, which is the one place they should be set.)

# BEFORE, and that is not cosmetic. toffy and toffy_oatpp install into the same
# prefix, and `${toffy_INCLUDE_DIRS}` above is that prefix — so a plain
# include_directories() here, at the end of the file, puts the *previously
# installed* copy of this project's own public headers ahead of the ones being
# edited. Measured: an edit to include/toffy_oatpp/webapi/appComponent.hpp was
# silently ignored — `flags.make` lists `-I <stage>/include` before
# `-I <src>/include`, the compile used the stale header, and the behaviour the
# edit was supposed to change did not change, with no warning anywhere. A
# project has to see its own headers first.
include_directories(BEFORE ${CMAKE_CURRENT_SOURCE_DIR}/api ${CMAKE_CURRENT_SOURCE_DIR}/include )

if(CMAKE_BUILD_TYPE MATCHES Release)
    message("RELEASE BUILD")
    add_definitions(-O2 -funroll-loops )
endif()

if(CMAKE_BUILD_TYPE MATCHES Debug)
    message("DEBUG BUILD")
    add_definitions(-Wall -ggdb -O0 )
    # add_definitions( -Weffc++ )
endif()


# ── P1-15: the installed library has to be able to find its own dependencies ────────
# Nothing downstream can repair this by setting its own rpath: `DT_RUNPATH` on an
# executable does not apply to the dependencies of its dependencies, so a consumer that
# configures cleanly still fails at load, and the only thing left to blame is the
# consumer.
#
# Measured on a project-native build (`cmake -S . -B b` with only prefix arguments, no
# driver flags — the staged copy could not be used for this because `image/build.sh`
# injects the very property that was missing):
#   * `readelf -d` of the installed `libtoffy_oatpp.so.0.1.0`: **zero** RUNPATH entries.
#   * `ldd` with an empty environment: `not found` for `liboatpp.so`, `liboatpp-test.so`
#     and `liboatpp-swagger.so` — three of them, while the files sit installed under
#     `/usr/local/lib/oatpp-1.4.0/`.
#   * and the part that was not loud at all: `libtoffy.so.2` resolved to
#     `/usr/local/lib/libtoffy.so.2`, a toffy built by somebody else on this machine,
#     not the one installed in the same directory. A `find_package(toffy_DIR)` check
#     passes, `ldd` prints no warning, and the process is running a library that has
#     nothing to do with the prefix it came from.
set(TOFFY_OATPP_RPATH "$ORIGIN:$ORIGIN/../lib")
foreach(_rpath_target oatpp::oatpp oatpp::oatpp-test oatpp::oatpp-swagger)
    if (TARGET ${_rpath_target})
        # Derived from the target, never a literal path: the expression resolves to
        # whatever directory the oatpp actually found lives in, so the same lines are
        # correct in CI, on the aarch64 target, and against a staging prefix.
        string(APPEND TOFFY_OATPP_RPATH ":$<TARGET_FILE_DIR:${_rpath_target}>")
    endif()
endforeach()
set(CMAKE_INSTALL_RPATH "${TOFFY_OATPP_RPATH}")
# Explicitly off. ON would append every link directory to the installed artifact,
# including the *build-time* prefix of toffy — an absolute path to a directory that
# survives neither the machine nor the experiment, which is the stale-staging failure
# this repository has already been bitten by once.
set(CMAKE_INSTALL_RPATH_USE_LINK_PATH OFF)
message(STATUS "install RPATH: ${TOFFY_OATPP_RPATH}")

add_subdirectory(src)

# The demo binary. `app/` holds exactly one target, `test_oatpp`, and it is the
# only thing in this repository that constructs a `toffy::Player` — every other
# consumer brings its own driver. It is also the only target that has broken on
# a toffy logging change: when toffy P2-17 replaced `boost::log::trivial::severity`
# with `toffy::log::level` in that constructor, the library and its tests kept
# building and this demo did not, so a consumer that never asks for the demo was
# failed by a build artefact it does not ship.
#
# `ENABLE_CLIENT` has been declared at the top of this file since the copy-paste
# that brought it here and read by nothing (measured: one occurrence, the
# `option()` itself). It is now the thing that decides, which is what its name
# already claimed, and it defaults ON so every existing build is unchanged.
if (${ENABLE_CLIENT})
    add_subdirectory(app)
else()
    message(STATUS "ENABLE_CLIENT=OFF: not building the test_oatpp demo")
endif()

if (BUILD_TESTS)
    # `enable_testing()` is what makes `add_test()` mean anything. Without it CMake
    # emits no `CTestTestfile.cmake`, and ctest then prints "No tests were found!!!"
    # and **exits 0** (measured, ctest 3.28). That last part is why this went unnoticed:
    # a CI step whose only job is to run the suite was green in this repository for as
    # long as the suite has existed, because there was nothing to run and zero tests is
    # not a failure code.
    enable_testing()
    add_subdirectory(tests)
else()
    message(STATUS "BUILD_TESTS=OFF: not building or registering the test suite")
endif()

# Installed headers. The BTA adapter controller header is excluded from a BTA-less
# install: it includes toffy/bta/*.hpp, which such a toffy does not ship, so
# installing it would hand a consumer a header it cannot compile — the same shape
# as toffy's own P0-5 (public headers pointing at a toffy that is not there),
# caught here before it ships rather than by a user. The DTO stays: it is pure
# oatpp and compiles either way.
if (TOFFYOATPP_WITH_BTA)
    install(DIRECTORY "include/" DESTINATION "include/")
else()
    install(DIRECTORY "include/" DESTINATION "include/"
            PATTERN "btaAdapterController.hpp" EXCLUDE)
endif()

install(
    TARGETS ${PROJECT_NAME}
    EXPORT ${targets_export_name} 
    LIBRARY
        # no `INCLUDES` here: CMake then reads the next token as the include-dir
        # argument and every consumer gets "${_IMPORT_PREFIX}/DESTINATION" in
        # INTERFACE_INCLUDE_DIRECTORIES — a path that does not exist. The real
        # INCLUDES DESTINATION is below. (Same bug as toffy's own export.)
        DESTINATION "${INSTALL_LIB_DIR}" COMPONENT library NAMELINK_SKIP
    ARCHIVE
        DESTINATION lib
    RUNTIME
        DESTINATION "${INSTALL_BIN_DIR}" COMPONENT bin
    INCLUDES
        DESTINATION "${INSTALL_INCLUDE_DIR}"
    #We create only the include folder. Our headers have a specfic folder hierarchy
    PUBLIC_HEADER
        DESTINATION "${INSTALL_INCLUDE_DIR}" COMPONENT headers
)

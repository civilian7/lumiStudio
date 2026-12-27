cmake_minimum_required(VERSION 3.20)
project(lumioracle VERSION 1.0.0 LANGUAGES C CXX)

# lumioracle.dll: the Oracle driver over OCI. win64 only. Built by ..\build.ps1.

# the sources are UTF-8 without BOM (Korean comments); MSVC would read them as the ANSI code page
if(MSVC)
    add_compile_options(/utf-8)
endif()

set(CMAKE_CXX_STANDARD 17)
# the static CRT, so that a computer without the Visual C++ runtime loads it: OCI frees what it allocates through its own handles
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

if(NOT CMAKE_SIZEOF_VOID_P EQUAL 8)
    message(FATAL_ERROR "lumioracle: x64 only (configure with -A x64)")
endif()

# Oracle Instant Client SDK 23.26 (headers + oci.lib), in this tree (third_party/instantclient-sdk/x64; where it came
#   from and its terms: the README.md and SDK_LICENSE there). Only the SDK is needed to build - oci.dll is delay-loaded
#   and comes from the Instant Client installed on the machine that runs it. ORACLE_OCI_DIR can point at another copy
#   (the folder that holds sdk/).
if(DEFINED ENV{ORACLE_OCI_DIR})
    file(TO_CMAKE_PATH "$ENV{ORACLE_OCI_DIR}" OCI_DIR)
else()
    set(OCI_DIR "${CMAKE_CURRENT_LIST_DIR}/third_party/instantclient-sdk/x64")
endif()
if(NOT EXISTS "${OCI_DIR}/sdk/include/oci.h" OR NOT EXISTS "${OCI_DIR}/sdk/lib/msvc/oci.lib")
    message(FATAL_ERROR "lumioracle: Oracle Instant Client SDK not found in '${OCI_DIR}' "
        "(see third_party/instantclient-sdk/README.md)")
endif()

add_library(lumioracle SHARED
    lumioracle.cpp
    lumioracle_meta.cpp
    lumioracle_lob.cpp
    lumioracle_util.cpp
    lumioracle.def
)

target_include_directories(lumioracle PRIVATE "${OCI_DIR}/sdk/include")
target_link_libraries(lumioracle PRIVATE "${OCI_DIR}/sdk/lib/msvc/oci.lib")
target_compile_definitions(lumioracle PRIVATE LUMI_ORACLE_EXPORTS)

# oci.dll delay-loaded: lumioracle.dll loads without an Instant Client; OCI binds at the first OCI call
if(MSVC)
    target_link_libraries(lumioracle PRIVATE delayimp)
    target_link_options(lumioracle PRIVATE "/DELAYLOAD:oci.dll")
endif()

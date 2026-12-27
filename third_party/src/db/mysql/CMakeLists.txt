cmake_minimum_required(VERSION 3.20)
project(lumimysql VERSION 1.0.0 LANGUAGES C CXX)

# lumimysql.dll: the MySQL / MariaDB driver over MariaDB Connector/C. win64 only. Built by ..\build.ps1.

# the sources are UTF-8 without BOM (Korean comments); MSVC would read them as the ANSI code page
if(MSVC)
    add_compile_options(/utf-8)
endif()

set(CMAKE_CXX_STANDARD 17)
# the static CRT, so that a computer without the Visual C++ runtime loads it: libmariadb.dll frees what it allocates (mysql_free_result, mysql_close)
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

if(NOT CMAKE_SIZEOF_VOID_P EQUAL 8)
    message(FATAL_ERROR "lumimysql: x64 only (configure with -A x64)")
endif()

# MariaDB Connector/C 3.4.11, prebuilt, in this tree (third_party/mariadb-connector-c/x64; where it came from: the
#   README.md there). MARIADB_CONNECTOR_DIR can point at another copy (the folder with include/ and lib/).
if(DEFINED ENV{MARIADB_CONNECTOR_DIR})
    file(TO_CMAKE_PATH "$ENV{MARIADB_CONNECTOR_DIR}" MARIADB_DIR)
else()
    set(MARIADB_DIR "${CMAKE_CURRENT_LIST_DIR}/third_party/mariadb-connector-c/x64")
endif()
if(NOT EXISTS "${MARIADB_DIR}/include/mysql.h" OR NOT EXISTS "${MARIADB_DIR}/lib/libmariadb.lib")
    message(FATAL_ERROR "lumimysql: MariaDB Connector/C not found in '${MARIADB_DIR}' "
        "(see third_party/mariadb-connector-c/README.md)")
endif()

add_library(lumimysql SHARED
    lumimysql.cpp
    lumimysql_meta.cpp
    lumimysql_util.cpp
    lumimysql.def
)

target_include_directories(lumimysql PRIVATE "${MARIADB_DIR}/include")
# ws2_32: setsockopt() on the connection's socket (the command timeout)
target_link_libraries(lumimysql PRIVATE "${MARIADB_DIR}/lib/libmariadb.lib" ws2_32)
target_compile_definitions(lumimysql PRIVATE LUMI_MYSQL_EXPORTS)

# At run time libmariadb.dll (Schannel, no OpenSSL) and the authentication plugin caching_sha2_password (lib/plugin)
# go beside lumimysql.dll - without it a MySQL 8.0+ server's default authentication fails with "Plugin ... could not be
# loaded". The other plugins (sha256_password, client_ed25519, parsec) are not shipped. ..\build.ps1 copies them.

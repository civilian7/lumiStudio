cmake_minimum_required(VERSION 3.20)
project(lumiodbc VERSION 1.0.0 LANGUAGES C CXX)

# lumiodbc.dll: the ODBC driver (any ODBC data source, SQL Server among them) over the Windows ODBC driver manager.
# win64 only. Built by ..\build.ps1.

# the sources are UTF-8 without BOM (Korean comments); MSVC would read them as the ANSI code page (C4819)
if(MSVC)
    add_compile_options(/utf-8)
endif()

set(CMAKE_CXX_STANDARD 17)
# the static CRT, so that a computer without the Visual C++ runtime loads it: the driver manager is given buffers of this DLL, never takes them over
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

if(NOT CMAKE_SIZEOF_VOID_P EQUAL 8)
    message(FATAL_ERROR "lumiodbc: x64 only (configure with -A x64)")
endif()

add_library(lumiodbc SHARED
    lumiodbc.cpp
    lumiodbc_meta.cpp
    lumiodbc_util.cpp
    lumiodbc.def
)

target_link_libraries(lumiodbc PRIVATE odbc32 odbccp32)
target_compile_definitions(lumiodbc PRIVATE LUMI_ODBC_EXPORTS)

# not part of the driver: tests\db\odbc_connection_string.py builds and runs it
add_executable(connection_string_test EXCLUDE_FROM_ALL connection_string_test.cpp lumiodbc_util.cpp)
target_link_libraries(connection_string_test PRIVATE odbc32)

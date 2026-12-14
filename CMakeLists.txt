cmake_minimum_required(VERSION 3.12)
set(PROJ_NAME SIMPLE_CQ)
project(${PROJ_NAME})
set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

include_directories(AFTER ${PROJECT_SOURCE_DIR}/src)
include_directories(AFTER ${PROJECT_SOURCE_DIR}/3rd-party)

# mimalloc：src/CMakeLists.txt 里是 find_package(mimalloc CONFIG REQUIRED)，必须能找到。
# 官方通道是 vcpkg（vcpkg.json + CMakePresets.json 的 toolchainFile），但本机没有 vcpkg 目录，
# 所以把 conda-forge 的预编译包放在 3rd-party/mimalloc（Library\include / lib / bin / lib\cmake\mimalloc），
# 这里把它加进搜索前缀；命令行显式给了 -DCMAKE_PREFIX_PATH 或装了 vcpkg 时以那些为准。
list(APPEND CMAKE_PREFIX_PATH "${PROJECT_SOURCE_DIR}/3rd-party/mimalloc/Library")

set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${PROJECT_SOURCE_DIR}/bin)
set(CMAKE_ARCHIVE_OUTPUT_DIRECTORY ${PROJECT_SOURCE_DIR}/bin)
set(CMAKE_LIBRARY_OUTPUT_DIRECTORY ${PROJECT_SOURCE_DIR}/bin)

add_definitions(-D__PROJECT_ROOT_PATH="${PROJECT_SOURCE_DIR}")
# add_definitions(-D__ENABLE_PROFILE)

if(MSVC)
  string(APPEND CMAKE_CXX_FLAGS " /permissive- /Zc:__cplusplus /utf-8 ")
  add_definitions(-D_SILENCE_CXX17_ITERATOR_BASE_CLASS_DEPRECATION_WARNING)
endif()

# if(MSVC)
#   string(APPEND CMAKE_CXX_FLAGS " /MT ")
# else()
#   message(FATAL_ERROR "Only MSVC is supported")
# endif()

add_subdirectory(src)
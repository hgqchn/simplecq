# =============================================================================
#  【模板】原子模型 CMakeLists.txt
# =============================================================================
#  本文件是模板，不要在 models\ 根目录直接 cmake。
#  用 models\new_model.ps1 生成新模型目录（会自动复制本文件并替换 {{MODEL_NAME}}）：
#
#      powershell -ExecutionPolicy Bypass -File D:\simplecq\models\new_model.ps1 -Name my_model
#
#  或手动：把本文件复制到 models\<模型名>\CMakeLists.txt，替换全部 {{MODEL_NAME}}。
#
#  生成后的模型目录结构：
#      models\<模型名>\
#      ├── bin\            仿真运行所需的二进制与配置文件（构建产物直接落这里）
#      ├── src\            源码
#      ├── build\          CMake 构建目录（cmake -S . -B build 生成）
#      ├── CMakeLists.txt  本文件（已替换占位符）
#      └── README.md       模型说明
#
#  构建：
#      cd D:\simplecq\models\<模型名>
#      cmake -S . -B build -G "Visual Studio 17 2022" -A x64
#      cmake --build build --target <模型名> --config Release
# =============================================================================

cmake_minimum_required(VERSION 3.12)

set(MODEL_NAME "{{MODEL_NAME}}")
if(MODEL_NAME MATCHES "\\{\\{")
    message(FATAL_ERROR
        "[models] 这是模板文件，占位符 {{MODEL_NAME}} 尚未替换。\n"
        "        请用 new_model.ps1 生成模型目录，或复制本文件到 models\\<模型名>\\CMakeLists.txt 后替换占位符。")
endif()

project(${MODEL_NAME} CXX)

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

if(MSVC)
    string(APPEND CMAKE_CXX_FLAGS " /permissive- /Zc:__cplusplus /utf-8 ")
endif()

# 引擎接口头 csmodel_base.h（仓库 src\）
get_filename_component(SIMPLECQ_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../.." ABSOLUTE)
include_directories(${SIMPLECQ_ROOT}/src)

# 产物目录：本模型的 bin\（与 src\、build\ 同级；Release 直接落在 bin\，不生成 Release\ 子目录）
set(MODEL_BIN_DIR ${CMAKE_CURRENT_SOURCE_DIR}/bin)

# ---------------------------------------------------------------------------
#  目标定义
#  - 目标名 = DLL 名 = 模型名。new_model.ps1 生成的 src\<模型名>_export.h 依赖 CMake 自动定义的
#    <目标名>_EXPORTS 来决定 dllexport / dllimport，所以**目标名必须与模型名一致**，改名会导致
#    导出宏退化成 dllimport（链接错误 / 导出表里没有 CreateModelObject 与 DestroyMemory）。
#  - 源码列表写 src\ 下的相对路径；文件多时可用 file(GLOB_RECURSE ...)，但新增文件后
#    必须重新执行一次 cmake -S . -B build。
#  - 有额外依赖（第三方头 / GDAL / 不同 C++ 标准）时写在本文件里，不影响别的模型。
#    完整范例见 models\car_phy\CMakeLists.txt。
# ---------------------------------------------------------------------------
add_library(${MODEL_NAME} SHARED src/${MODEL_NAME}_driver.cpp)

set_target_properties(${MODEL_NAME} PROPERTIES
    LIBRARY_OUTPUT_DIRECTORY ${MODEL_BIN_DIR}
    LIBRARY_OUTPUT_DIRECTORY_RELEASE ${MODEL_BIN_DIR}
    RUNTIME_OUTPUT_DIRECTORY ${MODEL_BIN_DIR}
    RUNTIME_OUTPUT_DIRECTORY_RELEASE ${MODEL_BIN_DIR})

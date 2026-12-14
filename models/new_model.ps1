<#
.SYNOPSIS
    在 models\ 下新建一个原子模型开发文件夹。

.DESCRIPTION
    生成的目录结构：
        models\<Name>\
        ├── bin\            仿真运行所需的二进制与配置文件（构建产物直接输出到这里）
        ├── src\            源码（含一份可编译的最小骨架 <Name>_driver.cpp）
        ├── build\          CMake 构建目录（首次 cmake -S . -B build 时生成）
        ├── CMakeLists.txt  由 models\CMakeLists.txt 模板复制并替换 {{MODEL_NAME}}
        └── README.md       模型说明

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File D:\simplecq\models\new_model.ps1 -Name car_sensor -Description "车辆传感器模型"

.EXAMPLE
    pwsh ./new_model.ps1 -Name uav_move
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Name,

    [string]$Description = '（在此填写这个模型的作用）',

    # 目录已存在时是否覆盖模板生成的文件（bin\、src\ 里已有的其它文件不会被删除）
    [switch]$Force
)

$ErrorActionPreference = 'Stop'

# 脚本所在目录 = models\
$root = Split-Path -Parent $MyInvocation.MyCommand.Path

if ($Name -notmatch '^[A-Za-z][A-Za-z0-9_]*$') {
    throw "模型名只能由字母、数字、下划线组成，且必须以字母开头：$Name"
}

$dir = Join-Path $root $Name
if (Test-Path $dir) {
    if (-not $Force) {
        throw "目录已存在：$dir（要重写模板生成的文件请加 -Force）"
    }
    Write-Host "目录已存在，按 -Force 重写模板文件：$dir"
}

New-Item -ItemType Directory -Force -Path (Join-Path $dir 'bin') | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $dir 'src') | Out-Null

$cmakeTpl = Join-Path $root 'CMakeLists.txt'
$driverTpl = Join-Path $root 'driver.cpp.template'
$exportTpl = Join-Path $root 'export.h.template'
foreach ($f in @($cmakeTpl, $driverTpl, $exportTpl)) {
    if (-not (Test-Path $f)) { throw "缺少模板文件：$f" }
}

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$nameUpper = $Name.ToUpperInvariant()

function Write-Template {
    param([string]$TemplatePath, [string]$TargetPath, [switch]$SkipIfExists)
    if ($SkipIfExists -and (Test-Path $TargetPath)) {
        Write-Host "  跳过（已存在）：$TargetPath"
        return
    }
    $text = [System.IO.File]::ReadAllText($TemplatePath)
    $text = $text.Replace('{{MODEL_NAME_UPPER}}', $nameUpper).Replace('{{MODEL_NAME}}', $Name).Replace('{{DESCRIPTION}}', $Description)
    [System.IO.File]::WriteAllText($TargetPath, $text, $utf8NoBom)
    Write-Host "  已生成：$TargetPath"
}

# 1) CMakeLists.txt（模板占位符已替换，可直接 cmake -S . -B build）
Write-Template -TemplatePath $cmakeTpl -TargetPath (Join-Path $dir 'CMakeLists.txt')

# 2) 导出宏头文件 src\<Name>_export.h（CMake 自动定义 <目标名>_EXPORTS，宏据此选 dllexport / dllimport）
Write-Template -TemplatePath $exportTpl -TargetPath (Join-Path $dir ("src\{0}_export.h" -f $Name)) -SkipIfExists:(-not $Force)

# 3) 最小骨架源码 src\<Name>_driver.cpp（已用上面的导出宏导出 CreateModelObject / DestroyMemory）
Write-Template -TemplatePath $driverTpl -TargetPath (Join-Path $dir ("src\{0}_driver.cpp" -f $Name)) -SkipIfExists:(-not $Force)

# 3) 说明文件
$readmeTpl = @'
# {{MODEL_NAME}} —— （模型名）

{{DESCRIPTION}}

## 目录

| 路径 | 内容 |
|---|---|
| `bin\` | 仿真运行所需的二进制与配置文件（构建产物直接输出到这里） |
| `src\` | 源码：`{{MODEL_NAME}}_driver.cpp`（模型实现 + 两个导出函数）、`{{MODEL_NAME}}_export.h`（导出宏） |
| `build\` | CMake 构建目录（由 `cmake -S . -B build` 生成，不入库） |
| `CMakeLists.txt` | 本模型独立工程，产物输出到 `bin\` |

## 构建

```powershell
cd D:\simplecq\models\{{MODEL_NAME}}
cmake -S . -B build -G "Visual Studio 17 2022" -A x64
cmake --build build --target {{MODEL_NAME}} --config Release
```

产物：`bin\{{MODEL_NAME}}.dll`。改动 `CMakeLists.txt` 或新增源文件后要重新执行一次 `cmake -S . -B build`。

导出：`src\{{MODEL_NAME}}_export.h` 提供 `{{MODEL_NAME_UPPER}}_EXPORT` 宏，`CreateModelObject` / `DestroyMemory` 用它导出。
**CMake 目标名必须保持 `{{MODEL_NAME}}`**——CMake 才会自动定义 `{{MODEL_NAME}}_EXPORTS`，宏才会走 `dllexport`；
改名后宏会退化成 `dllimport`，表现为链接错误或导出表里没有这两个符号。

## 输入 / 输出

- 初始化参数（`assemble.yml` 的 `init_convert` 或想定的 `init_value` 传入）：待补充
- 输入（`input_convert`）：待补充
- 输出（`output_convert`）：待补充

## 已知限制

- 待补充
'@
$readmePath = Join-Path $dir 'README.md'
if ((Test-Path $readmePath) -and -not $Force) {
    Write-Host "  跳过（已存在）：$readmePath"
} else {
    $text = $readmeTpl.Replace('{{MODEL_NAME_UPPER}}', $nameUpper).Replace('{{MODEL_NAME}}', $Name).Replace('{{DESCRIPTION}}', $Description)
    [System.IO.File]::WriteAllText($readmePath, $text, $utf8NoBom)
    Write-Host "  已生成：$readmePath"
}

Write-Host ''
Write-Host "原子模型目录已就绪：$dir"
Write-Host '下一步：'
Write-Host "  cd `"$dir`""
Write-Host '  cmake -S . -B build -G "Visual Studio 17 2022" -A x64'
Write-Host "  cmake --build build --target $Name --config Release"
Write-Host '然后在 models\assembled_models\<组合模型>\assemble.yml 里用正斜杠绝对路径引用：'
Write-Host "  dll_name: `"D:/simplecq/models/$Name/bin/$Name.dll`""

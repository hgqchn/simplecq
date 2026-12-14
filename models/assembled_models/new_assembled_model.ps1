<#
.SYNOPSIS
    在 models\assembled_models\ 下新建一个组合模型文件夹。

.DESCRIPTION
    生成的目录：
        models\assembled_models\<Name>\
        ├── mymodel.dll     组合模型 DLL（引擎只看想定里的 dll_path，文件名不固定）
        └── assemble.yml    组合关系描述（文件名硬编码，必须与 mymodel.dll 同目录）

    之后必须手工编辑 assemble.yml：
        - models[].dll_name 写【正斜杠绝对路径】，指向原子模型的 bin\，例如
              dll_name: "D:/simplecq/models/car_phy/bin/CarPhyModel.dll"
        - init_convert / input_convert / output_convert 的字段名与原子模型实际收发字段逐个对齐
      写完对照 AGENTS.md「组合关系」一节核对。

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File D:\simplecq\models\assembled_models\new_assembled_model.ps1 -Name car_2v2

.EXAMPLE
    pwsh ./new_assembled_model.ps1 -Name uav_assembled -Force
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Name,

    # 目录已存在时是否覆盖 mymodel.dll 与 assemble.yml
    [switch]$Force
)

$ErrorActionPreference = 'Stop'

# 脚本所在目录 = models\assembled_models\
$root = Split-Path -Parent $MyInvocation.MyCommand.Path

if ($Name -notmatch '^[A-Za-z][A-Za-z0-9_]*$') {
    throw "组合模型名只能由字母、数字、下划线组成，且必须以字母开头：$Name"
}

$dir = Join-Path $root $Name
if (Test-Path $dir) {
    if (-not $Force) {
        throw "目录已存在：$dir（要覆盖 mymodel.dll / assemble.yml 请加 -Force）"
    }
    Write-Host "目录已存在，按 -Force 覆盖模板文件：$dir"
}

New-Item -ItemType Directory -Force -Path $dir | Out-Null

foreach ($file in @('mymodel.dll', 'assemble.yml')) {
    $src = Join-Path $root $file
    if (-not (Test-Path $src)) { throw "缺少模板文件：$src" }
    $dst = Join-Path $dir $file
    if ((Test-Path $dst) -and -not $Force) {
        Write-Host "  跳过（已存在）：$dst"
        continue
    }
    Copy-Item $src $dst -Force
    Write-Host "  已复制：$dst"
}

$dllPath = (Join-Path $dir 'mymodel.dll') -replace '\\', '/'

Write-Host ''
Write-Host "组合模型目录已就绪：$dir"
Write-Host '下一步：'
Write-Host "  1) 编辑 $dir\assemble.yml：dll_name 写正斜杠绝对路径，指向原子模型的 bin\"
Write-Host '  2) 在想定 yml 里引用：'
Write-Host "       dll_path: `"$dllPath`""
Write-Host '  3) 对照 AGENTS.md「组合关系」一节核对 assemble.yml'

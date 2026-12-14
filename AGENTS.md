# agents 说明

仓库目录约定，以及两类 yml 的校验规则。校验规则提取自原内置助手 `agent/`（2026-12-14 已删除），现作为写想定 / 组合模型配置与排查报错时的核对清单。

## 一、yml 校验规则

严重级别 `ERROR` / `WARN`。按文件名判断类型：含 `assemble`（或拼错的 `assamble`）按组合关系核对，`scene*` 及其它 yml 按交互关系核对。

### 1.1 `scene*.yml`（交互关系）

顶层必须是 mapping，含 `model_types`、`models`、`topics` 三个 list。

| 位置                                   | 规则                                                 | 级别           |
| ------------------------------------ | -------------------------------------------------- | ------------ |
| `model_types[i]`                     | 必须是 mapping                                        | ERROR        |
| `model_types[i].model_type_name`     | 必须是 string，不可重复                                    | ERROR        |
| `model_types[i].dll_path`            | 必须是 string；路径不存在只提醒                                | ERROR / WARN |
| `model_types[i].output_movable`      | 必须是 bool                                           | ERROR        |
| `models[i].model_type`               | 必须是 string，且必须在 `model_types` 中定义过                 | ERROR        |
| `models[i].side_id`、`models[i].id`   | 必须是 int                                            | ERROR        |
| `models[i].init_value`               | 必须是 string；不含 `<c>...</c>` 时提醒                     | ERROR / WARN |
| `topics[i].from`                     | 必须是 string；不在 `model_types` 且不是 `root` 时提醒         | ERROR / WARN |
| `topics[i].members[j]`               | 必须是 string；重复项提醒                                   | ERROR / WARN |
| `topics[i].subscribers[j].to`        | 规则同 `from`                                         | ERROR / WARN |
| `name_convert[i]`                    | 空条目（多写了一个 `-`）提醒                                   | WARN         |
| `name_convert[i]`                    | `name` 与 `src_name` / `dst_name` 不能同时出现            | ERROR        |
| `name_convert[i]`                    | 必须有 `name`，或同时有 `src_name` + `dst_name`（均为 string） | ERROR        |
| `name_convert[i].name` / `.src_name` | 不在同 topic 的 `members` 中时提醒                         | WARN         |

### 1.2 `assemble.yml`（组合关系）

顶层必须是 mapping，含 `config`、`models`、`init_convert`、`input_convert`、`output_convert`。

| 位置                                         | 规则                                                                                  | 级别           |
| ------------------------------------------ | ----------------------------------------------------------------------------------- | ------------ |
| `config`                                   | 必须是 mapping                                                                         | ERROR        |
| `config.profile`                           | string；路径不存在提醒                                                                      | ERROR / WARN |
| `config.restart_key`、`config.side_filter`  | 必须是 string                                                                          | ERROR        |
| `models[i].dll_name`                       | 必须是 string；路径不存在提醒                                                                  | ERROR / WARN |
| `models[i].model_name`                     | 必须是 string；重名提醒                                                                     | ERROR / WARN |
| `models[i].output_movable`                 | 必须是 bool                                                                            | ERROR        |
| `output_convert[i]`                        | 必须有 `from`（只写 `from` 表示声明标准输出字段，`from` + `to` 表示字段映射）                               | ERROR        |
| `output_convert[i].from` / `.to`           | 不在 `models[].model_name` 中时提醒                                                       | WARN         |
| `init_convert[i].to`、`input_convert[i].to` | 必须是 string；不在 `models[].model_name` 中时提醒                                            | ERROR / WARN |
| 各 section 的 `values[i]`                    | 与 scene 的 `name_convert` 同规则（`name` 与 `src_name` / `dst_name` 互斥、二者必居其一、类型为 string） | ERROR / WARN |

### 1.3 报错排查线索（按关键字）

按关键字对照下表定位问题；一条都不命中时先补齐上下文（完整日志含路径 / 行号 / 调用栈，并确认卡在 load scene、load dll、run 还是训练 step/reset）。

| 命中关键字                                                                                                             | 判定                 | 排查要点                                                                                                                   |
| ----------------------------------------------------------------------------------------------------------------- | ------------------ | ---------------------------------------------------------------------------------------------------------------------- |
| `yaml::`、`ParserException`、`bad conversion`、`yaml-cpp`、`could not find expected`、`mapping values are not allowed` | YAML 配置解析失败        | 看报错指向的文件与行号；检查 `-` 对齐、字符串引号、冒号后空格；再对照 §1.1 / §1.2 核对一遍                                                            |
| `LoadLibrary`、`dlopen`、`cannot open`、`could not load`、`The specified module could not be found`、`.dll`            | 动态库加载失败            | `dll_path` / `dll_name` 是否写错 Debug/Release；用 Dependencies / dumpbin 查缺失依赖；确认 `yaml.dll`、`mimalloc*.dll` 等运行时依赖目录在 PATH |
| `Address already in use`、`10048`、`bind`、`EADDRINUSE`                                                              | Agent socket 端口被占用 | 核对 scene 中 agent 的 `<port>` 是否与现有进程冲突；换端口并保证引擎侧与 Python 侧一致                                                            |
| `connection refused`、`10061`、`connect`、`timed out`、`timeout`                                                      | 连接失败               | 端口是否一致、启动先后顺序、host 是否 localhost、跨机时的防火墙                                                                                |
| `SyntaxError` / `NameError` 且含 `eval(`                                                                            | Python 侧解析失败       | `gym_interface.Agent._recv()` 用 `eval()` 解析引擎回传字符串；建议打印原始字符串并改用 JSON + `json.loads()`                                  |
| `KeyError`                                                                                                        | 字段缺失               | 对照 §1.1 核对 members 与 name_convert 一致性；对照模型 `GetOutput` 实际输出字段；检查 Python 侧 `parse_Output` 是否假设了必存在的 key          |


## 二、仓库目录约定

```
D:\simplecq\
├── bin\Release\         引擎 tinycq.exe、agent.dll，以及 GDAL 与其依赖（必须与 exe 同目录）
├── src\                 引擎源码；csmodel_base.h 为模型接口基类
├── 3rd-party\           随仓库提供的 Taskflow、yaml-cpp、RapidXML 源码
├── models\              模型开发根目录：源码 + 说明 + 仿真运行文件都在这里
│   ├── CMakeLists.txt        【模板】原子模型工程（占位符 {{MODEL_NAME}}）
│   ├── driver.cpp.template   【模板】最小骨架源码
│   ├── mymodel.dll           【模板】组合模型 DLL
│   ├── assemble.yml          【模板】组合关系描述
│   ├── new_model.ps1         脚本：新建一个原子模型开发文件夹
│   ├── car_phy\              原子模型：车辆物理模型（CarPhyModel.dll）
│   ├── car_rule\             原子模型：车辆规则行为模型（rule.dll）
│   ├── car_move\             原子模型：车辆简单移动行为模型（combat.dll）
│   └── assembled_models\     组合模型，一个子文件夹一个组合模型
│       ├── mymodel.dll       【模板】组合模型 DLL
│       ├── assemble.yml      【模板】组合关系描述
│       ├── new_assembled_model.ps1   脚本：新建一个组合模型文件夹
│       ├── car\              接线：car_phy + car_move
│       └── car_rule\         接线：car_phy + car_rule
├── experiments\<名字>\  具体实验：一个实验一个子目录（想定 yml + run_*.bat + logs\，可选 README）
├── config_examples\     上游原始想定与模型描述文件（示例，未改动）
├── docs\                本机说明文档
└── scripts\             训练脚本（ipynb）
```

每个原子模型文件夹（`models\<模型名>\`）固定长这样：

```
models\<模型名>\
├── bin\             仿真运行所需的二进制与配置文件（构建产物直接输出到这里）
├── src\             源码
├── build\           CMake 构建目录（cmake -S . -B build 生成，不入库）
├── CMakeLists.txt   本模型独立工程，只描述自己那个目标
└── README.md        说明该模型的作用、构建命令、输入输出字段
```

约定要点：

1. **一个原子模型一个文件夹，源码与产物同目录**：`models\<模型名>\` 下 `bin\`（运行文件）、`src\`（源码）、`build\`（构建目录）、`CMakeLists.txt`、`README.md` 同级。每个模型是**独立 CMake 工程**：`cmake -S . -B build -G "Visual Studio 17 2022" -A x64` → `cmake --build build --target <目标名> --config Release`，产物直接落在自己的 `bin\`（不生成 `Release\` 子目录），不写死绝对路径。原 `models_src\` 已于 2026-12-14 合并进 `models\` 并删除（备份在 `.backup\20261214-models-merge\`）。
2. **新增原子模型**：用脚本，不要手建目录——
   `powershell -ExecutionPolicy Bypass -File D:\simplecq\models\new_model.ps1 -Name <模型名> [-Description "..."]`
   它会建 `bin\` / `src\`，复制 `CMakeLists.txt` 模板并替换 `{{MODEL_NAME}}`，生成 `src\<模型名>_driver.cpp` 骨架和 `README.md`。
3. **组合模型**：`models\assembled_models\<组合名>\`，里面只有 `mymodel.dll` + `assemble.yml`。新建用
   `powershell -ExecutionPolicy Bypass -File D:\simplecq\models\assembled_models\new_assembled_model.ps1 -Name <组合名>`。
4. **组合模型配置**：`assemble.yml` 文件名硬编码，且必须与该组合模型 DLL 同目录（路径 = 该 DLL 运行时所在目录 + `assemble.yml`）。
5. **子模型路径**：`assemble.yml` 的子模型 `dll_name` 写**正斜杠绝对路径**，指向原子模型的 `bin\`，如 `"D:/simplecq/models/car_phy/bin/CarPhyModel.dll"`。
6. **想定里的模型路径**：`dll_path` 写绝对路径，指向 `models\assembled_models\<组合名>\mymodel.dll`；模型本体留在 `models\` 下，不复制进实验目录；模型自己读取的配置文件（平台不解析，由模型在 `Init` 里自己读，例如 `car.xml`）同样写绝对路径，位于对应原子模型的 `bin\`。
7. **`experiments\` 用于存放具体实验**：一个实验一个子目录，自带想定 yml、启动脚本、说明和 `logs\`；脚本用相对路径 `..\..\bin\Release\tinycq.exe` 启动引擎，想定、日志、`engine.ini` 都落在实验目录内。实验目录只放"这一次怎么跑"的东西，模型本体与组合模型留在 `models\` 下，不复制进来（见第 6 条）。
8. **引擎启动位置**：引擎必须从 `bin\Release\tinycq.exe` 启动，因为组合模型依赖的运行时库在 exe 目录。
9. **目录名与 DLL 名的对应**（历史 DLL 名保持不变，改名要同步改 `assemble.yml`）：

   | 目录 | 目标名 / DLL | 说明 |
   |---|---|---|
   | `models\car_phy\` | `CarPhyModel` / `CarPhyModel.dll` | 车辆物理模型；`bin\` 里还有 `car.xml` |
   | `models\car_rule\` | `rule` / `rule.dll` | 车辆规则行为模型 |
   | `models\car_move\` | `combat` / `combat.dll` | 车辆简单移动行为模型（指令驱动） |

10. **车辆物理模型构建**：`models\car_phy\CMakeLists.txt` 的 `CarPhyModel` 目标依赖 GDAL，用 `-DGDAL_ROOT=<前缀>` 指定安装位置（默认 conda SR 环境的 `Library`）；找不到 GDAL 时只跳过该目标。目标名必须是 `CarPhyModel`——CMake 靠它自动定义 `CarPhyModel_EXPORTS`，`CarPhyModel_export.h` 据此决定 dllexport / dllimport。源码用 `file(GLOB_RECURSE)` 收集，新增 `.cpp` 后要重新 `cmake -S . -B build`。
11. **模板文件不要直接用**：`models\CMakeLists.txt` 是模板，在 `models\` 根目录直接 `cmake` 会因占位符未替换而 `FATAL_ERROR`；`models\assemble.yml` 与 `models\assembled_models\assemble.yml` 同理，是给脚本复制用的。

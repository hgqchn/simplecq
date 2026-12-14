# SimpleCQ 完整说明（合并版）

> 本文件由仓库内原有文档合并而成。**原文档已在合并后删除**：
>
> | 已合并并删除的原文档 | 内容 |
> |---|---|
> | `readme.md`、`README_zh.md` | 上游项目概述、运行时架构、构建与控制台用法 |
> | `doc/README_Detailed.md` | 引擎详细说明、组合模型描述文件、性能分析 |
> | `doc/SimpleCQ .md`（+ `doc/image.png`） | 源码文件逐个说明 |
> | `docs/01-部署与使用.md` | 本机部署、目录结构、缺失 DLL、源码构建实测 |
> | `docs/04-模型加载机制与目录约定.md` | 模型加载链路、路径写法实测、报错对照 |
> | `docs/README.md` | 本机文档索引 |
> | `experiments/README.md`、`experiments/*/README.md` | 三个车辆实验的接线、实测结果与已知限制 |
>
> 仍在使用的文档：`AGENTS.md`（两类 yml 的校验规则与仓库目录约定）、`docs/开发新模型.md`。
>
> 合并时补入了 2026-12-14 现状核对结果（mimalloc 依赖位置、模型目录布局等）。
> 开发新模型见 [docs/开发新模型.md](docs/开发新模型.md)。

---

## 0. 相对上游的改动

本仓库是 [NanaGlutamate/simplecq](https://github.com/NanaGlutamate/simplecq) 的 fork，基线为上游 master `821a9ef`（2026-06-23）。相对上游的改动集中在**文档、本机依赖适配与模型开发脚手架**，引擎核心逻辑（`src/engine/`、`src/model.cpp`、`src/dllop.cpp` 等）未改。

| 类别 | 改动 |
|---|---|
| 修改（3） | `src/config.hpp`（修 bug，见下）、`CMakeLists.txt`（mimalloc 搜索前缀）、`.gitignore`（重写） |
| 新增 | `AGENTS.md`、`README.md`、`docs/开发新模型.md`、`models/` 脚手架（9 个文件）、`3rd-party/mimalloc/`（17 个文件） |
| 重命名 | `config/` → `config_examples/`（16 个文件，内容未改） |
| 删除 | `agent/`（15）、`doc/`（3）、`readme.md`、`README_zh/ja/ko.md`、`.github/workflows/compile.yml`、`.vscode/settings.json` |

三处修改的具体内容：

- **`src/config.hpp` 修 bug**：`syncWithFile()` 解析 `key=value` 时，修剪 `value` 误用了 `key` 的长度（`value.substr(0, key.find_last_not_of(' ') + 1)`），会把 value 截断成 key 的长度。改为各自独立 trim，并跳过不含 `=` 的行（原来会越界取 `substr`）。
- **`CMakeLists.txt`**：新增 `list(APPEND CMAKE_PREFIX_PATH "${PROJECT_SOURCE_DIR}/3rd-party/mimalloc/Library")`。`src/CMakeLists.txt` 里是 `find_package(mimalloc CONFIG REQUIRED)`，找不到直接配置失败；官方通道是 vcpkg，本机没有 vcpkg 目录，所以把 conda-forge 的预编译包放进 `3rd-party/mimalloc`（见 §11.1）。
- **`.gitignore`**：从 18 行重写为 10 段，忽略构建产物、具体模型开发目录、实验目录与本地备份，并对 `3rd-party/mimalloc` 与 `models/` 下的模板 DLL 做白名单（见 §3）。

**已从上游移除的两项基础设施**：GitHub Actions 工作流 `.github/workflows/compile.yml`（`windows-latest` + vcpkg 编译测试）与 `.vscode/settings.json`。需要时从上游重新取回即可。

---

## 1. 项目概述

SimpleCQ 是一个面向计算机生成兵力（CGF）行为训练的深度强化学习仿真框架，是 CQ-Sim（CQSIM 平台）的简化替代品，用 C++23 写的**单进程**仿真引擎。作者自述特点：simple（只保留必要功能）、tiny（核心 2 个主类）、easy-to-debug（单进程，不需要 MongoDB / Nginx 等服务）、fast（测试用例下比 CQSim 快约 20 倍）。

三个组成部分：

| 组件 | 产物 | 作用 |
|---|---|---|
| sim controller | `tinycq.exe` | 主程序，加载 yml 想定、推进帧 |
| assembled model | `mymodel.dll` | 组合模型，把多个原子模型 DLL 组合成一个逻辑模型，支持模型级重启 |
| agent model | `agent.dll` | 代理模型，通过 socket 与 Python 训练环境通信 |

框架能力：

- 基于 Taskflow 的帧调度替代固定串行模型循环。
- 主题路由解耦模型输出、消息转换和目标输入。
- 双缓冲主题交换保证确定性的帧语义。
- 动态模型的创建与清理被纳入帧任务图。
- 异步 rollout worker 与类 Gym 代理接口支持高吞吐强化学习采样。
- 交替自博弈 runner 支持对抗策略训练。
- `output_movable` 在模型所有权安全时支持移动语义传输，减少输出数据拷贝。

### 与 CQSIM 平台的关系

| 方面 | CQSIM 2.2.1 | SimpleCQ |
|---|---|---|
| 架构 | 多服务（MongoDB、Nginx、仿真引擎、网页） | 单进程可执行文件 |
| 操作方式 | 建模工具 + 行为建模工具 + 运控工具 + 网页 | 命令行 REPL |
| 想定格式 | 平台资源与 XML | YAML |
| 组合模型 | 平台组合模型 | `mymodel.dll`，额外支持模型级重启 |
| 用途定位 | 完整的仿真平台 | 强化学习训练与快速调试 |

两者模型接口不同，**模型代码不能直接互换**。

### 部署信息

- 上游仓库：https://github.com/NanaGlutamate/simplecq （MIT License，见 `LICENSE`）
- 本仓库（fork）：https://github.com/hgqchn/simplecq ，默认分支 `main`，基线为上游 master `821a9ef`
- 部署日期：2026-12-14，克隆上游 master 分支（最近提交 2026-06-23）
- 预编译产物：Release v0.1.0 `products.zip`
  - https://github.com/NanaGlutamate/simplecq/releases/download/v0.1.0/products.zip
  - SHA256：`8509b84f4eea061a54ae05846be49fd23c6b0a3615a3918492d22d80db4b19aa`（已与 Release 摘要核对一致）

---

## 2. 运行时架构

引擎每一帧按以下因果顺序推进（`src/engine/executionengine.hpp`）：

1. 每个模型通过 `GetOutput` 发布输出。
2. 主题规则检查输出是否包含所需成员（`members` 全部满足才收集）。
3. 主题数据被转换（`name_convert`）并收集到订阅者。
4. 主题缓冲区交换（双缓冲），使所有模型读取同一帧对齐后的输入。
5. 目标模型通过 `SetInput` 接收数据。
6. 模型通过 `Tick(dt)` 推进状态。
7. 回调请求的动态模型被创建，失效模型在过期窗口后清理。

`ExecutionEngine::buildGraph()` 把整帧流程编译为 Taskflow DAG，`run(times)` 复用该 DAG 执行多帧并统计 FPS。

因此有两个必须记住的时序事实：

- **数据晚一帧**：模型在 `Tick` 之后才在下一帧的 `GetOutput` 里发布，订阅者拿到的永远是上一帧的结果。
- **同批到达**：`SetInput` 收到的 map 只包含该主题声明的字段。逻辑上必须同时生效的字段必须放进同一个主题（`CarPhyModel` 的 `EntityInfo` / `scannedInfo` 就是这样处理的）。

---

## 3. 目录结构

### 3.1 入库内容

```
simplecq\
├── src\                 引擎与模型源码（tinycq.cpp / model.cpp / agent.cpp / engine\ / csmodel_base.h），34 个文件
├── 3rd-party\           taskflow、yaml-cpp、rapidxml-1.13（源码）+ mimalloc（conda-forge 预编译包，见 §11.1）
├── config_examples\     上游原始想定与模型描述文件（内容未改动，仅由 config\ 改名）
├── models\              模型开发脚手架：模板 + 脚本（不含具体模型，见 §3.2）
│   ├── CMakeLists.txt              【模板】原子模型工程（占位符 {{MODEL_NAME}}）
│   ├── driver.cpp.template         【模板】最小骨架源码
│   ├── export.h.template           【模板】导出宏头（按 <目标名>_EXPORTS 选 dllexport / dllimport）
│   ├── new_model.ps1               脚本：新建一个原子模型开发文件夹
│   ├── mymodel.dll / assemble.yml  【模板】组合模型 DLL 与接线描述
│   └── assembled_models\
│       ├── mymodel.dll / assemble.yml      【模板】
│       └── new_assembled_model.ps1         脚本：新建一个组合模型文件夹
├── docs\                开发新模型.md
├── scripts\             训练脚本（ipynb）：多进程、向量化环境、2v2 自博弈
├── AGENTS.md            两类 yml 的校验规则与仓库目录约定
├── CMakeLists.txt / CMakePresets.json / CMakeSettings.json / vcpkg.json
├── .clang-format / .gitignore / LICENSE
└── README.md            本文件
```

### 3.2 不入库内容（`.gitignore`）

以下内容只存在于本机，克隆仓库后需要自行构建或重建：

| 路径 | 说明 |
|---|---|
| `bin\` | 引擎产物与运行时依赖（`tinycq.exe` / `mymodel.dll` / `agent.dll` / mimalloc / GDAL 3.11.3 及 55 个依赖），约 70 MB |
| `build_vs\` | 引擎的 VS2022 构建目录 |
| `models\car_phy\`、`car_move\`、`car_rule\`、`test\` | 具体原子模型（源码 + `bin\` + `build\` + `CMakeLists.txt` + `README.md`） |
| `models\assembled_models\car\`、`car_rule\`、`test\` | 具体组合模型（`mymodel.dll` + `assemble.yml`） |
| `models\*\build\`、`models\*\bin\` | 任何模型目录下的构建产物与运行文件 |
| `experiments\` | 具体实验（想定 yml + `run_*.bat` + `logs\` + `engine.ini`） |
| `.backup\`、`.workbuddy\` | 本地备份与工具目录 |

要点：

- 车辆模型的原始源码在 `D:\仿真平台\cqsim_车辆模型代码\CarPhyModel_new-wsf_ap\`，改动前的版本统一放在该目录的 `backup\` 下；`models\car_phy\src\` 是拷进本仓库的当前版本。
- 2026-12-14 起 `models_src\` 已合并进 `models\` 并删除：一个原子模型一个文件夹（`bin\` + `src\` + `build\` + `CMakeLists.txt` + `README.md`），每个模型是独立 CMake 工程，产物直接输出到自己的 `bin\`；组合模型统一放 `models\assembled_models\<名字>\`。
- 目录治理说明（mimalloc 依赖位置）见 §11。

---

## 4. 快速开始

---

## 5. 已验证与未验证

---

## 6. 引擎源码结构（`src/`）

| 文件 | 说明 |
|---|---|
| `csmodel_base.h` | **模型接口基类** `CSModelObject`（`Init` / `Tick` / `SetInput` / `GetOutput`）+ `CSInstanceState` + 日志/回调/动态建实体辅助方法 |
| `dllop.hpp` / `dllop.cpp` | `loadDll()`（`LoadLibraryExA(..., LOAD_WITH_ALTERED_SEARCH_PATH)`）、`getLibDir()`（取**运行时实际加载的那个 DLL 的所在目录**）、`ModelObjHandle`（创建/销毁模型对象，禁拷贝、可移动） |
| `model.cpp` | 组合模型 `mymodel.dll`：读同目录 `assemble.yml`，加载子模型，做 init/input/output 转换，支持 `restart_key` / `side_filter` / `log_level` / `profile` |
| `agent.cpp` / `mysock.cpp` / `mysock.hpp` | 代理模型与 socket 通信（`Link::link` / `sendValue` / `getValue`，以 `\n` 结尾分帧） |
| `gym_interface.py` | Python 侧类 Gym 通信接口（`bind` / `listen` / `accept`） |
| `tinycq.cpp` | 主程序，启动命令行窗口 |
| `test.cpp` | 引擎测试程序。注意里面 `processCommand("l D:/Desktop/FinalProj/Code/simplecq/config/scene_carbattle.yml")` 写死了上游作者的机器路径，直接编译运行会加载失败 |
| `main.cpp` | 早期试验程序，include 的 `thread_pool.hpp` / `taskgraph.hpp` 全文注释；**未加入任何编译目标** |
| `parseany.hpp` | 解析 `init_value` 的 XML（`<c>` 嵌套 map、`<li>` 同类型列表、基本类型），并提供 `toXML` |
| `printcsvaluemap.hpp` | 打印 `CSValueMap` |
| `datatransform.hpp` | `TransformInfo`：主题字段提取与改名 |
| `dowithcatch.hpp` | 统一的异常捕获包装 |
| `config.hpp` | `Config`：读写 `key=value` 配置文件（`engine/console.hpp` 用它读 `engine.ini`）。本仓库修了 value 修剪的 bug（见 §0） |
| `stringprocess.hpp` | `tools::mystr` 字符串工具（`join` 等），被 `printcsvaluemap.hpp` / `profile.hpp` 用 |
| `anyprocess.hpp` | `tools::myany`：`std::any` 访问辅助与未知类型兜底，被 `printcsvaluemap.hpp` / `destributed/anyserialize.hpp` 用 |
| `profile.hpp` | `Profiler`：需定义 `__ENABLE_PROFILE` 才生效（顶层 `CMakeLists.txt` 里默认注释掉） |
| `cq_agent.proto` | gRPC 接口定义；`agentrpc/CMakeLists.txt` 全文注释，没有生成代码 |
| `destributed/anyserialize.cpp` / `.hpp` | 分布式序列化，**未加入任何编译目标** |
| `tools/overloaded.hpp` | `overloaded` 辅助模板，仅 `destributed/anyserialize.hpp` 用 |
| `agentrpc/` | 暂时弃用（只有全文注释的 `CMakeLists.txt`，缺 gRPC 生成代码，见 §9） |
| `thread_pool.hpp` / `taskgraph.hpp` | **全文注释掉的草稿**（不是空文件），无人 include |
| `view.hpp` | 未完成的草稿（引用未声明的 `Dense<Ty>`、末尾 `DenseObjectLayout get` 语法不完整），无人 include |

`src/CMakeLists.txt` 实际编译的目标只有 5 个：`test`、`tinycq`（可执行）、`mymodel`、`agent`（动态库）、`yaml`（静态库）。

### `src/engine/`

| 文件 | 说明 |
|---|---|
| `executionengine.hpp` | `TopicManager`（`ModelTopics` / `ClassifiedModelOutput` / `dependenciesOfTarget`，`TopicBuffer` 用 `CacheLinePadding` 做对齐的双缓冲）、`ExecutionEngine`（`buildGraph()` / `run(times)`）、`ModelOutputFunc` / `ModelInputFunc` / `ModelTickFunc` |
| `modelmanager.hpp` | `ModelEntity`、`ModelManager`（`loadDll` / `createModel` / `createDynamicModel`）。创建实例时依次 `SetID` → `SetForceSideID` → `SetLogFun` → `SetCommonCallBack` → `Init(value)`；`Init` 返回 false 会抛 `init function return false` |
| `console.hpp` / `console.cpp` | `Scene`（位置范围、实体状态、字符画布）、`ConsoleApp`（命令回调、`replMode()`、`loadFile()`、`draw()`） |
| `callback.hpp` | `CallbackHandler`：日志（`[{src}-{level}]: {msg}`，`level < log_level` 时丢弃）、`createModelCommands`、`commonCallBack`（动态创建实体 `CreateEntity`） |
| `coroutined.hpp` | 协程版发布订阅管理器与 `SimEngine`（实验性），仅 `test.cpp` 使用 |

---

## 7. 配置文件格式

### 7.1 想定 yml（交互关系）

```yaml
model_types:
    -   model_type_name: car                 # 模型类型名，后续 models/topics 引用
        dll_path: "D:/simplecq/models/assembled_models/car/mymodel.dll"
        output_movable: false                # 输出能否用移动语义（true 更快，需保证所有权安全）

models:
    -   model_type: car
        side_id: 1                           # 阵营 ID
        id: 1                                # 实例 ID
        init_value: "<c>...</c>"             # 初始化参数，XML 格式

topics:
    -   from: car                            # 发布者（模型类型名或 root）
        members: [EntityInfoOut, scannedInfoOut]   # 输出必须包含全部成员才分发
        subscribers:
            -   to: car
                name_convert:
                    - {src_name: EntityInfoOut, dst_name: EntityInfo}
```

`init_value` 的 XML 由 `src/parseany.hpp` 解析，支持的类型标签：`bool`、`int8_t`、`uint8_t`、`int16_t`、`uint16_t`、`int32_t`、`uint32_t`、`int64_t`、`uint64_t`、`float`、`double`、`string`；`<c>` 表示嵌套 map，`<li>` 表示同类型列表（列表内类型必须一致）。

> **精度坑**：`double` 走的是 `stof`（单精度），经纬度会有约 1e-5 度（≈1 m）误差。

三个上游示例想定（未本地化，路径仍是作者机器的）：

| 文件 | 场景 | 依赖的 DLL |
|---|---|---|
| `config_examples\navigation.yml` | 无人机协同侦察 | mymodel、agent、**fobidden_area** |
| `config_examples\scene_carbattle.yml` | 车辆对抗 | mymodel、**attackside** |
| `config_examples\scene_planebattle2v2_self_learning.yml` | 2v2 空战自博弈 | mymodel、agent、**aamissile_model** |

加粗的是当前缺失的原子模型 DLL。

### 7.2 组合模型 `assemble.yml`

`mymodel.dll` 从**自身所在目录**加载硬编码文件名 `assemble.yml`：

```yaml
config:
    profile: "D:/.../profile.txt"   # 可选，Taskflow 性能分析输出
    restart_key: restart            # 可选，SetInput 收到含该键的数据即重建全部子模型
    side_filter: side               # 可选，输入里带该键时只接受同阵营数据
    log_level: 0                    # 可选，子模型日志转发级别（0 = 全部转发）

models:
    -   dll_name: "D:/simplecq/models/car_phy/bin/CarPhyModel.dll"   # 必须正斜杠绝对路径，见 §8
        model_name: phy
        output_movable: false

init_convert:                       # 根模型初始化数据 -> 子模型
    -   to: phy
        values: [{name: longitude}, {name: latitude}]
input_convert:                      # 引擎主题分发的数据 -> 子模型
    -   to: phy
        values: [{name: Command}, {name: Param1}]
output_convert:                     # 子模型 -> root 或另一个子模型
    -   from: phy
        values: [{name: State}, {name: VID}]
    -   from: beh
        to: phy
        values: [{src_name: ActionId, dst_name: Command}]
```

`values` 的写法二选一：`{name: x}`（原名直通）或 `{src_name: a, dst_name: b}`（改名），**不能同时写**。`output_convert` 的 `from` 必填，只写 `from` 表示声明标准输出字段。

模型级重启：若配置了 `restart_key`，当某一帧任意一次 `SetInput` 收到的数据里包含该键，组合模型会在下一次 `GetOutput` 之前释放并重建全部原子模型，用最初的 `Init` 参数重新初始化。强化学习训练的 episode reset 因此不必再走 RPC。

### 7.3 yml 校验规则（人工核对清单）

`agent/` 助手已删除，下面是它原先实现的校验规则，写完 yml 后按此人工核对（逐字段完整表格见 `AGENTS.md`）。按文件名判断类型：含 `assemble`（或拼错的 `assamble`）走组合关系检查，`scene*` 及其它 yml 走交互关系检查。

`scene*.yml` 主要规则：顶层必须是 mapping 且含 `model_types` / `models` / `topics`；`model_type_name` 不能重复；`models[].model_type` 必须在 `model_types` 中定义；`side_id` / `id` 必须是 int；`init_value` 必须是 string（不含 `<c>...</c>` 提醒）；`topics[].from` / `subscribers[].to` 不在 `model_types` 且不是 `root` 时提醒；`name_convert` 条目空写（多一个 `-`）提醒、`name` 与 `src_name`/`dst_name` 互斥且二者必居其一。

`assemble.yml` 主要规则：顶层含 `config` / `models` / `init_convert` / `input_convert` / `output_convert`；`config.restart_key`、`config.side_filter` 必须是 string；`models[].dll_name` / `model_name` 必须是 string（重名提醒）；`output_convert` 必须有 `from`；`init_convert[].to` / `input_convert[].to` 必须是 string；`values` 规则同 `name_convert`。

路径是否存在只算 `WARN`（Debug/Release 目录因环境而异），**不要把它当成"路径一定正确"的保证**。

---

## 8. 模型加载机制与目录约定

一句话：**引擎和它的运行时依赖放 `bin\Release\`，原子模型放 `models\<模型名>\bin\`，组合模型（`mymodel.dll` + `assemble.yml`）放 `models\assembled_models\<组合名>\`，想定的运行脚本与日志放 `experiments\`**。

### 8.1 加载链路

1. 引擎读想定 yml 的 `model_types[].dll_path`，用 `loadDll()` 加载，按 model_type 缓存接口（同一 model_type 只 `LoadLibraryExA` 一次）。
2. 组合模型 `mymodel.dll` 在 `Init` 时调用 `getLibDir()` 取**自己所在的目录**，拼上硬编码的 `assemble.yml` 读取配置。
3. 逐个加载 `models:` 里声明的子模型：`dll_name` 以 `./` 开头或不含路径分隔符时会被拼到 `location` 后面；否则按原样使用。
4. 之后每个实例通过 `createFunc()` 创建，**同 model_type 的所有实例共享同一个 DLL 模块**（`inline static` 成员也是共享的）。

```cpp
// src/model.cpp
auto location = getLibDir();
auto configFile = location + "assemble.yml";
auto config = YAML::LoadFile(configFile);
for (auto &&model : config["models"]) {
    auto dllName = model["dll_name"].as<std::string>();
    if (dllName.starts_with("./") || (!dllName.contains('/') && !dllName.contains('\\'))) {
        dllName = location + dllName;
    }
    auto modelObj = loadModel(dllName);
```

### 8.2 两个常见问题

**`mymodel.dll` 这个名字固定吗？** 不是。引擎只看想定里的 `dll_path`，叫什么都行，也不要求在 `bin\Release\`。本机已把它从 `bin\Release\` 归位到 `models\assembled_models\car\`，归位后 1v1 实测与归位前完全一致。唯一约束是依赖要能解析：`mymodel.dll` 自身依赖的 yaml-cpp 等在 `bin\Release\`，所以引擎仍然必须从 `bin\Release\tinycq.exe` 启动。

**`assemble.yml` 必须在同级目录吗？** 必须，而且文件名固定。路径是 `getLibDir() + "assemble.yml"`，`getLibDir()` 用 `GetModuleHandleExA(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS, &getLibDir)` 取的是运行时实际加载的那个 DLL 的目录，不是 exe 目录也不是工作目录。所以：换目录要一起搬；想同时存在两套接线就各放各的目录、各带一份 `assemble.yml`；改文件名不行（源码硬编码）。

### 8.3 子模型 `dll_name` 的写法（实测，有坑）

| 写法 | 结果 | 说明 |
|---|---|---|
| `"D:/simplecq/models/car_phy/bin/CarPhyModel.dll"`（正斜杠绝对路径） | ✅ 正常 | **本机采用** |
| `'D:\simplecq\models\CarPhyModel.dll'`（反斜杠绝对路径） | ❌ `load dll error` | 当时子模型还在 `models\` 根目录 |
| `"CarPhyModel.dll"`（裸文件名，走 `location` 拼接） | ❌ `load dll error` | 拼出来是反斜杠路径 |
| `"./CarPhyModel.dll"`（`./` 相对） | ❌ `load dll error` | 拼出来是 `...\models\.\CarPhyModel.dll` |

**原因**：`loadDll()` 用 `LoadLibraryExA(path, NULL, LOAD_WITH_ALTERED_SEARCH_PATH)`。路径含反斜杠时该标志生效，依赖搜索顺序里"应用程序目录（`tinycq.exe` 所在目录）"被"子模型所在目录"顶替，`gdal.dll` 等 55 个依赖都在 `bin\Release\`，于是 `ERROR_MOD_NOT_FOUND`。路径全用正斜杠时加载器不按 altered path 处理，退回标准顺序，exe 目录命中依赖，反而能加载。

这也解释了为什么 **GDAL 依赖必须留在 `bin\Release\`**：放到 `models\` 或 `models\3rdparty\` 都试过，均 `load dll error`（DLL 搜索顺序里没有"被加载 DLL 的目录"这一项，除非显式改搜索路径）。

### 8.4 报错对照

引擎对组合模型加载失败的报错很有误导性：

```text
Exception When Model[car]Init: init function return false
```

`MyAssembledModel::Init` 在**任何一个子模型加载失败**时都返回 false，引擎统一报成 "init function return false"，看起来像初始化逻辑出错。真实原因在日志里：

```text
[car-4]: [AssembledModel] error when loading [phy]: load dll error
```

排查顺序：先看日志有没有 `[AssembledModel] error when loading [...]`（有就是 DLL 路径或依赖问题，对照 §8.3），没有再看模型自己的 `Init` 日志。

### 8.5 验证过的最终配置

```yaml
# D:\simplecq\models\assembled_models\car\assemble.yml（节选）
models:
    -   dll_name: "D:/simplecq/models/car_phy/bin/CarPhyModel.dll"
        model_name: phy
        output_movable: false
    -   dll_name: "D:/simplecq/models/car_move/bin/combat.dll"
        model_name: beh
        output_movable: false
```

```yaml
# D:\simplecq\experiments\car_dem\car_dem.yml
model_types:
    -   model_type_name: Car
        dll_path: "D:/simplecq/models/assembled_models/car/mymodel.dll"
        output_movable: false
```

> 2026-12-14 重组后实测：`car_dem` 想定跑 20 / 30 / 200 帧均通过（`car_phy` + `car_move` 从新路径加载，`car.xml` 从 `models\car_phy\bin\` 读到）。

---

## 9. 从源码构建

### 9.1 引擎（官方方式：Ninja + vcpkg）

推荐环境：Windows + MSVC 2022、CMake ≥ 3.21（用 `CMakePresets.json` 时）、Ninja、`./vcpkg` 目录下可用的 vcpkg（或自行改 `CMakePresets.json` 的 `toolchainFile`）。仓库通过 vcpkg 声明的唯一依赖是 `mimalloc`；Taskflow 和 yaml-cpp 已放在 `3rd-party/` 中。

```powershell
cmake --preset ninja-multi-vcpkg
cmake --build --preset ninja-vcpkg-release
```

产物在 `bin/Release/`：`tinycq.exe`、`mymodel.dll`、`agent.dll`。

> 上游的 GitHub Actions 工作流 `.github/workflows/compile.yml` 在 `windows-latest` 上用同样的 preset；本仓库未保留该工作流（见 §0）。

### 9.2 引擎（本机实测：VS2022 生成器 + conda-forge mimalloc）

本机没有 Ninja、GitHub 也不通，2026-12-14 实际用的是 Visual Studio 生成器 + conda-forge 的 mimalloc（已验证可用）。mimalloc 现已放在 `3rd-party\mimalloc\`，顶层 `CMakeLists.txt` 会自动把它加进 `CMAKE_PREFIX_PATH`，**不需要再传 `-D`**：

```powershell
# 1) 配置（mimalloc 由 CMakeLists 自动找到；换机器时把 conda-forge 的 win-64 包解压到 3rd-party\mimalloc\ 即可）
cmake -S D:\simplecq -B D:\simplecq\build_vs -G "Visual Studio 17 2022" -A x64

# 2) 编译（只编 tinycq 和 mymodel，agent 缺 gRPC 生成代码编不了）
cmake --build D:\simplecq\build_vs --target tinycq mymodel --config Release

# 3) 把新 mymodel.dll 放到组合模型目录
copy D:\simplecq\bin\Release\mymodel.dll D:\simplecq\models\assembled_models\<组合名>\
```

要点：

- 产物输出到 `bin\Release\`（顶层 `CMakeLists.txt` 把 `CMAKE_RUNTIME_OUTPUT_DIRECTORY` 设为 `bin`，VS 多配置生成器自动加 `Release\`）。
- **`agent.dll` 编不出来**：`src\agentrpc\` 只有全文注释的 `CMakeLists.txt`，没有 `cq_agent.pb.cc` 等 gRPC 生成代码（`GRPC_GEN_SRC` 为空），而 `src\agent.cpp` 依赖它们。`bin\Release\` 里现存的 `agent.dll` 是上游预编译包自带的，重新编译时不要覆盖。
- 新 `tinycq.exe` 动态链接 `mimalloc.dll`，沿用 `bin\Release\` 里原有的那份即可（实测正常）。
- 编译副产物 `yaml.lib` / `mymodel.lib` / `mymodel.exp` 也在 `bin\Release\`，运行时用不到，可删。
- `build_vs\`（约 9 MB）是本次构建目录，留着可增量编译。

### 9.3 模型（`models\<模型名>\`，一个模型一个独立工程）

```powershell
cd D:\simplecq\models\car_move          # 或 car_rule / car_phy / test
cmake -S . -B build -G "Visual Studio 17 2022" -A x64
cmake --build build --target combat --config Release    # car_rule 用 rule，car_phy 用 CarPhyModel，test 用 test
```

- 每个模型文件夹自带 `CMakeLists.txt`，只描述自己那个目标；产物**直接输出到同级的 `bin\`**（Release 也不再生成 `Release\` 子目录），构建完直接就位。
- 引擎接口头用相对路径 `${CMAKE_CURRENT_SOURCE_DIR}/../../src`，换机器 / 换盘符不用改。
- 新增模型用脚本：`powershell -ExecutionPolicy Bypass -File D:\simplecq\models\new_model.ps1 -Name <模型名>`（详见 [docs/开发新模型.md](docs/开发新模型.md)）。
- **目标名必须等于模型名**：CMake 靠目标名自动定义 `<目标名>_EXPORTS`，脚手架生成的 `src\<模型名>_export.h` 据此决定 dllexport / dllimport；改名会让导出宏退化成 dllimport，导出表里就没有 `CreateModelObject` / `DestroyMemory` 了。`car_phy` / `car_rule` / `car_move` 是历史例外（目标名 `CarPhyModel` / `rule` / `combat` 与目录名不同）。
- `CarPhyModel` 目标依赖 GDAL（`wsf.hpp` 用它读 DEM），默认 `GDAL_ROOT` 指向**随模型提供的 `models\car_phy\3rd-party\gdal\`**（GDAL 3.11.3 的 26 个头 + `gdal.lib`），用 `find_path` / `find_library` + `NO_DEFAULT_PATH` 查找，找不到直接 `FATAL_ERROR`（不会悄悄链到别的 GDAL 版本）。换安装位置传 `-DGDAL_ROOT=<前缀>`。
- 编译 `CarPhyModel` 链接的 `gdal.lib` 只是**导入库**，实现代码在 `gdal.dll` 里，运行时必须配它自己的 `gdal.dll` 与同版本依赖，由引擎目录 `bin\Release\` 提供（本机 GDAL 3.11.3）。`D:\dev\GDAL-2.0.35` 是另一套（导入库 `gdal_i.lib`、DLL `gdal202.dll`），**不能直接配已编译好的模型**，要用它得重新编译。
- C++ 标准：`car_phy` 目标按原工程设 `CXX_STANDARD 20`（工程级是 23）；`car_rule` / `car_move` / 脚手架模板用 C++23。`car_phy` 的 Release 也带调试信息并关闭优化（`/Zi -Od -Ob0`）。
- `car_phy` 的源码用 `file(GLOB_RECURSE)` 收集，**新增 `.cpp` 后要重新 `cmake -S . -B build`**，只跑 `--build` 不生效。
- 2026-12-14 实测：新布局下四个模型均能 `--config Release` 编出 DLL，分别落到 `models\car_phy\bin\CarPhyModel.dll`、`models\car_rule\bin\rule.dll`、`models\car_move\bin\combat.dll`、`models\test\bin\test.dll`。

---

## 10. Python 强化学习接口

### 10.1 agent 模型

- 仿真侧 `agent.dll` 作为**客户端**连接 `127.0.0.1:<端口>`；Python 侧 `src\gym_interface.py` 的 `Agent` 类负责 `bind` / `listen` / `accept`，**必须先启动 Python 端，再在控制台 `load` 想定**，否则 agent 模型连不上。
- 端口由想定中 agent 实例的 `init_value` 指定：`navigation.yml` 用 40029，`scene_carbattle.yml` 用 40023。
- 接口语义：`reset` 初始化想定并返回对齐后的观测；`step(action)` 把动作写入主题数据、推进若干帧，返回观测、奖励与 done 标志。
- `scripts\` 下的训练脚本依赖 `numpy`、`torch`、`matplotlib`、`wandb`、`setproctitle`，以及仓库中**不存在的内部库 `rlmodel`**（`from rlmodel.onpolicy.runner.shared.mpe_runner import ...`）。要用这些脚本，需要先向作者要 `rlmodel`。
- 注意 `gym_interface.Agent._recv()` 用 `eval()` 解析引擎回传的字符串（既有执行任意代码的风险，也容易抛 `SyntaxError`/`NameError`）；排错时先打印原始字符串，建议改用 JSON + `json.loads()`。

---

## 11. 目录治理（2026-12-14 核对）

### 11.1 mimalloc 已移入 `3rd-party\mimalloc\`

`src/CMakeLists.txt` 里是 `find_package(mimalloc CONFIG REQUIRED)`，**找不到就配置失败**；而 `CMakePresets.json` 走 vcpkg toolchain，本机没有 `vcpkg` 目录。所以原 `build_deps\` 里的 conda-forge **预编译 mimalloc 包**（787 KB：`Library\include`、`lib\mimalloc.dll.lib`、`lib\cmake\mimalloc\mimalloc-config.cmake`、`bin\mimalloc*.dll`、原始 `mimalloc.conda`）是本机重编引擎的唯一依赖来源，现已移到 `3rd-party\mimalloc\`，`build_deps\` 已删除。

同步改动：

- 顶层 `CMakeLists.txt` 增加回退前缀，configure 不再需要手传 `-D`：
  ```cmake
  list(APPEND CMAKE_PREFIX_PATH "${PROJECT_SOURCE_DIR}/3rd-party/mimalloc/Library")
  ```
  命令行显式给了 `-DCMAKE_PREFIX_PATH` 或装了 vcpkg 时以那些为准。
- `build_vs\` 已重新 configure，缓存与 5 个 `.vcxproj` 里的路径全部指向新位置（`mimalloc_DIR=D:/simplecq/3rd-party/mimalloc/Library/lib/cmake/mimalloc`，残留 `build_deps` 引用 0 处）。已用不带任何 `-D` 的全新 configure 验证回退生效（输出 `use dynamic mimalloc`）。

放在 `3rd-party\` 下是安全的，因为：

- 顶层的 `include_directories(3rd-party)` 只加了 `3rd-party` 本身，不会把 `mimalloc\Library\include` 暴露出去；引擎源码 `#include "mimalloc-new-delete.h"` 靠 `find_package` 导入目标的 INTERFACE 头目录解析。
- `src/CMakeLists.txt` 的 `file(GLOB_RECURSE YAML_SRC ../3rd-party/yaml-cpp/**.cpp)` 只匹配 `yaml-cpp` 子目录；mimalloc 包里没有任何 `.cpp`（只有一个 `etc\conda\test-files\...\test.c`），即使将来有人把 GLOB 放宽成 `3rd-party/**.cpp` 也不会误编。
- 运行时不需要它：`bin\Release\` 自带 `mimalloc.dll` / `mimalloc-redirect.dll`；编模型（`models\*`）也不需要。

它是**预编译二进制**，和 `3rd-party` 里其余"随仓库编译的源码"性质不同，因此 `.gitignore` 在忽略 `*.dll` / `*.exe` / `*.pdb` 之后，用 `!/3rd-party/**/*.dll` 等白名单把它重新纳入版本控制（否则别人克隆后 `find_package(mimalloc)` 找不到，根 `CMakeLists.txt` 无法配置）。

### 11.2 `models_src\` 已合并进 `models\`（2026-12-14 已完成）

原布局是"源码 `models_src\<模型>\` + 产物 `models\<模型>\`"两处分散，且 `models_src/CMakeLists.txt` 一个文件管三个目标、输出目录硬编码 `D:/simplecq`。现已合并为**一个 `models\`**：

- 一个原子模型一个文件夹：`models\<模型名>\{bin, src, build, CMakeLists.txt, README.md}`，每个模型是独立 CMake 工程，产物直接输出到自己的 `bin\`。
- 现有四个原子模型：`car_phy`（车辆物理模型 `CarPhyModel.dll`）、`car_rule`（规则行为模型 `rule.dll`）、`car_move`（简单移动行为模型 `combat.dll`）、`test`（流程自测计时器 `test.dll`）。目录名改了，DLL 名保持不变。
- 组合模型统一放 `models\assembled_models\<名字>\`（`mymodel.dll` + `assemble.yml`），现有 `car`、`car_rule`、`test` 三个。
- `models\` 根目录放模板与脚本：`CMakeLists.txt`（原子模型工程模板，占位符 `{{MODEL_NAME}}`，未替换时 configure 会 `FATAL_ERROR`）、`driver.cpp.template`、`export.h.template`、`mymodel.dll`、`assemble.yml`、`new_model.ps1`；`assembled_models\` 根目录放 `mymodel.dll`、`assemble.yml`、`new_assembled_model.ps1`。这些是**入库的**；上面四个原子模型与三个组合模型**不入库**（见 §3.2）。
- `models_src\` 已删除。
- 遗留提醒：`models\car_phy\src\platform\cq\CarPhyModel\CMakeLists.txt` 是原工程残留，依赖未定义的 `MODEL_SRC` / `PROJ_NAME`，不要对它 `add_subdirectory`。

---

## 12. 已知限制汇总

> 车辆模型（`car_phy` / `car_rule` / `car_move`）与实验目录不入库（见 §3.2），下面几条是本机实测结论，供参考。

- **一炮必杀**（1v1）：`125mmHE` 的 `damageTable = {5, 10, 30}`，直接命中时爆炸点距损伤部件约 1 m ≤ 5 m，直接判 `KK`。要拉长交战需改 `AmmunitionDamageFactory` 的毁伤表或给 `Block` 配更大尺寸。
- **无随机种子**：`models\car_phy\src\model\tools\myrandom.hpp` 的 `rand()` 不接受外部种子，同一想定每次结果不同，不可复现。
- **探测判定依赖外部雷达模型**：`MyRadar::isDetectable` 用 `sensors/radar/extern/Radar.cpp` 的雷达方程，不使用 `SensorData::detectrange`；`detectrange` 只参与定位偏差计算。
- **行为模型不含决策逻辑**：`combat.dll` 只做"朝目标行驶 + 每帧请求自动交战"，没有战术决策。要做真正的战术行为，需基于 `D_Bev_Model` 的 `XMLmanager.cpp` 实现车辆版 RuleSet 解释器。
- **仅本地 DEM**：`WSFEnvironment` 纯 GDAL 读本地 tif，越界返回 -999。
- **速度上不去**：受坡度与转向双重约束，`MAX_CLIMBING_ACCELERATION` 必须大于重力沿坡分量（`g·sinθ`），否则陡坡停车（本次从 1 调到 6 才跑起来，原 `car.xml` 缺该字段默认为 0）。
- **起步朝向固定**：车头初始朝局部 x 正方向（北）；目标在侧后方时会先低速转向，这是 `FOLLOW_ROAD` 的速度公式决定的。
- **路径规划是简化版**：A* 障碍只来自 DEM 坡度（阈值 0.32），网格步长不小于 10 m，车半径 5 m；DEM 为 30 m 分辨率时坡度被低估，障碍判定偏少。
- **FOLLOW_ROAD 除零**（未修）：`models/car_phy/src/model/hull/carhull.cpp` 里 `auto routeDirNorm = routeDir / routeDis;` 没防 `routeDis == 0`，A* 路径出现重合点时会得 NaN 并污染速度与位置（1v1 实跑中出现过一次，未稳定复现）。
- **XML double 精度**：`init_value` 的 `double` 用 `stof` 解析，经纬度约 1e-5 度（≈1 m）误差。
- **`load` 会重置 dt**：`ConsoleApp::loadFile()` 首行 `engine.clear()` 会把 `dt` 复位为默认 100 ms，所以 `set dt` 必须写在 `load` **之后**（`set logfile` 不受影响，可放 `load` 前）。
- **轨迹日志量**：每帧一行，1200 帧约 2400 行（含指令行），跑长仿真注意文件大小。
- **`agent.dll` 无法重编**：缺 gRPC 生成代码（见 §9.2）。
- **`rlmodel` 缺失**：训练 notebook 无法直接运行（见 §10.1）。
- **`src/test.cpp` 写死上游路径**：编译能过，运行会加载失败（见 §6）。

---

## 13. 参考

- 上游仓库：https://github.com/NanaGlutamate/simplecq ；Release 页：https://github.com/NanaGlutamate/simplecq/releases
- 本仓库（fork）：https://github.com/hgqchn/simplecq
- 本机文档：`docs\开发新模型.md`
- 已合并并删除的原文档（内容已并入本文件）：`readme.md`、`README_zh.md`、`doc\README_Detailed.md`、`doc\SimpleCQ .md`、`doc\image.png`、`docs\01-部署与使用.md`、`docs\04-模型加载机制与目录约定.md`、`docs\README.md`、`experiments\README.md`、`experiments\car_dem\README.md`、`experiments\car_1v1\README.md`、`experiments\car_rule\README.md`
- 仓库约定与 yml 校验规则：`AGENTS.md`

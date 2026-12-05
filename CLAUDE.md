# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project at a glance
- Windows x64 only。C++ 负责窗口、渲染、网络与脚本宿主；几乎所有游戏逻辑在 Lua。
- 三个二进制：`CXEngine.exe`（客户端）、`CXServer.exe`（服务端）、`cxluax.exe`（launcher / 通用 Lua 宿主）。
- `assets/` 入库；`data/` 是未入库的梦幻西游 WDF 资源（下载见 `readme.md`）。缺 `data/` 时 launcher 可启动，但正式场景无法运行。
- 没有自动化测试、CI 或 lint/format 配置；验证靠手动启动客户端/服务端。

## Repository map
- `client/`、`server/`、`cxluax/`：各自二进制的 C++ 与入口 `src/main.cpp`。
- `common/src/`：多目标共享 C++。它不是库，原因见 Build 与 Architecture。
- `internals/`：项目自有、可修改的库；`externals/`：第三方库，不要修改。首次检出需 `git submodule update --init --recursive`。
- `scripts/`：全部 Lua。`share/` 三端共享；`client/`、`server/` 按二进制；`combat/` 战斗；`launcher/`；`generator/`；`examples/`。

## Build
两阶段 CMake，顺序不能反。本机 `cmake` 不在 PATH，使用 `"C:\Program Files\CMake\bin\cmake.exe"`（CMake 4.5.1、VS 2022 Community）：

```bat
:: 1) externals -> externals/dist（必须先生成 INSTALL）
"C:\Program Files\CMake\bin\cmake.exe" -S externals -B externals/build -G "Visual Studio 17 2022" -A x64 -DCMAKE_POLICY_VERSION_MINIMUM=3.5
"C:\Program Files\CMake\bin\cmake.exe" --build externals/build --config Release --target INSTALL

:: 2) 主工程
"C:\Program Files\CMake\bin\cmake.exe" -S . -B build -G "Visual Studio 17 2022" -A x64 -DCMAKE_POLICY_VERSION_MINIMUM=3.5
"C:\Program Files\CMake\bin\cmake.exe" --build build --config Debug
```

- 已验证组合：第 1 阶段用 `Release` 安装到 `externals/dist`（只含 Release 库），第 2 阶段 Debug/Release 均可。第 2 阶段靠 `externals/dist` 里的 GLEW/glfw3/freetype 配置，跳过第 1 阶段会 `find_package` 失败。
- CMake 4.x 的 configure 必须带 `-DCMAKE_POLICY_VERSION_MINIMUM=3.5`（freetype/glfw/glm/nlohmann 声明了过旧的 minimum）。VS 里若 cotire 自定义步骤报 policy 错误，设置环境变量 `CMAKE_POLICY_VERSION_MINIMUM=3.5`，或把 `cmake/cotire.cmake:40` 的 `2.8.12` 改成 `3.5`。
- `build/CXEngineAll.sln` 只是 solution 名，没有 `CXEngineAll` target。`ALL_BUILD` 会构建所有目标（含 `nanovg_demo`）；常用 target 是 `CXEngine`、`CXServer`、`cxluax`。
- 产物在 `bin/<Config>/`；`launcher.bat` 固定使用 `bin/Debug`。

## Run / debug
- 仓库根运行 `launcher.bat`：把 `bin/Debug/cxluax.exe` 复制成 `_cxluax.exe`，再以 `--cwd=<repo>/ --script_path=scripts/launcher/ -Debug` 启动；`-Debug` 同时启用 Lua 调试器。
- 直接运行（服务端脚本目录默认 `scripts/server/`，客户端默认 `scripts/client/`）：

```bat
bin\Debug\CXServer.exe --cwd=D:/github/CXEngine/
bin\Debug\CXEngine.exe --cwd=D:/github/CXEngine/ --host=127.0.0.1 --port=45000
```

- 服务端端口硬编码为 `45000`（`server/src/main.cpp`）；客户端接受 `--host` / `--port`；launcher 固定连 `127.0.0.1:45000`。
- CLI 只解析 `--key=value` 和 `-flag`，不支持空格分隔；`--cwd`、`--script_path` 必须以 `/` 结尾（内部直接拼接路径）。
- 手工验证：`scripts/client/test.lua`、`scripts/examples/*.lua` 用 `--script_path=... --luapath=...` 运行。
- `cxluadbg.dll` 必须与 exe 同目录（post-build 复制）；launcher 只在使用 `-Debug` 时加载它。默认调试端口：client `9601`、server `9500`、launcher `9400`；`.vscode/launch.json` 写的是 `9527`，attach 失败时先核对实际端口与 `--dbg_port=`。

## Lua runtime model
- 所有脚本共享全局环境；没有 `require`，也没有 module 返回值。用 `script_system_dofile()` 显式加载，顺序有依赖。
- `script_system_dofile()` 失败只打印错误后继续；缺文件或语法错误常表现为后续全局为 nil。改完 Lua 要实际启动验证。
- 路径相对 `--script_path` 的根：跨目录用 `../share/...`（client/server 还会用 `../combat/...`）。入口是各自的 `main.lua`。
- client/launcher：定义 `init()` / `update()` / `deinit()`，末尾执行 `init(); iw_render(update); deinit()`；`iw_render` 是阻塞主循环。
- server：不用 `iw_render`；C++ 调 `on_script_system_init/update/deinit`，收包后调 `game_server_dispatch_message`。
- `scripts/combat/` 是共享战斗逻辑；`combat/client/`、`combat/server/` 按 `IsClient()` / `IsServer()` 选择。改战斗逻辑先确定属于哪一侧。
- 协议 ID 是 `scripts/share/enums_protocol.lua` 的 Lua 全局量，由 `enum_reset()` / `enum_next()` 顺序分配 → 新协议只能追加到末尾，并同步补 `proto_to_name` 表。`common/src/protocol.h` 只有 `CX_MSG_HEADER_LEN`；旧的 protocol 生成器已停用。

## C++ / Lua boundary
- `script_system_register_function` 只传 number/bool/string；userdata、table、多返回值必须用 `script_system_register_luac_function(lua_State*)`（或 `_with_name` 变体）。
- 新增的 `luaopen_*` 要注册到 `common/src/script_system.cpp` 的 `script_system_prepare_init()`（client/server）或 `cxluax/src/main.cpp`（launcher），否则 API 只在部分二进制可用。
- Actor 的 Lua 扩展：共享方法写 `scripts/share/actor_metatable.lua`，client 专属写 `scripts/client/actor_metatable.lua`（后加载）。
- 线上格式 `[int32 BE 长度][int32 BE proto id][JSON]`（asio）。framing 在三处重复：`client/src/net.cpp`、`cxluax/src/net.cpp`、`server/src/server.cpp`，改协议帧必须同步三处。client 的网络线程只入队，渲染线程再调 Lua。

## Architecture notes
- `common/` 不是库：`GAME_COMMON_SRCS` 分别编进 client/server，launcher 只取子集。宏组合：client=`SIMPLE_ENGINE`、server=`SIMPLE_SERVER`、launcher=`CXLUAX`；共享代码中 client-only 部分用 `#ifndef SIMPLE_SERVER`。
- Actor 是 property bag；`EActorProp` 由 `assets/tables/actor_template.tsv` 生成。属性顺序是存档/协议 ABI，只能在末尾追加，不能插入或重排。服务端每帧通过 `PTO_S2C_SYNC_PROPS` 同步 dirty props（`scripts/server/main.lua`）。
- 渲染：GLFW + GLEW + ImGui（离屏 FBO）+ NanoVG 精灵/文字；地图经 NESupport 读取 `data/scene/*.map`；音频用 miniaudio；表数据是 `assets/tables/*.tsv`，由 `scripts/share/content_system.lua` 加载。
- `entity` / `state` 代码仍参与编译，但没有活跃 ECS；不要按 ECS 架构改 Actor。
- 新增 C++ 源文件必须加入显式列表：`client/CMakeLists.txt` 的 `add_executable(CXEngine ...)`、`server/CMakeLists.txt`、`cxluax/CMakeLists.txt`，共享代码加到 `common/CMakeLists.txt` 的 `GAME_COMMON_SRCS`。GLOB 只用于 IDE 分组。
- cotire 会强制包含各目标的 `src/pch/precompile.h`，并生成 `*_unity` 目标（多个 `.cpp` 合并成一个 TU）：文件级辅助函数/全局量要取唯一名字或收进类/具名 namespace；同名 `static` 或 anonymous namespace 在合并后仍会冲突。

## Generated files — do not hand-edit
- `common/src/imgui/cximgui.cpp`、`cximgui_enums.inl` ← `scripts/generator/imgui_binding_generator.lua`
- `common/src/actor/actor_enum.{h,cpp}` ← `scripts/generator/actor_template.lua`（读 `assets/tables/actor_template.tsv`）
- `internals/luadbg/src/luadbg.inl` ← `internals/luadbg/generate_inl.sh`
- `scripts/client/parsed_skip_file.txt`

## Conventions
- C++：tab 缩进、Allman 大括号、类型/方法 PascalCase、成员 `m_` 前缀、`#pragma once`、文件名 snake_case。
- Lua：4 空格缩进（旧文件混有 tab）；函数/全局用 snake_case 加子系统前缀（`ui_show_bag`、`event_system_register`）；Actor/userdata 方法和 metatable 类名用 PascalCase；ImGui 保持 `imgui.Button` 风格。

## Gotchas
- `assets/storage/account.data`、`actor.data` 是入库的样例存档；服务端处理保存请求时会改写，提交前检查 diff。
- `GameServer::Stop()` 先 `lua_close()` 再 `join`，且 `m_Thread` 未初始化；不要建立“可优雅停服/重启”的假设。
- `readme.md` 里的 `external/`、`internals/luadebugger`，以及 `dist.sh` 引用的 `launch.json` / `imgui.ini` 都是过期路径，以实际目录为准。

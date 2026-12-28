# NekoBako

用 Faux 写游戏的轻量引擎。以 Bevy 的插件、阶段、系统、查询和资源组织代码。Faux 编译器负责 ECS、系统依赖排序、快照和补丁织入。NekoBako 提供项目入口、时间、输入、相机、坐标变换、立面精灵和启动工具。游戏和引擎运行逻辑均在 `.fx` 文件中。

## 跑第一个项目

需要 Python 3.10 或更新版本、Rust 2024 工具链、Cargo 和平台构建工具。Linux 上构建声音模块还需要 ALSA 开发包。桌面工具链使用 [AimesSoft/Faux 主线](https://github.com/AimesSoft/Faux)。把两个仓库并排放置，首次构建会下载 Cargo 依赖。

```sh
git clone https://github.com/AimesSoft/Faux.git
git clone https://github.com/AimesSoft/NekoBako.git
cd NekoBako
./bin/neko build
```

在 NekoBako 目录运行计数器示例。Windows 上可用 `python ../../bin/neko` 代替下方的 `../../bin/neko`。

```sh
cd examples/Counter
../../bin/neko check
../../bin/neko sim --frames 3 --dump
../../bin/neko sim --frames 3 --dump --mod mods/double.fx
../../bin/neko run
```

三帧后原版计数是 3，启用模组是 6。窗口默认使用解释器，另有 `--backend vm` 和 `--backend native`。在项目目录运行 `neko`，路径以项目为基准。命令行工具只依赖 Python 3 标准库，向 Faux 转发参数，首次缺少二进制时用 Cargo 构建。

## 模块和执行顺序

`neko.json` 的 `title` 设置窗口标题，`entry` 指定启动时只调用一次的全限定函数名，`plugins` 是参加编译的游戏模块，`views` 是图形模式额外装载的模块。添加插件时在清单中列出源码，直接在模块里声明系统。Faux 在装载时排定执行顺序。顺序有要求时请写 `before` 或 `after`。

| Bevy 中的概念 | NekoBako 对应写法 |
| --- | --- |
| Startup | 清单入口，如 `counter.setup`。扩展初始化也可在第一帧的 `pre_update` 进行 |
| Entity 和 Component | `spawn(...)`、`impl Component for Counter {}`、`query1::<&Counter>()`、`destroy(id)` |
| Resource | `struct` 定义布局，`var time: TimeState = default` 初始化，`time.delta` 读取，`alias` 借用 |
| Update | `system count in update { ... }` |
| 消息 | `impl Event for T {}`、`emit(value)`、`events::<T>()` |
| Plugin | 清单加载本体模块，`--mod` 加载外部模组。支持加内容、加系统和函数补丁 |

1. `neko.app` 的 `input` 阶段先运行 `poll`，消除按键自动重复，收集有序输入并记录逻辑窗口尺寸。游戏可在 `input after fit_viewport` 读取 `device.actions`，或通过 `inputs::<自己的枚举>()` 接收回放指令。
2. 模拟依次经过 `pre_update`、`update`、`post_update`。时间单位是秒，`time.delta` 使用宿主 Tick，缺省为 0.05 秒。纯模拟固定步进，窗口由实时时钟驱动。按秒结算的系统应累加时间。
3. 游戏的 `: view` 模块在 `render`、`hud` 读取提交后的只读快照。`sim` 命令不加载图形模块，方便回归测试。

一个额外的行为模组可以单独存成下列文件，再以 `--mod` 加载。

```fx
module counter.bonus : sim
use std.game.*
use neko.app.*
use counter.*

system bonus in update after count {
    for (_, item) in query1::<&Counter>() {
        if item.value % 10 == 0 { item.value += 1 }
    }
}
```

### 等距场景

启动时在模拟域调用 `frame_grid(11)`。固定方位 45°、俯角 30°，XZ 地面上整数点为格心，Y 轴向上。鼠标使用逻辑像素。`project` 和 `unproject` 实现格心与屏幕位置的双向映射，`pan` 接收像素差，`zoom_by` 接收滚轮步数。游戏的表现域调用 `begin_iso()` 后可直接用 `wgpu.gfx` 画建筑，`billboard` 使用脚底锚点绘制有深度遮挡的二维精灵。

## 立体沙盒示例

`TidePool` 独立展示两座水池、铜闸、砂子和重力。它没有依赖造物岛的素材。开启清单中的 `"voxels": true` 后，命令行自动加入体素、分层相机、流体和表现模块。

```sh
cd examples/TidePool
../../bin/neko check
../../bin/neko sim --frames 50 --dump
../../bin/neko sim --frames 50 --input '22:InputEvent:{"Key":["Space",true]}' --dump
../../bin/neko run
../../bin/neko run --mod mods/float.fx
```

空格开闸，G 切换重力，V 切换剖面。左键加砂，右键挖，滚轮缩放。启用 `float.fx` 后，砂子开局会悬空，按 G 再落下。源文件见 [pool.fx](examples/TidePool/pool.fx)、[display.fx](examples/TidePool/display.fx) 和 [float.fx](examples/TidePool/mods/float.fx)。

| 模块 | 提供的能力 |
| --- | --- |
| `neko.voxels` | 48 × 48 × 32 分层体素、材料扩展、海面连通。先 `init_blocks()` 再用 `tile_write` 初建 |
| `neko.orbit` | 射线命中 `pick`、相邻表面 `add_target`、剖面 `cut_to`、拖动 `drag_view` 和指针缩放 `magnify` |
| `neko.flow` | 用 `fluid_setup` 登记材料。游玩时用 `material_edit` 改岛，按帧调用 `flow_step`，维护流泉、熔岩反应、进排水和落砂 |
| `neko.blockview` | `terrain` 与 `tide_map` 负责分区网格和海岸。按变化分区刷新，可用逐格提交做渲染对照 |

## 项目、模组与存档

- `title`、`entry` 和非空 `plugins` 是运行清单所需字段。模块文件相对游戏目录解析。可重复使用 `--mod` 向一次启动添加多个外部模块，它们与游戏主体一同编译，重启后换用新版本。
- `id` 用于生成独立程序和用户资料目录。打包时还可设置 `displayName`、`version` 和 `saveFolder`。资源从 `assets` 的允许类型清单复制。发行版加载模组时默认另用加有 `mod-` 前缀的存档目录。
- `saveAdditions` 是按发行顺序排列的资源名组，例如 `[["lake.season"],["lake.clouds","lake.boat"]]`。较旧存档只有在完整缺少后续版本组且其余布局兼容时才补初始值。不要拆开一组或重排。它无法自动转换改名、删字段或类型改变的旧资源。
- `atelier` 和 `assistant` 分别指定可选的桌面工作室素材目录清单与角色说明。只允许引用项目 `assets` 下的文件。模型凭据应存放在用户资料目录，示例游戏无需联网或配置密钥。可选的导图、检索和脚本边界见 [Faux 桌面工作室](https://github.com/AimesSoft/Faux/blob/main/shell/wgpu/WORKSHOP.md)。

## 工具链与移植

在 NekoBako 根目录执行 `./bin/neko build` 会构建 `fauxc`、`faux-wgpu`。默认使用锁定依赖的 release 配置。修改了 Rust 后应显式重建。命令行依次检查环境变量 `FAUX_DIR`、本地单行路径文件 `.neko/faux-dir` 和同级目录 `../Faux`。原生 AOT 还需要 clang。

游戏模块用 `use std.game.*` 引入 ECS。查询单个组件使用 `query1::<Counter>()` 只读或 `query1::<&Counter>()` 可写，多组件查询对应 `query2` 到 `query4`。桌面工具默认开启 `tracks`，Linux 同时开启 `alsa`。为 Windows 打包无控制台的窗口程序时，可在 Faux 的 `shell/wgpu` 下执行 `cargo build --locked --release --features player`。

本版基于 [Faux 主线的桌面适配](https://github.com/AimesSoft/Faux/commit/aae768390a8d64c15863bb10cd1c364bf1643251)。旧项目可同时使用两个仓库各自的 `nekobako` 分支。

### 打包

以下命令从 `examples/TidePool` 运行。项目的 `neko.json` 需要包含 `id`。命令先校验源文件，再将脚本、清单与资源装入独立程序。macOS 版本会调用系统签名与归档工具。Windows 需要预先编译的 Windows 宿主。旧目录若与收据不符可改用 `--out` 输出到新位置。

```sh
../../bin/neko pack --target macos --binary ../../../Faux/shell/wgpu/target/release/faux-wgpu --zip
python ../../bin/neko pack --target windows --binary ../../../Faux/shell/wgpu/target/release/faux-wgpu.exe --zip
```

### 验证

在引擎目录运行 `python3 -m unittest discover -s tests -v`。其中 Counter 覆盖模组、输入去重和 484 次点选往返，TidePool 覆盖材料高位、空洞、重力、水闸与剖面。打包测试检查资源收录、路径、内容校验和已有文件保护。

## 许可

本仓库采用 [MIT 许可](LICENSE)。Faux 工具链和第三方依赖的许可请分别查看各自的仓库。

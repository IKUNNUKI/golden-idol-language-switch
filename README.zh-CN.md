# Golden Idol 实时语言切换

[English](README.md) | **简体中文**

这是《The Rise of the Golden Idol》的非官方模组，用于在游戏运行期间切换
**英语** 和 **繁体中文（`zh_TW`）**。

切换可以在游戏过程中进行，包括已经打开的填词卷轴。已填写的词条会按稳定的
空位 ID 和词条 ID 保留，不会因为切换语言而重置当前谜题。

> 这是玩家制作的模组，与游戏开发商、发行商没有隶属或背书关系。本仓库不包含
> 任何游戏素材。

## 功能

- 右上角显示小型 `中文` / `EN` 按钮。
- 按住鼠标右键可拖动按钮位置，松开后自动保存。
- 按 `L` 键即可切换，不需要使用鼠标。
- 模组的手动刷新只处理当前真正可见的核心游戏窗口。
- 隐藏窗口只登记状态，展开时再按最新语言刷新。
- 保留已填词条、空位 ID、空位顺序语义和谜题状态。
- 直接使用游戏自带翻译 key 重建中英文卷轴排版。
- 支持本体与 DLC 卷轴谜题，切换后词条仍可正常拖入空位。
- 避免隐藏谜题全部重建造成的明显卡顿。

## 兼容性

- 游戏：**The Rise of the Golden Idol 1.0.2**，Godot 4.3 构建。
- 同时支持 **Steam 官方版**（编译为 `.gdc` 并带 `.gd.remap`）和源码/离线版
  （明文 `.gd`）构建。
- 已在 Windows 上测试；Steam Proton 路径见
  [`docs/INSTALL.md`](docs/INSTALL.md)。
- 支持语言：英语、繁体中文（`zh_TW`）。
- 游戏原生语言菜单仍然可用；本模组只是增加一个更快的游戏内切换入口。

游戏更新可能改变脚本路径或接口。如果更新后模组失效，需要将 `src/` 中覆盖的
脚本与新版游戏脚本重新对齐。

## 安装

1. 从 Releases 下载发布包，或运行
   `python scripts/package_release.py` 自行构建。
2. 将 `LanguageSwitch_Realtime` 解压到游戏的 `mods` 目录。
3. 启动游戏，游戏自带的模组加载器会自动加载。

目录结构：

```text
mods/
└── LanguageSwitch_Realtime/
    ├── mod.cfg
    └── mod.pck
```

Windows 和 Steam Proton 的具体路径见
[`docs/INSTALL.md`](docs/INSTALL.md)。

## 从源码构建

依赖：Python 3.9 或更高版本。构建 PCK 不需要安装 Godot。

```bash
python scripts/build_pck.py
python scripts/package_release.py --version 1.1.0
```

输出：

```text
dist/
├── build/LanguageSwitch_Realtime.pck
└── GoldenIdol-LanguageSwitch-v1.1.0.zip
```

PCK 写入器固定生成 **PCK format 2 / Godot 4.3**。游戏本体无法读取新版
Godot 生成的 PCK format 4。

## 实现说明

游戏会在场景实例化时缓存一部分翻译结果：

- `ScrollText` 保存已经翻译好的卷轴文本，并根据它创建空位。
- `PhraseSlot` 会从子节点 `Phrase` 复制一份文本。
- `UnlockSummary` 只在创建时生成一次装饰词条。
- 游戏没有为这些对象提供运行时刷新路径。

本模组保留原始翻译 key，在语言变化时重建可见卷轴排版，按空位/词条 ID 恢复
已填内容，只刷新可见窗口，隐藏窗口延迟到展开时处理。

完整技术设计见：

- [`docs/IMPLEMENTATION.zh-CN.md`](docs/IMPLEMENTATION.zh-CN.md)
- [`docs/TESTING.md`](docs/TESTING.md)

## 许可证

模组自有代码、文档和构建脚本使用 MIT License，见 [`LICENSE`](LICENSE)。

`src/language_switch/overrides/` 下部分文件是对游戏脚本的修改版本，用于实现互操作；其原始
权利归游戏作者所有。再分发前请阅读 [`NOTICE.md`](NOTICE.md)。

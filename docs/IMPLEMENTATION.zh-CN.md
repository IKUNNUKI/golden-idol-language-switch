# 实现说明

本文记录这个模组如何在《The Rise of the Golden Idol》中实现运行时中英文切换。
游戏本身没有提供刷新已实例化谜题文本的接口，因此实现重点在“保留翻译 key、按
稳定 ID 重建可见填词、延迟刷新隐藏窗口”。

## 约束

游戏当前版本：

- Godot 4.3 导出，版本 `The Rise of the Golden Idol 1.0.2`；
- 自带 `user://mods` 模组加载器，可挂载 `.pck` 或 `.zip`；
- 卷轴填词在场景实例化时根据翻译 key 一次性生成；
- 文本缓存分散在多个脚本中；
- 没有公开的“重建当前谜题”接口。

因此模组由两层组成：

1. 资源覆盖：替换少量游戏脚本，保留原有逻辑并增加语言刷新能力；
2. 常驻 UI 层：提供右上角按钮、快捷键和按可见窗口刷新的调度。

## 总体结构

```text
mod.pck
├── language_switch/mod_entry.gd
├── language_switch/language_switch_layer.gd
├── language_switch/overrides/*.gd    # 修改后的游戏脚本
└── shared/ui/.../*.gd.remap          # 把原游戏路径重定向到上面的覆盖脚本
```

## Steam 官方版兼容

Steam 官方版是正常的 Godot 导出包：脚本全部编译为 `.gdc` 二进制，原 `.gd`
路径只剩一个指向 `.gdc` 的 `.gd.remap`。因此只放同路径明文 `.gd` 的做法在
官方版上会被忽略，在保留明文脚本的离线/源码构建上却正常。

构建脚本现在把覆盖实现放在 `res://language_switch/overrides/` 下，并为每个
被覆盖的游戏脚本路径生成一个 `.gd.remap`，重定向到对应覆盖脚本。模组 PCK 在
本体包之后挂载，所以模组的 remap 会替换游戏自带的 remap。

其中 `thinking_ui.gd`、`thinking_ui_card.gd`、`progress_indicator.gd` 会被比
`ModManager` 更早的 autoload 引用，模组 PCK 挂载前引擎已经缓存了原脚本，改
remap 来不及。因此语言层在遍历时还会识别仍运行基础脚本的这些节点，直接刷新
其标签（`update_progress_visually()`、库存标签、卡片标题）。`ScrollText` 和
`puzzle_state_indicator.gd` 在模组挂载后才加载，走 remap 覆盖。

```mermaid
flowchart TD
    A[ModManager 加载 mod.pck] --> B[mod_entry.gd]
    B --> C[挂到常驻 ModManager 的 CanvasLayer]
    C --> D[LanguageSwitchLayer]
    D --> E[右上角 中文 / EN 按钮]
    D --> F[隐藏窗口 visibility 监听]
    D --> G[可见窗口刷新]
    G --> H[Phrase / PhraseSlot]
    G --> I[UnlockSummary]
    G --> J[思考/状态/进度 UI]
    K[ScrollText] --> L[自身 dirty 标记与重建]
```

### 语言层为什么挂在 ModManager 下

游戏的 `ProgressManager.change_screen()` 会把 **SceneTree 根节点的最后一个
子节点** 当成旧场景释放。最初语言层直接挂在 root 末尾，因此一进入游戏场景就被
当成旧场景清掉，按钮和快捷键同时消失。

现在语言层挂在常驻的 `ModManager` 自动加载节点下；如果找不到该节点，则退回
root，并主动移动到 root 首位。

## 文本为什么不会自动更新

### ScrollText

游戏在实例化时大致执行：

1. 通过导出的 `text` 属性接收翻译 key；
2. 用 `tr(key)` 替换成当前语言文本；
3. 解析 `[id=...]` 空位标记；
4. 按当前语言语序创建 `PhraseSlot` 和普通 Label。

原脚本没有保存 key，也没有监听 `NOTIFICATION_TRANSLATION_CHANGED`。重新打开
窗口之所以正常，是因为新的场景实例在初始化时直接读取了新语言。

### PhraseSlot

`PhraseSlot` 会把子节点 `Phrase` 的文本复制到按钮。如果先刷新槽位、后刷新
`Phrase`，槽位会复制到上一种语言，表现为“第一次不切，第二次反着来”。

### UnlockSummary

“已发现”弹窗在创建时生成 `DecorativePhrase`，之后没有刷新路径。因此窗口重新
打开会正常，但保持打开时切换语言不会变化。

## ScrollText 重建流程

### 保留原始 key

```gdscript
var _source_text: String
var _source_extra_segments: Array[String]

func _set_text(value: String) -> void:
    _source_text = value
    text = tr(value)
```

`_source_text` 保存的是 key，而不是翻译结果；后续无论切换多少次，都从这个 key
重新生成。

### 可见性与 dirty 标记

收到 `NOTIFICATION_TRANSLATION_CHANGED` 后：

- 标记 `_language_dirty = true`；
- 如果当前 `is_visible_in_tree()`，延迟一帧重建；
- 如果隐藏，不重建；连接 `visibility_changed`，等展开时再重建。

这样关闭的思考窗口不会在切换时消耗性能。

### 复用空位节点

重建前先捕获：

```gdscript
saved_slots[slot_id] = slot.slotted_id
```

并把旧 `PhraseSlot` 从旧段落中摘下，按 `slot_id` 放入复用表。解析新语言的
token 时，相同 ID 直接复用原槽位，不再重新实例化 `PhraseSlot`、`Phrase`、
`Draggable`、`PuzzlePiece` 和 drop receiver。

复用时还要清除槽位里除 `Button` 以外的旧排版子节点。英文句末的 `.`、`,` 是
作为空位的额外 Label 挂上去的；如果不清除，每切一次就会多一个标点。

### 按 ID 恢复内容

新语序生成完成后：

1. 对每个有已填词条的空位，按 `slotted_id` 从数据库取词条；
2. 先更新子 `Phrase` 文本、字体和 trim 状态；
3. 再调用 `PhraseSlot.use_phrase()` 同步到槽位按钮；
4. 重新连接每个 `PuzzleComponent` 与新的 drop receiver；
5. 恢复分段可见状态；
6. 调用一次 `puzzle.validate()`。

所有恢复都按稳定的空位 ID 和词条 ID 进行，不按视觉位置，所以中英文语序不同也
不会把姓名、物品或动作放到错误的槽位。

### 重新注册拖拽接收器

复用空位时需要先把它从旧段落摘下。节点离开场景树会触发子节点的
`_exit_tree()`，而 `DropReceiver` 会在这里把自己从拖拽管理器注销。节点重新挂回
新段落后，Godot 不会再次调用 `_ready()`，因此空位看起来完全正常（颜色、允许类型
都正确），但拖拽命中检测已经找不到它。

所以每次重建结束后，会把当前所有空位的 `DropReceiver` 先从拖拽管理器移除，再
统一重新注册，确保新空位和复用空位都恰好只有一条注册记录。

### 关闭卷轴子树的自动翻译

重新生成的 Label 已经包含翻译后的文本。如果仍让 Godot 在
`TranslationServer.set_locale()` 时遍历这些控件做自动翻译，同一批文字会被处理
两遍，造成明显卡顿。

因此卷轴子树设置：

```gdscript
auto_translate_mode = Control.AUTO_TRANSLATE_MODE_DISABLED
```

内容仍由模组用 `tr()` 生成。

## 窗口级刷新

`language_switch_layer.gd` 在语言变化后延迟两帧遍历场景树，等卷轴重建和布局完成。

### 可见窗口

| 节点 | 处理方式 |
| --- | --- |
| `ScrollText` | 跳过；由自身负责重建 |
| `Phrase` | 按词条 ID 更新文本、字体 |
| `PhraseSlot` | 先更新子 Phrase，再同步到槽位 |
| `UnlockSummary` | 重建装饰词条、刷新“已发现”标签 |
| 思考/状态/进度 UI | 调用其刷新方法 |

### 隐藏窗口

遇到隐藏的 `CanvasItem` 时，不遍历其子树，也不刷新。只登记最近的隐藏根节点的
`visibility_changed`。窗口展开时：

1. 断开监听；
2. 延迟一帧；
3. 对展开的窗口做一次刷新。

检测依据是实际可见性，而不是节点名或场景类型，因此人物卡、词条栏、弹窗和后续
新增容器都能复用同一机制。

### “已发现”窗口识别

多个弹窗堆叠时，Godot 可能给同名节点自动改名。因此通过 `show_summary()` 方法
识别，而不是通过 `DialogUnlockSummary` 名称。

装饰词条按 `item_ids` 的创建顺序映射，重新调用 `Phrase.get_tr_key()` 更新文本；
假设词条继续使用与原 UI 相同的问号后缀逻辑。

## 性能数据

开发阶段的压力测试：6 个卷轴谜题，1 个可见，每个 8 个空位。

| 版本 | 切到英文 | 切到中文 |
| --- | ---: | ---: |
| 全量重建 + 全局刷新 | 723 ms | 1033 ms |
| 仅可见窗口 + 复用节点 | 238 ms | 326 ms |
| 关闭卷轴自动翻译 | 69 ms | 91 ms |

数据为无窗口运行下，从 `TranslationServer.set_locale()` 到延迟刷新结束的墙钟
时间；不同机器会有差异，重点在于相对优化幅度。当前主要耗时是可见谜题本身重建
和字体布局，而不是隐藏窗口。

## 按钮拖动

语言按钮支持按住鼠标右键拖动。按钮原本使用右上角锚点，首次拖动时会转换成
全屏 overlay 内的绝对坐标。拖动过程中位置会限制在当前视口内，并通过一个只在
拖动期间启用的 `_process` 轮询右键状态，保证鼠标移出按钮后也能继续拖动和正确
结束。

松开右键后，按钮位置会以归一化 `Vector2` 保存到
`user://language_switch_ui.cfg`。下次启动时按当前窗口尺寸恢复，因此调整窗口
大小后按钮仍然可见。左键切换和 `L` 快捷键不受影响。

## PCK 兼容性

游戏是 Godot 4.3。Godot 4.4+ 默认生成 PCK format 4，游戏无法读取。因此
`scripts/build_pck.py` 直接用 Python 写出 format 2：

- 100 字节头部；
- `GDPC` magic；
- format version `2`；
- engine version `4.3.0`；
- 路径记录按 4 字节对齐；
- 文件偏移按 16 字节对齐；
- 每个文件带 MD5。

构建不需要安装 Godot。

## 已处理的故障模式

- 切场景语言层被释放：挂到常驻自动加载节点。
- 脚本 ready 前收到语言通知：忽略，初始化完成后按当前 key 构建。
- 隐藏谜题切换：标记 dirty，展开时重建。
- 已填词条错位：按空位/词条 ID 恢复，不按位置。
- 姓名滞后一轮：先刷新 Phrase，再复制到 PhraseSlot。
- 句末标点累加：复用槽位前清除旧排版子节点。
- 同名已发现窗口漏刷：按方法识别，不按节点名。
- PCK 版本不兼容：Python 写 format 2。

## 已知限制

- 只支持英语和繁体中文（`zh_TW`）两态切换。
- 游戏原生语言菜单负责其他语言；本模组不保证其他语言的自定义 UI 也做懒刷新。
- Godot 原生 Label 仍会收到引擎级翻译通知；懒刷新策略作用于模组管理的缓存型
  谜题内容，也就是实际开销最大的部分。
- 游戏更新可能改变脚本路径、方法名或 UI 结构，需要重新对齐被覆盖的脚本。
- 依赖游戏自带模组加载器和设置存储，不修改 `game.pck`。

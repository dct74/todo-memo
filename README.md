# TodoMemo

macOS 菜单栏待办小工具。数据就是一个 Markdown 文件，菜单栏和桌面卡片里按 Markdown 渲染。

- **菜单栏**：图标常驻（未完成数在提示与旁白里），点开是列表，点圆圈勾掉直接写回文件
- **桌面卡片**：常驻桌面的浮层，拖顶栏可放到桌面任意位置，位置会被记住；默认和其他窗口同层级（菜单里可勾「置顶显示」），Esc 关闭
- **自动高度**：卡片和菜单栏面板都按条目数自动增高，超过 10 条转为滚动；文字换行不截断
- **窗口跟随内容**：折叠「已完成」或删条目后弹层/卡片立刻缩回，不会留下空白带
- **原生菜单**：`NSStatusItem` + 真正的 `NSMenu`（和 Capit 同一套），圆角/材质/高亮全由系统画；行是菜单项里的 AppKit 视图，Markdown 和勾选框都在
- **桌面卡片**：`NSGlassEffectView`（旧系统回落 `.popover` 毛玻璃），12pt 圆角
- **中英双语**：跟随系统语言（`AppleLanguages`）切换，无需改代码
- **Markdown**：`**粗体**`、`*斜体*`、`` `代码` ``、`~~删除线~~`、`[链接](url)` 都按渲染后的样子显示
- **添加**：菜单顶部和桌面卡片一样是输入框，回车添加（不用另开窗口）
- **删除已完成**：菜单和卡片都在「已完成 N」那一行右侧有个垃圾桶，点了会先确认
- **不做的**：编辑器、数据库、账号、同步、提醒推送

## 数据文件

`~/Documents/todo/todo.md`（首次启动自动创建）。用任何编辑器改它，菜单栏 1 秒内刷新。

```markdown
# 待办

- [ ] 写完周报 **周五截止**
- [x] 已完成的会折叠起来
- [ ] 任意缩进都行
  - [ ] 子项也能勾
```

勾选状态就是 `[ ]` / `[x]`，一行一条。

## 用法

- 菜单栏图标点开：列表、顶部输入框直接加一条、底部菜单
- 「桌面悬浮面板」：显示/隐藏桌面卡片；拖卡片顶部深色横条移动，下次启动停在原处
- 「用默认程序打开 todo.md」：跳到你的编辑器

## 安装

```sh
brew install --cask dct74/tap/todo-memo
```

未做 Developer ID 签名与公证：首次启动若被 Gatekeeper 拦下，执行

```sh
xattr -dr com.apple.quarantine /Applications/TodoMemo.app
```

也可以直接下载 [Releases](https://github.com/dct74/todo-memo/releases) 里的 zip 解压使用。

## 构建

```sh
bash Scripts/build-app.sh          # 产物 dist/TodoMemo.app
bash Scripts/build-icon.sh         # 重新生成 Resources/TodoMemo.icns（改了图标才需要）
bash Scripts/package-release.sh    # 产物 build/TodoMemo-<version>.zip（含签名与校验）
swift run TodoMemoChecks           # 69 项检查
open dist/TodoMemo.app
```

需要 Swift 6.x。SwiftUI 宏只随 Xcode 工具链分发，`build-app.sh` 检测到 Command Line Tools 缺宏插件时会自动用 `/Applications/Xcode.app` 的工具链。

未做 Developer ID 签名与公证，直接把 `dist/TodoMemo.app` 拖进 `/Applications` 即可使用。

## 结构

```
Sources/TodoMemoCore   TodoParser（扫 - [ ] 行、勾选回写）、TodoStore（读写 + 目录/文件监听）
                       L10n（中英文案）、ListMetrics（10 行高度上限）
Sources/TodoMemoUI     TodoListView（列表 + 行内 Markdown）、DesktopPanel（NSPanel 卡片）
                       Appearance（液态玻璃背景 / 高度上报）
Sources/TodoMemoApp    NSStatusItem + NSMenu（MenuBuilder）、AppDelegate
Tests/TodoMemoChecks   57 项检查（解析/回写/存储/文案/高度上限），swift run 直接跑
```

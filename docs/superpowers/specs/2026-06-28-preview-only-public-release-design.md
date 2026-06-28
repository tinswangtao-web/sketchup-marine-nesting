# 展开预览公开发布设计

## Goal

把当前插件发布为 `0.2.0`，对用户只暴露“展开板件预览”。“海洋板 CNC 排版”主工作流暂时隐藏，不从 SketchUp 菜单打开；内部代码保留，方便后续继续开发和恢复。

## User Experience

SketchUp 的 Extensions 菜单只出现 `展开板件预览`。用户选择完整家具后点击该菜单项，插件直接执行当前稳定的展开预览流程。旧的主对话框、快速排版、精细排版、DXF 导出入口不再作为菜单项出现。

扩展管理器中的名称也改为 `展开板件预览`，描述聚焦“识别并展开板件”，避免公开版看起来承诺 CNC 排版能力。

## Architecture

只调整加载器、菜单注册、版本和面向用户文档。现有 controller、HtmlDialog、nesting、export 和 JavaScript 排版引擎代码不删除、不重命名、不从测试中移除；隐藏动作由 `Command.register_menu` 不注册旧入口完成。

这次不改变展开预览的几何行为，也不改变已有的排版、预览和导出内部契约。

## Testing

新增或更新 loader/command 测试，证明：

1. 根加载器注册的扩展显示名为 `展开板件预览`。
2. `Command.install` 只注册 `展开板件预览` 菜单项，不注册 `海洋板 CNC 排版`。
3. 版本号为 `0.2.0`，并继续从 `marine_plywood_nesting/version.rb` 单点读取。

完成后运行 Ruby 测试、JavaScript 测试和打包验证，确保隐藏入口不破坏当前稳定功能。

## Release

使用 GitHub CLI 创建公开仓库 `sketchup-marine-nesting`，添加 `origin` remote，提交并推送当前发布范围。未跟踪的本地 `.skp` 测试模型不纳入公开仓库，除非后续明确要作为样例发布。

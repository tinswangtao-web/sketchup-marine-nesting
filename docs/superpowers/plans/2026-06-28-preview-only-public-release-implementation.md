# 展开预览公开发布 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Release `0.2.0` with only the `展开板件预览` user-facing entry visible and publish the project to a public GitHub repository.

**Architecture:** Hide the unfinished CNC workflow by changing menu registration only; keep the dialog/controller/nesting/export code in place for later work. Update the root loader metadata and docs so the public extension presents itself as the preview tool.

**Tech Stack:** Ruby SketchUp extension loader and Minitest tests, Node.js test suite, GitHub CLI.

---

### Task 1: User-Facing Loader And Menu Tests

**Files:**
- Modify: `test/unit/loader_test.rb`
- Modify: `test/integration/controller_test.rb`

- [ ] **Step 1: Write failing loader assertions**

```ruby
def test_root_loader_only_registers_support_entrypoint
  source = File.read(File.expand_path('../../marine_plywood_nesting.rb', __dir__))
  assert_includes source, "SketchupExtension.new('展开板件预览', 'marine_plywood_nesting/main')"
  assert_includes source, "EXTENSION.description = '识别并展开板件，生成 SketchUp 预览。'"
  refute_match(/require_relative .*controller/, source)
end

def test_version_is_0_2_0
  require_relative '../../marine_plywood_nesting/version'
  assert_equal '0.2.0', MarinePlywoodNesting::VERSION
  assert_match(/\A\d+\.\d+\.\d+\z/, MarinePlywoodNesting::VERSION)
end
```

- [ ] **Step 2: Write failing command menu assertions**

```ruby
def test_command_registers_only_flatten_menu_item
  model = Object.new
  command = MarinePlywoodNesting::Command
  command.reset_for_test
  FakeUI.reset
  FakeSketchupRuntime.active_model = model

  command.install(ui: FakeUI, sketchup: FakeSketchupRuntime)

  labels = FakeUI.menu_instance.items.map(&:first)
  assert_equal ['展开板件预览'], labels
  refute_includes labels, '海洋板 CNC 排版'
end
```

- [ ] **Step 3: Run red tests**

Run: `ruby -Itest test/unit/loader_test.rb test/integration/controller_test.rb`

Expected: FAIL because the loader still says `海洋板 CNC 排版`, version is `0.1.3`, and the command still registers both menu items.

### Task 2: Hide CNC Entry And Update Version

**Files:**
- Modify: `marine_plywood_nesting.rb`
- Modify: `marine_plywood_nesting/command.rb`
- Modify: `marine_plywood_nesting/version.rb`

- [ ] **Step 1: Update loader metadata**

```ruby
EXTENSION = SketchupExtension.new('展开板件预览', 'marine_plywood_nesting/main')
EXTENSION.description = '识别并展开板件，生成 SketchUp 预览。'
```

- [ ] **Step 2: Register only the flatten command**

```ruby
def register_menu
  extensions = @ui.menu('Extensions')
  extensions.add_item(FLATTEN_MENU_LABEL) { flatten_current_selection(active_model) }
end
```

- [ ] **Step 3: Update version**

```ruby
VERSION = '0.2.0'.freeze
```

- [ ] **Step 4: Run green tests**

Run: `ruby -Itest test/unit/loader_test.rb test/integration/controller_test.rb`

Expected: PASS.

### Task 3: Public Release Docs

**Files:**
- Modify: `README.md`
- Modify: `samples/README.md`
- Modify: `test/integration/package_test.rb`

- [ ] **Step 1: Update README launch and install text**

Use `dist/marine_plywood_nesting-0.2.0.rbz`, launch from `Extensions > 展开板件预览`, and describe CNC nesting/export as hidden in this public preview release.

- [ ] **Step 2: Update sample manual test text**

Replace the old `海洋板 CNC 排版` launch instruction with `展开板件预览`. Keep the deeper CNC sample notes only as future/internal workflow documentation.

- [ ] **Step 3: Assert package version is exactly 0.2.0**

```ruby
assert_equal '0.2.0', version
```

- [ ] **Step 4: Run package test**

Run: `ruby -Itest test/integration/package_test.rb`

Expected: PASS and builds `dist/marine_plywood_nesting-0.2.0.rbz`.

### Task 4: Verify And Publish

**Files:**
- Git index and GitHub remote only.

- [ ] **Step 1: Run full verification**

Run:

```bash
rake test
npm test
rake verify
```

Expected: all commands exit 0.

- [ ] **Step 2: Stage intended release files**

Run:

```bash
git add marine_plywood_nesting.rb marine_plywood_nesting/command.rb marine_plywood_nesting/version.rb README.md samples/README.md test/unit/loader_test.rb test/integration/controller_test.rb test/integration/package_test.rb docs/superpowers/plans/2026-06-28-preview-only-public-release-implementation.md
```

- [ ] **Step 3: Commit release changes**

Run:

```bash
git commit -m "release: expose flatten preview 0.2.0"
```

- [ ] **Step 4: Create public GitHub repository and push**

Run:

```bash
gh repo create sketchup-marine-nesting --public --source=. --remote=origin --push
```

If `origin` already exists after the repository is created, run `git push -u origin $(git branch --show-current)`.

# Panel Flatten Preview Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a first-stage SketchUp command that copies real 3D leaf board instances, flattens them onto the world XY plane, and lays them out with no top-view overlap while ignoring non-board leaf objects.

**Architecture:** Keep the feature Ruby-only and independent from the JavaScript nesting engine. Add a pure Ruby row layout unit, a SketchUp collector that classifies leaf objects as board or ignored, and a SketchUp builder that creates one locked `CNC 展开_*` group containing copied 3D board instances and labels.

**Tech Stack:** SketchUp Ruby API-compatible Ruby, Minitest, existing `LeafCollector`, existing `SolidAdapter`, existing `Operation` wrapper.

**Authoritative design:** `docs/superpowers/specs/2026-06-28-panel-flatten-preview-design.md`

---

## File Map

- Create `marine_plywood_nesting/flatten/layout.rb`: pure Ruby row layout for 2D bounds.
- Create `marine_plywood_nesting/sketchup/flatten_collector.rb`: leaf traversal plus board-vs-ignored classification.
- Create `marine_plywood_nesting/sketchup/flatten_builder.rb`: SketchUp operation that copies real instances, applies flatten/place transforms, labels, locks the result group, and returns stats.
- Modify `marine_plywood_nesting/sketchup/solid_adapter.rb`: add board probe helpers used by the flatten collector.
- Modify `marine_plywood_nesting/command.rb`: register `展开板件预览` menu item and dispatch the current selection to flatten builder.
- Test `test/unit/flatten_layout_test.rb`: pure layout behavior.
- Test `test/unit/flatten_collector_test.rb`: board classification and ignored count.
- Test `test/integration/flatten_builder_test.rb`: group creation, copied instance transforms, labels, rollback semantics.
- Modify `test/integration/controller_test.rb`: command menu integration for the new menu item.

## Task 1: Pure Ruby Flatten Layout

**Files:**
- Create: `marine_plywood_nesting/flatten/layout.rb`
- Create: `test/unit/flatten_layout_test.rb`

- [ ] **Step 1: Write the failing layout tests**

```ruby
# test/unit/flatten_layout_test.rb
require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/flatten/layout'

class FlattenLayoutTest < Minitest::Test
  def test_lays_out_parts_in_rows_with_spacing_and_no_overlap
    items = [
      { id: 'P1', width: 100.0, height: 50.0 },
      { id: 'P2', width: 80.0, height: 40.0 },
      { id: 'P3', width: 30.0, height: 70.0 }
    ]

    result = MarinePlywoodNesting::Flatten::Layout.new(spacing: 10.0, max_row_width: 190.0).call(items)

    assert_equal ['P1', 'P2', 'P3'], result.map { |entry| entry.fetch(:id) }
    assert_equal [0.0, 0.0], result[0].values_at(:x, :y)
    assert_equal [110.0, 0.0], result[1].values_at(:x, :y)
    assert_equal [0.0, 60.0], result[2].values_at(:x, :y)
    refute_overlap(result[0], result[1], 10.0)
    refute_overlap(result[0], result[2], 10.0)
    refute_overlap(result[1], result[2], 10.0)
  end

  def test_empty_layout_returns_empty_array
    assert_equal [], MarinePlywoodNesting::Flatten::Layout.new(spacing: 6.0).call([])
  end

  private

  def refute_overlap(a, b, spacing)
    separated =
      a.fetch(:x) + a.fetch(:width) + spacing <= b.fetch(:x) ||
      b.fetch(:x) + b.fetch(:width) + spacing <= a.fetch(:x) ||
      a.fetch(:y) + a.fetch(:height) + spacing <= b.fetch(:y) ||
      b.fetch(:y) + b.fetch(:height) + spacing <= a.fetch(:y)
    assert separated, "#{a.fetch(:id)} overlaps #{b.fetch(:id)}"
  end
end
```

- [ ] **Step 2: Run the test and verify it fails**

Run: `ruby -Itest test/unit/flatten_layout_test.rb`

Expected: FAIL with `cannot load such file -- .../marine_plywood_nesting/flatten/layout`.

- [ ] **Step 3: Implement the minimal layout**

```ruby
# marine_plywood_nesting/flatten/layout.rb
module MarinePlywoodNesting
  module Flatten
    class Layout
      DEFAULT_MAX_ROW_WIDTH = 2400.0

      def initialize(spacing:, max_row_width: DEFAULT_MAX_ROW_WIDTH)
        @spacing = Float(spacing)
        @max_row_width = Float(max_row_width)
      end

      def call(items)
        cursor_x = 0.0
        cursor_y = 0.0
        row_height = 0.0

        Array(items).map do |item|
          width = Float(item.fetch(:width))
          height = Float(item.fetch(:height))
          if cursor_x.positive? && cursor_x + width > max_row_width
            cursor_x = 0.0
            cursor_y += row_height + spacing
            row_height = 0.0
          end

          placed = item.merge(x: clean(cursor_x), y: clean(cursor_y), width: width, height: height)
          cursor_x += width + spacing
          row_height = [row_height, height].max
          placed
        end
      end

      private

      attr_reader :spacing, :max_row_width

      def clean(value)
        value.abs < 1e-9 ? 0.0 : value
      end
    end
  end
end
```

- [ ] **Step 4: Run the test and verify it passes**

Run: `ruby -Itest test/unit/flatten_layout_test.rb`

Expected: PASS.

## Task 2: Board Classification And Flatten Collector

**Files:**
- Create: `marine_plywood_nesting/sketchup/flatten_collector.rb`
- Modify: `marine_plywood_nesting/sketchup/solid_adapter.rb`
- Create: `test/unit/flatten_collector_test.rb`

- [ ] **Step 1: Write the failing collector tests**

```ruby
# test/unit/flatten_collector_test.rb
require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/sketchup/flatten_collector'

class FlattenCollectorTest < Minitest::Test
  Node = Struct.new(:persistent_id, :name, :transformation, :children, :panel_probe, keyword_init: true)
  Probe = Struct.new(:board, :width, :height, :thickness, :normal, keyword_init: true)

  class Adapter
    attr_reader :model_guid

    def initialize
      @model_guid = 'model'
    end

    def persistent_id(node) = node.persistent_id
    def name(node) = node.name
    def transformation(node) = node.transformation
    def children(node) = node.children || []
    def faces(node) = node.panel_probe ? [:face] : []
    def manifold?(_node) = true
    def panel_probe(node) = node.panel_probe
  end

  def test_collects_board_leaf_items_and_counts_ignored_non_boards
    panel = node(2, 'Side panel', probe: Probe.new(board: true, width: 100, height: 50, thickness: 18, normal: [0, 0, 1]))
    handle = node(3, 'Handle', probe: Probe.new(board: false))
    root = node(1, 'Cabinet', children: [panel, handle])

    result = MarinePlywoodNesting::Sketchup::FlattenCollector.new(Adapter.new).collect([root])

    assert_equal 1, result.items.length
    assert_equal 1, result.ignored_count
    assert_equal 'Side panel', result.items.first.name
    assert_equal 100.0, result.items.first.width
    assert_equal 50.0, result.items.first.height
    assert_equal 18.0, result.items.first.thickness
  end

  def test_empty_selection_returns_no_items
    result = MarinePlywoodNesting::Sketchup::FlattenCollector.new(Adapter.new).collect([])

    assert_equal [], result.items
    assert_equal 0, result.ignored_count
  end

  private

  def node(id, name, children: [], probe: nil)
    Node.new(
      persistent_id: id,
      name: name,
      transformation: MarinePlywoodNesting::Sketchup::LeafCollector::IDENTITY,
      children: children,
      panel_probe: probe
    )
  end
end
```

- [ ] **Step 2: Run the test and verify it fails**

Run: `ruby -Itest test/unit/flatten_collector_test.rb`

Expected: FAIL with `cannot load such file -- .../sketchup/flatten_collector`.

- [ ] **Step 3: Implement the collector**

```ruby
# marine_plywood_nesting/sketchup/flatten_collector.rb
require_relative 'leaf_collector'

module MarinePlywoodNesting
  module Sketchup
    class FlattenCollector
      Item = Struct.new(:id, :name, :instance_path, :source, :world_transform, :width, :height, :thickness, :normal, keyword_init: true)
      Result = Struct.new(:items, :ignored_count, keyword_init: true)

      def initialize(adapter)
        @adapter = adapter
        @leaf_collector = LeafCollector.new(adapter)
      end

      def collect(selection)
        ignored = 0
        items = leaf_collector.collect(selection).filter_map do |leaf|
          probe = adapter.panel_probe(leaf.node)
          unless probe&.board
            ignored += 1
            next
          end

          Item.new(
            id: leaf.id,
            name: leaf.name,
            instance_path: leaf.instance_path,
            source: leaf.node,
            world_transform: leaf.world_transform,
            width: Float(probe.width),
            height: Float(probe.height),
            thickness: Float(probe.thickness),
            normal: Array(probe.normal).map { |value| Float(value) }
          )
        end
        Result.new(items: items, ignored_count: ignored)
      end

      private

      attr_reader :adapter, :leaf_collector
    end
  end
end
```

- [ ] **Step 4: Add `SolidAdapter#panel_probe`**

In `marine_plywood_nesting/sketchup/solid_adapter.rb`, add a `PanelProbe = Struct.new(:board, :width, :height, :thickness, :normal, keyword_init: true)` constant and a `panel_probe(entity)` method:

```ruby
def panel_probe(entity)
  return PanelProbe.new(board: false) unless manifold?(entity)

  width, depth, height = dimensions_mm(entity.bounds)
  sorted = [width, depth, height].sort
  thickness = sorted[0]
  panel_width = sorted[2]
  panel_height = sorted[1]
  return PanelProbe.new(board: false) unless thickness.positive? && panel_width.positive? && panel_height.positive?
  return PanelProbe.new(board: false) unless panel_width / thickness >= 3.0 && panel_height / thickness >= 2.0
  return PanelProbe.new(board: false) if faces(entity).empty?

  normal = face_normal(principal_loop_face(entity) || faces(entity).first)
  PanelProbe.new(board: true, width: panel_width, height: panel_height, thickness: thickness, normal: normal)
rescue StandardError
  PanelProbe.new(board: false)
end
```

- [ ] **Step 5: Run the collector and existing adapter tests**

Run: `ruby -Itest test/unit/flatten_collector_test.rb test/unit/solid_adapter_test.rb`

Expected: PASS.

## Task 3: SketchUp Flatten Builder

**Files:**
- Create: `marine_plywood_nesting/sketchup/flatten_builder.rb`
- Create: `test/integration/flatten_builder_test.rb`

- [ ] **Step 1: Write the failing builder tests**

```ruby
# test/integration/flatten_builder_test.rb
require_relative '../test_helper'
require_relative '../../marine_plywood_nesting/sketchup/flatten_builder'
require_relative '../../marine_plywood_nesting/sketchup/flatten_collector'

class FlattenBuilderTest < Minitest::Test
  FakeModel = Struct.new(:operations, :active_entities, keyword_init: true) do
    def start_operation(name, disable_ui) = operations << [:start, name, disable_ui]
    def commit_operation = operations << [:commit]
    def abort_operation = operations << [:abort]
  end

  class Entities
    attr_reader :groups
    def initialize = @groups = []
    def add_group
      group = Group.new
      groups << group
      group
    end
  end

  class Group
    attr_accessor :name, :locked
    attr_reader :entities
    def initialize = @entities = GroupEntities.new
  end

  class GroupEntities
    attr_reader :instances, :texts
    def initialize
      @instances = []
      @texts = []
    end
    def add_instance(definition, transform)
      instances << [definition, transform]
    end
    def add_group(source)
      instances << [source, :copied_group]
    end
    def add_text(text, point)
      texts << [text, point]
    end
  end

  Source = Struct.new(:definition)
  Item = MarinePlywoodNesting::Sketchup::FlattenCollector::Item

  def test_builds_locked_group_with_copied_instances_labels_and_stats
    model = FakeModel.new(operations: [], active_entities: Entities.new)
    source = Source.new(:panel_definition)
    item = Item.new(id: 'P1', name: 'Side panel', source: source, width: 100, height: 50, thickness: 18, normal: [0, 0, 1])

    result = MarinePlywoodNesting::Sketchup::FlattenBuilder.new(model: model, clock: Time.utc(2026, 6, 28, 8, 9, 10)).build(
      items: [item],
      ignored_count: 2,
      spacing: 6.0
    )

    group = model.active_entities.groups.first
    assert_equal 'CNC 展开_20260628_080910', group.name
    assert_equal true, group.locked
    assert_equal [[:start, 'Build CNC flatten preview', true], [:commit]], model.operations
    assert_equal 1, group.entities.instances.length
    assert_equal :panel_definition, group.entities.instances.first.first
    assert_equal ['P1 Side panel', [50.0 / 25.4, 25.0 / 25.4, 20.0 / 25.4]], group.entities.texts.first
    assert_equal({ group_name: 'CNC 展开_20260628_080910', flattened_count: 1, ignored_count: 2 }, result)
  end

  def test_raises_when_no_items_are_available
    model = FakeModel.new(operations: [], active_entities: Entities.new)

    error = assert_raises(MarinePlywoodNesting::Sketchup::FlattenBuilder::NoPanelsError) do
      MarinePlywoodNesting::Sketchup::FlattenBuilder.new(model: model).build(items: [], ignored_count: 1, spacing: 6.0)
    end

    assert_match(/没有识别到板件/, error.message)
  end
end
```

- [ ] **Step 2: Run the test and verify it fails**

Run: `ruby -Itest test/integration/flatten_builder_test.rb`

Expected: FAIL with `cannot load such file -- .../sketchup/flatten_builder`.

- [ ] **Step 3: Implement the builder**

```ruby
# marine_plywood_nesting/sketchup/flatten_builder.rb
require_relative '../flatten/layout'
require_relative 'operation'

module MarinePlywoodNesting
  module Sketchup
    class FlattenBuilder
      class NoPanelsError < StandardError; end

      LABEL_Z_MM = 20.0

      def initialize(model:, clock: Time.now)
        @model = model
        @clock = clock
        @build_counts = Hash.new(0)
      end

      def build(items:, ignored_count:, spacing:)
        raise NoPanelsError, '没有识别到板件' if Array(items).empty?

        Operation.run(model, 'Build CNC flatten preview') do
          group = model.active_entities.add_group
          group.name = next_group_name
          group.locked = true if group.respond_to?(:locked=)
          placements = Flatten::Layout.new(spacing: spacing).call(layout_items(items))
          placements.each { |placement| add_item(group.entities, placement) }
          { group_name: group.name, flattened_count: placements.length, ignored_count: ignored_count }
        end
      end

      private

      attr_reader :model, :clock

      def next_group_name
        base = "CNC 展开_#{clock.strftime('%Y%m%d_%H%M%S')}"
        @build_counts[base] += 1
        @build_counts[base] == 1 ? base : "#{base}_v#{@build_counts[base]}"
      end

      def layout_items(items)
        items.map { |item| { id: item.id, item: item, width: item.width, height: item.height } }
      end

      def add_item(entities, placement)
        item = placement.fetch(:item)
        transform = placement_transform(placement)
        if item.source.respond_to?(:definition)
          entities.add_instance(item.source.definition, transform)
        else
          entities.add_group(item.source)
        end
        entities.add_text(label_for(item), label_point(placement)) if entities.respond_to?(:add_text)
      end

      def placement_transform(placement)
        if defined?(::Geom::Transformation)
          ::Geom::Transformation.translation([mm_to_inches(placement.fetch(:x)), mm_to_inches(placement.fetch(:y)), 0])
        else
          { x: placement.fetch(:x), y: placement.fetch(:y), z: 0.0 }
        end
      end

      def label_for(item)
        [item.id, item.name].compact.join(' ')
      end

      def label_point(placement)
        [mm_to_inches(placement.fetch(:x) + (placement.fetch(:width) / 2.0)),
         mm_to_inches(placement.fetch(:y) + (placement.fetch(:height) / 2.0)),
         mm_to_inches(LABEL_Z_MM)]
      end

      def mm_to_inches(value)
        Float(value) / 25.4
      end
    end
  end
end
```

- [ ] **Step 4: Run the builder test**

Run: `ruby -Itest test/integration/flatten_builder_test.rb`

Expected: PASS.

## Task 4: Command Entry Point

**Files:**
- Modify: `marine_plywood_nesting/command.rb`
- Modify: `test/integration/controller_test.rb`

- [ ] **Step 1: Write failing command integration tests**

Append to `test/integration/controller_test.rb`:

```ruby
def test_command_registers_flatten_menu_item
  model = Object.new
  command = MarinePlywoodNesting::Command
  command.reset_for_test
  FakeUI.reset
  FakeSketchupRuntime.active_model = model

  command.install(ui: FakeUI, sketchup: FakeSketchupRuntime)

  assert_includes FakeUI.menu_instance.items.map(&:first), '展开板件预览'
end
```

Append a second focused test to `test/integration/controller_test.rb`:

```ruby
def test_command_flatten_empty_selection_shows_actionable_message
  model = Struct.new(:selection).new([])
  command = MarinePlywoodNesting::Command
  command.reset_for_test
  FakeUI.reset
  def FakeUI.messagebox(message)
    @last_message = message
  end
  def FakeUI.last_message = @last_message
  FakeSketchupRuntime.active_model = model

  command.install(ui: FakeUI, sketchup: FakeSketchupRuntime)
  FakeUI.menu_instance.items.assoc('展开板件预览').last.call

  assert_match(/请选择完整家具后重试/, FakeUI.last_message)
end
```

- [ ] **Step 2: Run the focused command test and verify it fails**

Run: `ruby -Itest test/integration/controller_test.rb -n /flatten_menu/`

Expected: FAIL because the new menu label is not registered.

- [ ] **Step 3: Wire the command**

In `marine_plywood_nesting/command.rb`, add:

```ruby
FLATTEN_MENU_LABEL = '展开板件预览'.freeze
```

Change `register_menu` to add both existing dialog and flatten menu items:

```ruby
extensions = @ui.menu('Extensions')
extensions.add_item(MENU_LABEL) { open_dialog(active_model) }
extensions.add_item(FLATTEN_MENU_LABEL) { flatten_current_selection(active_model) }
```

Add `flatten_current_selection(model)`:

```ruby
def flatten_current_selection(model)
  selection = Array(model.selection)
  if selection.empty?
    show_message('请选择完整家具后重试。')
    return
  end

  require_relative 'sketchup/flatten_collector'
  require_relative 'sketchup/flatten_builder'
  require_relative 'sketchup/solid_adapter'
  adapter = Sketchup::SolidAdapter.new(model_guid: model_guid(model))
  collected = Sketchup::FlattenCollector.new(adapter).collect(selection)
  result = Sketchup::FlattenBuilder.new(model: model).build(
    items: collected.items,
    ignored_count: collected.ignored_count,
    spacing: Config.default.part_spacing
  )
  show_message("已展开 #{result.fetch(:flattened_count)} 块板件，忽略 #{result.fetch(:ignored_count)} 个非板件对象。")
rescue Sketchup::FlattenBuilder::NoPanelsError
  show_message('没有识别到板件。')
rescue StandardError => e
  warn("[marine_plywood_nesting] flatten failed: #{e.class}: #{e.message}")
  warn(e.backtrace.join("\n")) if e.backtrace
  show_message('展开板件失败，请打开 Ruby Console 查看详情。')
end

def show_message(message)
  @ui.messagebox(message) if @ui && @ui.respond_to?(:messagebox)
end
```

- [ ] **Step 4: Run command integration tests**

Run: `ruby -Itest test/integration/controller_test.rb`

Expected: PASS.

## Task 5: Full Verification

**Files:**
- Inspect all files changed by Tasks 1-4.

- [ ] **Step 1: Run Ruby tests**

Run: `ruby -Itest -e "Dir['test/{unit,integration}/**/*_test.rb'].sort.each { |f| require File.expand_path(f) }"`

Expected: PASS with all tests green.

- [ ] **Step 2: Run JavaScript tests**

Run: `npm test`

Expected: PASS with all JS tests green.

- [ ] **Step 3: Inspect git diff**

Run: `git status --short` and `git diff --stat`

Expected: new flatten files and focused command/adapter changes only, plus pre-existing unrelated dirty files still visible.

- [ ] **Step 4: Report result**

Summarize the command label, behavior, ignored non-board handling, tests run, and any pre-existing dirty files that remain outside this work.

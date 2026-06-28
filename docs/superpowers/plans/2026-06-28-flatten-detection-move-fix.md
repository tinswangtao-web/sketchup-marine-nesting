# Flatten Detection Move Fix Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make `展开板件预览` collect every visible leaf board by thickness presets, ignore wheels and hidden cushions, and move source board instances into the flattened layout instead of copying them.

**Architecture:** Keep the existing strict analysis path unchanged. Replace the flatten preview collector's dependency on `LeafCollector` with a flatten-specific traversal that skips hidden nodes, accepts direct-geometry groups/components whose smallest bounding dimension matches configured thickness presets, and only descends into children when the current node is not itself a board. Update the flatten builder to move each source instance with its full world transform into the flatten layout.

**Tech Stack:** SketchUp Ruby API-compatible Ruby, Minitest, existing `Config`, `ThicknessMatcher`, `Flatten::Layout`, and `Operation`.

---

## File Map

- Modify `marine_plywood_nesting/sketchup/flatten_collector.rb`: own recursive visible-node traversal, thickness preset matching, ignored counts, and board item metadata.
- Modify `marine_plywood_nesting/sketchup/solid_adapter.rb`: expose visibility checks and allow flatten panel probing without requiring SketchUp `manifold?`.
- Modify `marine_plywood_nesting/sketchup/flatten_builder.rb`: transform/move original instances rather than creating definition copies.
- Modify `marine_plywood_nesting/command.rb`: pass `Config.default` into flatten collection.
- Modify `test/unit/flatten_collector_test.rb`: regression coverage for hidden nodes, non-manifold boards, non-preset wheels, and parent-board-vs-child traversal.
- Modify `test/integration/flatten_builder_test.rb`: regression coverage for moving source instances and applying placement transforms.

## Task 1: Flatten Collector Classification

- [ ] Add failing tests showing that hidden objects are ignored, a non-manifold `18mm` board is collected, a `0.54mm` wheel is ignored, and a matching parent board is collected without descending into its decorative children.
- [ ] Run `ruby -Itest test/unit/flatten_collector_test.rb` and verify the new tests fail against the old collector.
- [ ] Implement flatten-specific traversal and thickness matching in `FlattenCollector`.
- [ ] Add public adapter helpers needed by the collector without changing the strict analysis `LeafCollector`.
- [ ] Run `ruby -Itest test/unit/flatten_collector_test.rb test/unit/solid_adapter_test.rb`.

## Task 2: Move-Based Flatten Builder

- [ ] Add failing tests showing `FlattenBuilder` transforms the original source instance instead of calling `add_instance`.
- [ ] Run `ruby -Itest test/integration/flatten_builder_test.rb` and verify the new test fails against the copy builder.
- [ ] Implement move-mode placement using the item's source entity and full world transform.
- [ ] Run `ruby -Itest test/integration/flatten_builder_test.rb`.

## Task 3: Command Wiring And Regression

- [ ] Pass `Config.default` to `FlattenCollector` from `Command.flatten_current_selection`.
- [ ] Run focused Ruby tests for flatten collector, builder, command integration, and adapter.
- [ ] Run full Ruby and JavaScript verification: `ruby -Itest test/unit/flatten_collector_test.rb test/integration/flatten_builder_test.rb test/unit/solid_adapter_test.rb`, `rake test`, and `npm test -- --runInBand`.

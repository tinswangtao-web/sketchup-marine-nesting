# 展开槽深标注 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add independent `槽深 XXXmm` labels next to blind slot contours after flatten layout.

**Architecture:** Carry pocket metadata through `FlattenCollector::Item`, using the adapter payload and existing feature extractor semantics where available. `FlattenBuilder` moves the source board as it does today, then places SketchUp text near each pocket contour in flattened top-view coordinates.

**Tech Stack:** Ruby, Minitest, SketchUp API-compatible fakes.

---

### Task 1: Failing Builder Test

**Files:**
- Modify: `test/integration/flatten_builder_test.rb`

- [ ] Add a test item with one pocket contour and assert `model.active_entities.texts` receives `槽深 6mm` beside that contour at a positive Z offset.
- [ ] Run `ruby -Itest test/integration/flatten_builder_test.rb` and confirm the new assertion fails because no slot-depth text is created yet.

### Task 2: Builder Implementation

**Files:**
- Modify: `marine_plywood_nesting/sketchup/flatten_builder.rb`
- Modify: `test/integration/flatten_builder_test.rb`

- [ ] Add pocket fields to the test item and entities fake.
- [ ] After moving a board, iterate `item.pockets` and call `model.active_entities.add_text` with formatted depth text.
- [ ] Compute label position from pocket bounds, preferring the right side and falling back above if the label would sit too close to the board outer edge.
- [ ] Run `ruby -Itest test/integration/flatten_builder_test.rb` and confirm it passes.

### Task 3: Collector Pocket Metadata

**Files:**
- Modify: `marine_plywood_nesting/sketchup/flatten_collector.rb`
- Modify: `test/unit/flatten_collector_test.rb`

- [ ] Add `pockets` to `FlattenCollector::Item`.
- [ ] Add a collector test whose adapter payload contains a blind pocket and assert the collected item carries depth and contour data.
- [ ] Run `ruby -Itest test/unit/flatten_collector_test.rb` and confirm the new test fails before implementation.
- [ ] Implement pocket extraction from adapter payload, ignoring invalid or unsupported pocket data for flattening so the move workflow remains tolerant.
- [ ] Run `ruby -Itest test/unit/flatten_collector_test.rb` and confirm it passes.

### Task 4: Verification

**Files:**
- Ruby tests touched by this change.

- [ ] Run `ruby -Itest test/integration/flatten_builder_test.rb`.
- [ ] Run `ruby -Itest test/unit/flatten_collector_test.rb`.
- [ ] Run `ruby -Itest test/integration/controller_test.rb`.
- [ ] Run the project Ruby verification command if available.

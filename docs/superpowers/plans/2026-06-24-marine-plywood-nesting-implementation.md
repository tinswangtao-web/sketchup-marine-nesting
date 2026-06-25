# Marine Plywood Nesting Plugin Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a SketchUp 2024 macOS extension that analyzes leaf-level plywood parts, nests them by thickness on configurable sheets, creates an auditable SketchUp preview, and exports one validated AutoCAD R12 DXF with export-only dogbones.

**Architecture:** Keep SketchUp API access behind adapters and represent analyzed parts as plain Ruby hashes/objects in millimetres. Run the bundled JavaScript nesting engine inside the extension's existing `UI::HtmlDialog`; Ruby sends JSON jobs and JavaScript asynchronously returns placements. Treat preview generation and DXF export as separate consumers of an immutable analyzed/nested job so export-only dogbones cannot mutate the source model or preview.

**Tech Stack:** SketchUp 2024 Ruby API, Ruby 3.2-compatible code, Minitest, `UI::HtmlDialog`/CEF 112, local HTML/CSS/JavaScript, Node.js test runner, bundled `clipper-lib`, AutoCAD R12 ASCII DXF, GBK text encoding.

**Authoritative design:** `docs/superpowers/specs/2026-06-24-marine-plywood-nesting-design.md`

**Primary API references:**
- SketchUp extension structure: <https://ruby.sketchup.com/file.extension_requirements.html>
- `UI::HtmlDialog`: <https://ruby.sketchup.com/UI/HtmlDialog.html>
- SketchUp Ruby API testing guidance: <https://developer.sketchup.com/article-testing-sketchup-extensions>

---

## File map

The implementation creates one root loader plus a same-named support directory, matching SketchUp's RBZ requirements.

```text
marine_plywood_nesting.rb                 # metadata only; registers extension
marine_plywood_nesting/
  main.rb                                 # loads code, installs command/menu/toolbar once
  version.rb                              # extension version
  THIRD_PARTY_NOTICES.md                  # bundled dependency licenses and sources
  command.rb                              # validates selection and opens controller
  controller.rb                           # analysis/nesting/preview/export workflow state machine
  config.rb                               # validated defaults and SketchUp preference persistence
  errors.rb                               # typed issues and user-facing report serialization
  model/
    part.rb                               # immutable normalized part and machining records
    job.rb                                # immutable analysis/nesting/export job records
  sketchup/
    leaf_collector.rb                     # recursive leaf instances and transform paths
    solid_adapter.rb                      # SketchUp entities -> geometry-neutral faces/edges
    analyzer.rb                           # coordinates thickness/feature analysis
    preview_builder.rb                    # locked, versioned preview group
    operation.rb                          # abort-safe SketchUp model operations
  geometry/
    vector.rb                             # testable 2D/3D numeric primitives and tolerances
    plane_frame.rb                        # part frame and A/B plane selection
    thickness_matcher.rb                  # preset matching and ambiguity reporting
    feature_extractor.rb                  # outer/through/pocket/stepped feature extraction
    dogbone.rb                            # export-copy dogbone arcs and safety envelope
  nesting/
    bridge.rb                             # asynchronous Ruby/HtmlDialog JSON bridge
    contract.rb                           # request/result validation and schema version
  export/
    export_model.rb                       # transformed export-only entities
    circle_normalizer.rb                  # export-only strict symmetric approximate-circle detection
    dxf_writer.rb                         # R12 sections, layers, polylines/arcs/text
    validator.rb                          # independent entity/count/bounds checks
    safe_writer.rb                        # temp file, fsync, validate, atomic rename
  ui/
    dialog.rb                             # HtmlDialog lifecycle and Ruby callbacks
    index.html                            # analysis/settings/actions shell
    app.js                                # UI state and callback routing
    styles.css                            # local dialog styling
    nesting/
      engine.js                           # fast/fine orchestration and deterministic seeds
      geometry.js                         # rotation, offset, collision, boundary checks
      placer.js                           # candidate placement and multi-sheet allocation
      validator.js                        # final placement invariant checks
      worker.js                           # cancellable time-sliced job loop
      vendor/clipper.js                   # pinned browser bundle from clipper-lib
test/
  test_helper.rb                          # Minitest setup and SketchUp doubles
  fixtures/                               # geometry-neutral JSON fixtures
  unit/                                   # pure Ruby unit tests
  integration/                            # adapter/controller/export integration tests
  js/                                     # Node tests for nesting engine
  sketchup/                               # tests run inside SketchUp 2024
samples/
  README.md                               # reproducible manual sample-model matrix
scripts/
  build_js.mjs                            # creates pinned browser vendor bundle
  build_rbz.rb                            # deterministic RBZ packaging
  verify.rb                               # Ruby, JS, static, and package verification
package.json                              # JS scripts and exact dependency versions
package-lock.json                         # dependency lock
Rakefile                                  # Ruby test/package commands
README.md                                 # installation, workflow, limits, verification
```

## Global implementation rules

- Store normalized geometry as millimetre `Float`s; convert SketchUp inches only at the adapter boundary.
- Use `1e-4 mm` for serialization equality and a configurable modelling tolerance (default `0.05 mm`) for geometric classification.
- Never hold raw SketchUp entity objects in `Model::Part`; retain persistent IDs and instance paths for diagnostics.
- Every mutating SketchUp action uses one operation and aborts it on cancellation or exception.
- Every nesting result is independently revalidated in JavaScript, then again in Ruby before preview/export.
- Pin all JavaScript dependencies and include their license notices in the RBZ.

### Task 1: Extension skeleton and reproducible test/build harness

**Files:**
- Create: `marine_plywood_nesting.rb`
- Create: `marine_plywood_nesting/main.rb`
- Create: `marine_plywood_nesting/version.rb`
- Create: `Rakefile`
- Create: `package.json`
- Create: `scripts/build_rbz.rb`
- Create: `scripts/verify.rb`
- Create: `test/test_helper.rb`
- Create: `test/unit/loader_test.rb`

- [ ] **Step 1: Write the failing loader/package tests**

```ruby
# test/unit/loader_test.rb
require_relative '../test_helper'

class LoaderTest < Minitest::Test
  def test_root_loader_only_registers_support_entrypoint
    source = File.read(File.expand_path('../../marine_plywood_nesting.rb', __dir__))
    assert_includes source, "SketchupExtension.new('海洋板 CNC 排版', 'marine_plywood_nesting/main')"
    refute_match(/require_relative .*controller/, source)
  end

  def test_version_is_semver
    require_relative '../../marine_plywood_nesting/version'
    assert_match(/\A\d+\.\d+\.\d+\z/, MarinePlywoodNesting::VERSION)
  end
end
```

- [ ] **Step 2: Run the test and verify the missing loader fails**

Run: `ruby -Itest test/unit/loader_test.rb`

Expected: FAIL because `marine_plywood_nesting.rb` and `version.rb` do not exist.

- [ ] **Step 3: Add the minimal registered extension and idempotent main loader**

```ruby
# marine_plywood_nesting.rb
require 'sketchup.rb'
require 'extensions.rb'

module MarinePlywoodNesting
  EXTENSION = SketchupExtension.new('海洋板 CNC 排版', 'marine_plywood_nesting/main')
  EXTENSION.description = '展开、按厚度排版海洋板并导出 CNC DXF。'
  EXTENSION.version = '0.1.0'
  EXTENSION.creator = 'Tins'
  Sketchup.register_extension(EXTENSION, true)
end
```

```ruby
# marine_plywood_nesting/version.rb
module MarinePlywoodNesting
  VERSION = '0.1.0'
end
```

Create `main.rb` with `file_loaded?(__FILE__)` protection and a single call to `Command.install`; keep the root loader metadata-only.

- [ ] **Step 4: Add deterministic commands**

Use these exact entrypoints:

```ruby
# Rakefile
require 'rake/testtask'
Rake::TestTask.new(:test) { |t| t.pattern = 'test/{unit,integration}/**/*_test.rb' }
task default: :test
task :verify do
  ruby 'scripts/verify.rb'
end
task :rbz do
  ruby 'scripts/build_rbz.rb'
end
```

```json
{
  "name": "marine-plywood-nesting",
  "private": true,
  "scripts": {
    "test": "node --test test/js/**/*.test.js",
    "build": "node scripts/build_js.mjs"
  },
  "dependencies": { "clipper-lib": "6.4.2" }
}
```

`scripts/verify.rb` must run, in order, `ruby -Itest -e "Dir['test/{unit,integration}/**/*_test.rb'].sort.each { |f| require_relative f }"`, `npm test`, `npm run build`, and `ruby scripts/build_rbz.rb`, exiting on the first non-zero status. `scripts/build_rbz.rb` must emit `dist/marine_plywood_nesting-0.1.0.rbz` containing exactly the root loader and support directory at archive root.

- [ ] **Step 5: Verify and commit**

Run: `bundle exec rake test` (or `ruby -Itest test/unit/loader_test.rb` before a Gemfile exists)

Expected: PASS.

```bash
git add marine_plywood_nesting.rb marine_plywood_nesting Rakefile package.json scripts test
git commit -m "build: scaffold SketchUp nesting extension"
```

### Task 2: Core contracts, issues, and persistent configuration

**Files:**
- Create: `marine_plywood_nesting/errors.rb`
- Create: `marine_plywood_nesting/config.rb`
- Create: `marine_plywood_nesting/model/part.rb`
- Create: `marine_plywood_nesting/model/job.rb`
- Test: `test/unit/config_test.rb`
- Test: `test/unit/model_contract_test.rb`

- [ ] **Step 1: Write failing contract tests**

Test that defaults are `1220 × 2440`, `2` edge margin, `6` part spacing, presets `[6,9,12,15,18,21,24]`, `6` cutter diameter, and that negative dimensions, zero cutter diameter, duplicate presets, missing IDs, open contours, and pocket depths outside `(0, thickness)` raise `ArgumentError`. Assert `Part` and `Job` freeze nested arrays/hashes.

```ruby
config = MarinePlywoodNesting::Config.default
assert_equal [1220.0, 2440.0, 2.0, 6.0], [config.sheet_width, config.sheet_height, config.edge_margin, config.part_spacing]
assert_raises(ArgumentError) { config.with(sheet_width: 0) }
assert_raises(ArgumentError) { Part.new(id: '', thickness: 18, outer: [[0,0],[1,0],[1,1]]) }
```

- [ ] **Step 2: Run and verify failure**

Run: `ruby -Itest test/unit/config_test.rb test/unit/model_contract_test.rb`

Expected: FAIL with missing constants.

- [ ] **Step 3: Implement immutable value objects and typed issues**

Define `Issue = Data.define(:severity, :code, :part_id, :name, :instance_path, :message, :suggestion)` and records for `Contour`, `MachiningFeature`, `Part`, `Placement`, `Sheet`, and `Job`. Constructors must normalize numeric values, close contours logically without duplicating the first point, validate schema invariants, and deep-freeze payloads. Define issue codes for every blocking condition in design section 11.

- [ ] **Step 4: Implement configuration persistence behind an adapter**

```ruby
class Config
  DICTIONARY = 'marine_plywood_nesting'.freeze
  DEFAULTS = { sheet_width: 1220.0, sheet_height: 2440.0, edge_margin: 2.0,
               part_spacing: 6.0, thickness_presets: [6,9,12,15,18,21,24],
               thickness_tolerance: 0.2, modelling_tolerance: 0.05,
               cutter_diameter: 6.0 }.freeze

  def self.load(store)
    new(**DEFAULTS.merge(store.read(DICTIONARY) || {}))
  end

  def save(store)
    store.write(DICTIONARY, to_h)
  end
end
```

Use a `SketchupPreferenceStore` in production and an in-memory store in tests. Store JSON under one key so preset arrays round-trip reliably.

- [ ] **Step 5: Run tests and commit**

Run: `ruby -Itest test/unit/config_test.rb test/unit/model_contract_test.rb`

Expected: PASS.

```bash
git add marine_plywood_nesting/{config.rb,errors.rb,model} test/unit/{config_test.rb,model_contract_test.rb}
git commit -m "feat: define nesting data contracts and configuration"
```

### Task 3: Recursive leaf collection and stable instance identity

**Files:**
- Create: `marine_plywood_nesting/sketchup/leaf_collector.rb`
- Create: `marine_plywood_nesting/sketchup/solid_adapter.rb`
- Test: `test/unit/leaf_collector_test.rb`
- Test: `test/fixtures/instance_tree.json`

- [ ] **Step 1: Write failing traversal tests**

Cover nested groups, nested component instances, repeated instances sharing a definition, transforms at every level, hidden construction geometry, empty containers, and a parent that contains both loose geometry and child containers. Assert only lowest containers with direct face geometry become parts and every physical instance is counted once.

```ruby
parts = LeafCollector.new(adapter).collect([root])
assert_equal %w[12/31 12/44/8 12/44/9], parts.map(&:instance_path)
assert_equal composed_transform, parts[1].world_transform
```

- [ ] **Step 2: Run and verify failure**

Run: `ruby -Itest test/unit/leaf_collector_test.rb`

Expected: FAIL because `LeafCollector` is missing.

- [ ] **Step 3: Implement adapter-neutral depth-first traversal**

`LeafCollector#collect(selection)` must carry `(instance_path, accumulated_transform)` down the tree. A container is a leaf only when it directly owns faces and owns no child container that itself resolves to a leaf. Produce stable IDs as `P-` plus the first 12 uppercase hex characters of SHA-256 over model GUID and persistent-ID path; do not use component names as identity.

- [ ] **Step 4: Add SketchUp adapter mapping**

`SolidAdapter` exposes only `persistent_id`, `name`, `transformation`, `children`, `faces`, `edges`, `bounds`, and `manifold?`. Convert points from inches to millimetres here. Return an `Issue(:error, :invalid_solid, ...)` when `manifold?` is false.

- [ ] **Step 5: Run tests and commit**

Run: `ruby -Itest test/unit/leaf_collector_test.rb`

Expected: PASS with repeated definition instances retained separately.

```bash
git add marine_plywood_nesting/sketchup test/unit/leaf_collector_test.rb test/fixtures/instance_tree.json
git commit -m "feat: collect leaf-level physical part instances"
```

### Task 4: Part frame, thickness classification, and A-face selection

**Files:**
- Create: `marine_plywood_nesting/geometry/vector.rb`
- Create: `marine_plywood_nesting/geometry/plane_frame.rb`
- Create: `marine_plywood_nesting/geometry/thickness_matcher.rb`
- Test: `test/unit/plane_frame_test.rb`
- Test: `test/unit/thickness_matcher_test.rb`

- [ ] **Step 1: Write failing geometry tests**

Use axis-aligned, rotated, translated, and tilted rectangular solids. Test largest parallel opposing faces, minimum oriented extent as candidate thickness, preset ambiguity, no match, planar tolerance, stable no-pocket A face, one-sided pocket A face, and two-sided pocket rejection.

```ruby
frame = PlaneFrame.build(rotated_18mm_box, tolerance: 0.05)
assert_in_delta 18.0, frame.thickness, 0.05
assert frame.world_to_local.apply(frame.a_origin).z.abs < 1e-6
assert_equal :ambiguous, ThicknessMatcher.new([17.9, 18.1], 0.2).match(18.0).status
```

- [ ] **Step 2: Run and verify failure**

Run: `ruby -Itest test/unit/plane_frame_test.rb test/unit/thickness_matcher_test.rb`

Expected: FAIL with missing geometry classes.

- [ ] **Step 3: Implement numeric primitives and frame detection**

Implement dot/cross/normalize, signed plane distance, parallel/opposed checks, polygon signed area, and transform composition without SketchUp constants. `PlaneFrame.build` groups coplanar faces, selects the maximum-area opposed parallel pair, verifies every vertex lies between them, and rejects variable thickness or non-planar side geometry.

- [ ] **Step 4: Implement explicit preset matching**

Return `Match(status: :matched, value:)` only for exactly one preset within tolerance. Return `:unmatched` or `:ambiguous` with candidate values otherwise; the analyzer converts both into blocking issues.

- [ ] **Step 5: Run tests and commit**

Run: `ruby -Itest test/unit/plane_frame_test.rb test/unit/thickness_matcher_test.rb`

Expected: PASS.

```bash
git add marine_plywood_nesting/geometry test/unit/{plane_frame_test.rb,thickness_matcher_test.rb}
git commit -m "feat: classify flat part frames and thickness"
```

### Task 5: Outer, through, pocket, and stepped-feature extraction

**Files:**
- Create: `marine_plywood_nesting/geometry/feature_extractor.rb`
- Create: `marine_plywood_nesting/sketchup/analyzer.rb`
- Test: `test/unit/feature_extractor_test.rb`
- Test: `test/integration/analyzer_test.rb`
- Create: `test/fixtures/features/*.json`

- [ ] **Step 1: Write failing feature tests**

Fixtures must cover rectangular/concave outer shapes, through holes, slots, blind holes, pockets, equal-depth merge, concentric stepped recesses, inverted face winding, tiny modelling noise, double-sided pockets, sloped bottoms, conical bottoms, curved bottoms, and disconnected solids.

```ruby
part = FeatureExtractor.new(tolerance: 0.05).extract(fixture('stepped_hole'))
assert_equal [6.0, 9.0], part.features.map(&:depth).sort
assert part.features.all? { |feature| feature.contour.closed? }
assert_equal :unsupported_sloped_bottom, extract_error(fixture('sloped_bottom')).code
```

- [ ] **Step 2: Run and verify failure**

Run: `ruby -Itest test/unit/feature_extractor_test.rb test/integration/analyzer_test.rb`

Expected: FAIL because extraction is missing.

- [ ] **Step 3: Implement topology-based extraction**

Project all A-face boundary loops into the part frame. Classify the maximum-area containing loop as outer, loops connected through to the B face as through cuts, and A-open regions with parallel planar bottoms as pockets. Compute depth by plane distance, merge depths within tolerance, retain nested contours as stepped levels, normalize outer winding counter-clockwise and holes clockwise.

- [ ] **Step 4: Implement analyzer orchestration and complete issue reporting**

`Analyzer#call(selection, config)` runs collector → solid validation → frame → thickness match → feature extraction for every leaf, accumulating all issues instead of stopping at the first. It returns an analysis job only when no error-severity issues exist and includes ID, name, persistent path, normalized contours, features, and source transform.

- [ ] **Step 5: Run tests and commit**

Run: `ruby -Itest test/unit/feature_extractor_test.rb test/integration/analyzer_test.rb`

Expected: PASS, including explicit rejection of double-sided and unsupported bottoms.

```bash
git add marine_plywood_nesting/{geometry/feature_extractor.rb,sketchup/analyzer.rb} test/unit/feature_extractor_test.rb test/integration/analyzer_test.rb test/fixtures/features
git commit -m "feat: extract normalized machining features"
```

### Task 6: JavaScript polygon kernel and nesting contract

**Files:**
- Create: `marine_plywood_nesting/nesting/contract.rb`
- Create: `marine_plywood_nesting/ui/nesting/geometry.js`
- Create: `marine_plywood_nesting/ui/nesting/validator.js`
- Create: `scripts/build_js.mjs`
- Create: `test/js/geometry.test.js`
- Create: `test/js/validator.test.js`
- Create: `test/unit/nesting_contract_test.rb`
- Modify: `package-lock.json`

- [ ] **Step 1: Install the exact dependency and build the vendored browser file**

Run: `npm install --save-exact clipper-lib@6.4.2`

Expected: `package-lock.json` pins `clipper-lib` and `npm audit` reports no unresolved high/critical runtime vulnerability. `build_js.mjs` copies the distributable to `ui/nesting/vendor/clipper.js` and preserves its license header.

- [ ] **Step 2: Write failing contract/kernel tests**

Test schema version rejection, integer scaling round-trip, arbitrary-angle rotation, true polygon offset, concave separation distance, containment collision, sheet margin, dogbone envelope inclusion, and a case where AABBs overlap but polygons do not.

```js
assert.equal(overlaps(concaveL, translatedSquare), false);
assert.equal(withinSheet(offset(square, 3), {width: 100, height: 100, margin: 2}), true);
assert.throws(() => validateRequest({schemaVersion: 99}), /schemaVersion/);
```

- [ ] **Step 3: Run and verify failure**

Run: `npm test -- test/js/geometry.test.js test/js/validator.test.js && ruby -Itest test/unit/nesting_contract_test.rb`

Expected: FAIL with missing modules/classes.

- [ ] **Step 4: Implement the shared JSON schema and exact checks**

Use schema version `1`, millimetre doubles at the bridge, and `10000` integer units/mm inside Clipper. The request includes `jobId`, sheets, parts, thickness groups, margins, spacing, mode, seed, and cancellation token. The result includes placement per input part plus per-sheet used area. Reject unknown/missing fields, duplicate/missing part IDs, non-finite coordinates, mirroring, overlap, insufficient true-contour spacing, and boundary violations.

- [ ] **Step 5: Run tests and commit**

Run: `npm test -- test/js/geometry.test.js test/js/validator.test.js && ruby -Itest test/unit/nesting_contract_test.rb`

Expected: PASS.

```bash
git add package.json package-lock.json scripts/build_js.mjs marine_plywood_nesting/{nesting/contract.rb,ui/nesting} test/js test/unit/nesting_contract_test.rb
git commit -m "feat: add polygon kernel and nesting contracts"
```

### Task 7: Fast/fine deterministic multi-sheet nesting engine

**Files:**
- Create: `marine_plywood_nesting/ui/nesting/placer.js`
- Create: `marine_plywood_nesting/ui/nesting/engine.js`
- Create: `marine_plywood_nesting/ui/nesting/worker.js`
- Test: `test/js/placer.test.js`
- Test: `test/js/engine.test.js`
- Test: `test/js/property.test.js`

- [ ] **Step 1: Write failing placement and property tests**

Cover rectangles, concave parts, multiple thicknesses, overflow to additional sheets, no hole nesting, no mirroring, edge-direction rotation candidates, fine-mode angle refinement, deterministic fixed seeds, cancellation, single part larger than usable sheet, and 200 generated polygon sets whose successful results must validate.

```js
const result = nest(request({mode: 'fast', seed: 42}));
assert.deepEqual(result, nest(request({mode: 'fast', seed: 42})));
assert.equal(new Set(result.placements.map(p => p.partId)).size, input.parts.length);
assert.equal(validateResult(input, result).length, 0);
```

- [ ] **Step 2: Run and verify failure**

Run: `npm test -- test/js/placer.test.js test/js/engine.test.js test/js/property.test.js`

Expected: FAIL because the engine is absent.

- [ ] **Step 3: Implement valid placement before optimization**

Sort by descending offset-envelope area, then stable part ID. Generate rotations from polygon edge directions; fast mode caps candidates at 24, fine mode refines the best angles at `±5°, ±2°, ±1°, ±0.25°`. Candidate translations come from sheet margin corners and touching vertices of already placed offset envelopes. Score lexicographically by sheet count, then total unused bounding area, then maximum used Y, then stable serialized placements.

- [ ] **Step 4: Add fine-mode seeded search and cooperative cancellation**

Fast mode uses one deterministic pass. Fine mode runs seeded shuffled orders in time-sliced batches, retains the best valid result, posts progress after every batch, and checks cancellation between candidates. Never use wall-clock time in scoring or seed generation. `worker.js` exposes `start(request)`, `cancel(jobId)`, and progress/result callbacks while remaining runnable under Node tests without a browser Worker.

- [ ] **Step 5: Run tests and commit**

Run: `npm test -- test/js/placer.test.js test/js/engine.test.js test/js/property.test.js`

Expected: PASS; every generated successful result passes the invariant validator.

```bash
git add marine_plywood_nesting/ui/nesting test/js
git commit -m "feat: implement fast and fine polygon nesting"
```

### Task 8: HtmlDialog bridge, lifecycle, progress, and cancellation

**Files:**
- Create: `marine_plywood_nesting/nesting/bridge.rb`
- Create: `marine_plywood_nesting/ui/dialog.rb`
- Create: `marine_plywood_nesting/ui/index.html`
- Create: `marine_plywood_nesting/ui/app.js`
- Create: `marine_plywood_nesting/ui/styles.css`
- Test: `test/unit/bridge_test.rb`
- Test: `test/js/app_bridge.test.js`

- [ ] **Step 1: Write failing asynchronous bridge tests**

Use fake dialogs to assert local-file loading, callback registration before display, JSON escaping, one in-flight job, stale callback rejection, progress forwarding, cancellation, close cleanup, and error serialization. Test that no network URL is requested.

- [ ] **Step 2: Run and verify failure**

Run: `ruby -Itest test/unit/bridge_test.rb && npm test -- test/js/app_bridge.test.js`

Expected: FAIL with missing bridge/dialog.

- [ ] **Step 3: Implement a request-ID state machine**

Register `dialog_ready`, `nesting_progress`, `nesting_complete`, `nesting_failed`, and `dialog_closed` callbacks. Send requests only after ready using `execute_script("MarineNesting.start(#{JSON.generate(request)})")`. Accept a terminal callback only when its job ID equals the active job; clear the active job exactly once. `cancel` calls `MarineNesting.cancel(jobId)` and leaves the previous valid preview untouched.

- [ ] **Step 4: Implement the local dialog shell**

The dialog has analysis, settings, progress, and result sections; quick/fine buttons remain disabled until analysis is valid; export remains disabled until a validated placement exists. All user text is in the HTML bundle. Use `set_file` with an absolute extension-local path and no CDN/font/network references.

- [ ] **Step 5: Run tests and commit**

Run: `ruby -Itest test/unit/bridge_test.rb && npm test -- test/js/app_bridge.test.js`

Expected: PASS.

```bash
git add marine_plywood_nesting/{nesting/bridge.rb,ui} test/unit/bridge_test.rb test/js/app_bridge.test.js
git commit -m "feat: connect SketchUp dialog to local nesting engine"
```

### Task 9: Command/controller workflow and analysis table

**Files:**
- Create: `marine_plywood_nesting/command.rb`
- Create: `marine_plywood_nesting/controller.rb`
- Modify: `marine_plywood_nesting/main.rb`
- Modify: `marine_plywood_nesting/ui/app.js`
- Modify: `marine_plywood_nesting/ui/index.html`
- Test: `test/integration/controller_test.rb`
- Test: `test/js/dialog_state.test.js`

- [ ] **Step 1: Write failing workflow tests**

Test empty selection, no leaves, successful analysis, all issues returned, config save/re-analysis, unmatched thickness requiring correction, quick/fine dispatch, cancellation, stale result, preview success/failure, export disabled before preview, and a second nesting run preserving prior preview.

- [ ] **Step 2: Run and verify failure**

Run: `ruby -Itest test/integration/controller_test.rb && npm test -- test/js/dialog_state.test.js`

Expected: FAIL because workflow coordination is missing.

- [ ] **Step 3: Implement explicit controller states**

Use `:idle`, `:analyzing`, `:analysis_blocked`, `:ready`, `:nesting`, `:nested`, `:previewed`, and `:exporting`. Each event validates its allowed source state. A config change invalidates analysis and placements; a cutter-diameter-only change invalidates export validation but not the visible preview.

- [ ] **Step 4: Install one command surface**

Add one Plugins-menu command and one toolbar command named `海洋板 CNC 排版`. Validate the active model selection before constructing the dialog. Keep toolbar/menu installation behind `file_loaded?` and reuse one dialog/controller per active model.

- [ ] **Step 5: Run tests and commit**

Run: `ruby -Itest test/integration/controller_test.rb && npm test -- test/js/dialog_state.test.js`

Expected: PASS.

```bash
git add marine_plywood_nesting test/integration/controller_test.rb test/js/dialog_state.test.js
git commit -m "feat: add analysis and nesting workflow"
```

### Task 10: Locked, versioned SketchUp preview

**Files:**
- Create: `marine_plywood_nesting/sketchup/operation.rb`
- Create: `marine_plywood_nesting/sketchup/preview_builder.rb`
- Test: `test/integration/preview_builder_test.rb`
- Test: `test/sketchup/preview_smoke_test.rb`

- [ ] **Step 1: Write failing preview structure tests**

Assert `CNC 排版_YYYYMMDD_HHMMSS` root naming, thickness/sheet hierarchy, sheet border, copied part geometry, through-loop helper, depth-coloured pocket helper and depth text, part ID/name text, sheet statistics, lock state, placement far from source bounds, no source mutation, new version on rerun, and operation abort on injected exception/cancellation.

- [ ] **Step 2: Run adapter tests and verify failure**

Run: `ruby -Itest test/integration/preview_builder_test.rb`

Expected: FAIL with missing preview builder.

- [ ] **Step 3: Implement abort-safe operations and preview hierarchy**

`Operation.run(model, name) { ... }` starts with `disable_ui: true`, commits only after the block completes, and aborts on every exception. `PreviewBuilder` creates geometry from normalized contours rather than transforming original component definitions. Place the total group beyond the source model's maximum X plus one sheet width, build thickness → sheet → helper groups, add material-per-depth colours, then lock the root group.

- [ ] **Step 4: Verify source immutability**

Snapshot source entity persistent IDs, definition entity counts, and transforms before building; integration tests assert the snapshot is byte-for-byte unchanged afterward. Assert preview contains no dogbone entities or labels.

- [ ] **Step 5: Run tests and commit**

Run: `ruby -Itest test/integration/preview_builder_test.rb`

Expected: PASS. Run `test/sketchup/preview_smoke_test.rb` from the SketchUp Ruby Console and expect `0 failures, 0 errors`.

```bash
git add marine_plywood_nesting/sketchup test/integration/preview_builder_test.rb test/sketchup/preview_smoke_test.rb
git commit -m "feat: build auditable locked nesting previews"
```

### Task 11: Export-only diagonal dogbones and final geometry safety

**Files:**
- Create: `marine_plywood_nesting/geometry/dogbone.rb`
- Create: `marine_plywood_nesting/export/export_model.rb`
- Create: `marine_plywood_nesting/export/circle_normalizer.rb`
- Test: `test/unit/dogbone_test.rb`
- Test: `test/unit/circle_normalizer_test.rb`
- Test: `test/integration/export_model_test.rb`

- [ ] **Step 1: Write failing dogbone tests**

Cover clockwise/counter-clockwise rectilinear inner loops, concave corner selection, convex exclusion, circular/arc exclusion, cutter radius, diagonal centre direction, duplicate/degenerate vertices, insufficient local edge length, pocket corners, neighbour collision, sheet-edge collision, and proof that input/preview contours remain frozen and unchanged.

```ruby
result = Dogbone.apply(rectangular_inner_cut, cutter_diameter: 6.0)
assert_equal 4, result.arcs.length
assert result.arcs.all? { |arc| (arc.radius - 3.0).abs < 1e-6 }
assert_equal original, rectangular_inner_cut
```

In `test/unit/circle_normalizer_test.rb`, cover export-only conversion of an even-vertex approximate circle with 24, 32, and 64 straight segments; centre from opposite-vertex midpoints; radius consistency; layer and part metadata preservation; no mutation of the input contour; and skip-with-warning cases for 23/25 odd vertices, fewer than 24 segments, existing arcs, dogbone arcs, open loops, degenerate edges, self-intersection, inconsistent opposite midpoints, and inconsistent radii.

```ruby
polygon = Fixtures.regular_polygon_vertices(
  centre: Point2D.new(120.0, 80.0),
  radius: 15.0,
  segments: 24
)
result = CircleNormalizer.normalize(
  contour: ExportContour.new(layer: 'T18_CUT', kind: :cut, vertices: polygon),
  tolerance_mm: 0.05
)
assert_equal :circle, result.entity.type
assert_in_delta 120.0, result.entity.centre.x, 1e-6
assert_in_delta 80.0, result.entity.centre.y, 1e-6
assert_in_delta 15.0, result.entity.radius, 0.05
assert_empty result.warnings

odd = Fixtures.regular_polygon_vertices(centre: Point2D.new(0.0, 0.0), radius: 10.0, segments: 25)
skipped = CircleNormalizer.normalize(
  contour: ExportContour.new(layer: 'T18_CUT', kind: :cut, vertices: odd),
  tolerance_mm: 0.05
)
assert_equal :polyline, skipped.entity.type
assert_equal 'odd_vertex_count', skipped.warnings.first.code
```

- [ ] **Step 2: Run and verify failure**

Run: `ruby -Itest test/unit/dogbone_test.rb test/unit/circle_normalizer_test.rb test/integration/export_model_test.rb`

Expected: FAIL with missing dogbone/circle normalizer/export model.

- [ ] **Step 3: Implement dogbones on a deep export copy**

Classify an eligible corner using winding-aware cross products and require both adjacent segments to be straight. Place the cutter centre along the internal angle bisector at the radius-derived distance, trim adjacent segments to tangent points, and insert one arc. Return a blocking issue with part ID and corner index when geometry is degenerate or edge length is insufficient.

- [ ] **Step 4: Implement strict symmetric approximate-circle normalization**

Add `CircleNormalizer.normalize(contour:, tolerance_mm:)`. Return the original polyline entity plus a non-blocking warning unless the contour is closed, all segments are straight, vertex count is even, segment count is at least 24, no edge is degenerate, and no dogbone/arc metadata is present. For a candidate with `n` vertices, compare each vertex `i` with vertex `(i + n / 2) % n`; all pair midpoints must match the first midpoint within `tolerance_mm`. Use that midpoint as the circle centre, compute every vertex radius, and require `max_radius - min_radius <= tolerance_mm`. Successful normalization returns an export entity `{ type: :circle, centre:, radius:, layer:, kind:, source_contour_id: }`. Odd-vertex approximate circles intentionally remain polylines and produce warning code `odd_vertex_count`; this warning does not block export.

- [ ] **Step 5: Revalidate the complete export model**

Offset dogboned cut geometry by zero for self-intersection cleanup before circle normalization, then verify closed loops, containment, sheet margin, true spacing against every other part, and sheet bounds using the same integer scale as JavaScript. Circle normalization must run only after safety validation and must not change the validation geometry used for spacing or bounds. Any geometry safety failure blocks export and identifies sheet, part, and corner when applicable; circle-normalization skips only create report warnings.

- [ ] **Step 6: Run tests and commit**

Run: `ruby -Itest test/unit/dogbone_test.rb test/unit/circle_normalizer_test.rb test/integration/export_model_test.rb`

Expected: PASS.

```bash
git add marine_plywood_nesting/{geometry/dogbone.rb,export/export_model.rb,export/circle_normalizer.rb} test/unit/dogbone_test.rb test/unit/circle_normalizer_test.rb test/integration/export_model_test.rb
git commit -m "feat: prepare export geometry"
```

### Task 12: AutoCAD R12 DXF generation, GBK fallback, and read-back validation

**Files:**
- Create: `marine_plywood_nesting/export/dxf_writer.rb`
- Create: `marine_plywood_nesting/export/validator.rb`
- Create: `marine_plywood_nesting/export/safe_writer.rb`
- Test: `test/unit/dxf_writer_test.rb`
- Test: `test/integration/dxf_roundtrip_test.rb`
- Create: `test/fixtures/dxf/expected_entities.json`

- [ ] **Step 1: Write failing DXF tests**

Assert R12 header and `$DWGCODEPAGE/ANSI_936`, legal uppercase layer names, sheet regions separated by fixed display gaps, `T18_SHEET`, `T18_CUT`, depth-normalized pocket layers such as `T18_POCKET_D6`, annotations outside cutting layers, closed polylines, dogbone arcs, normalized `CIRCLE` entities for qualifying even-vertex approximate circles, unconverted polylines plus warnings for odd-vertex approximate circles, millimetre coordinates, GBK Chinese text, stable-ID fallback warning for unencodable names, entity counts, malformed/truncated rejection, temporary cleanup, and target preservation on failure.

- [ ] **Step 2: Run and verify failure**

Run: `ruby -Itest test/unit/dxf_writer_test.rb test/integration/dxf_roundtrip_test.rb`

Expected: FAIL with missing writer/validator.

- [ ] **Step 3: Implement a narrow R12 writer**

Write `HEADER`, `TABLES/LAYER`, and `ENTITIES` sections only. Emit sheet/cut/pocket contours as closed `POLYLINE`/`VERTEX`/`SEQEND`, encode dogbone arcs with `VERTEX` group-code `42` bulges so each cut remains one connected closed contour, emit normalized approximate circles as R12 `CIRCLE` entities on the original contour layer, and emit labels as `TEXT`. Format floats with at most six decimals, normalize negative zero, and encode annotation strings with `String#encode('GBK', invalid: :replace, undef: :replace, replace: '')`; if conversion loses characters, emit only stable ID and record a warning.

- [ ] **Step 4: Implement independent read-back and atomic replacement**

`Validator` tokenizes group-code/value pairs independently of writer internals and checks terminators, declared layers, finite coordinates, closed flags, `CIRCLE` centre/radius values, expected per-layer counts, and expected bounding boxes. `SafeWriter` creates a same-directory temporary file, writes and flushes, calls `fsync`, validates it, then renames it over the target. On failure it unlinks only the temporary file and leaves an existing target untouched.

- [ ] **Step 5: Run tests and commit**

Run: `ruby -Itest test/unit/dxf_writer_test.rb test/integration/dxf_roundtrip_test.rb`

Expected: PASS, including byte-level GBK assertions.

```bash
git add marine_plywood_nesting/export test/unit/dxf_writer_test.rb test/integration/dxf_roundtrip_test.rb test/fixtures/dxf
git commit -m "feat: export validated atomic R12 DXF"
```

### Task 13: End-to-end export workflow and actionable reports

**Files:**
- Modify: `marine_plywood_nesting/controller.rb`
- Modify: `marine_plywood_nesting/ui/app.js`
- Modify: `marine_plywood_nesting/ui/index.html`
- Modify: `marine_plywood_nesting/ui/styles.css`
- Test: `test/integration/full_workflow_test.rb`
- Test: `test/js/error_report.test.js`

- [ ] **Step 1: Write failing full-workflow tests**

Drive selection → analysis → correction → quick/fine nesting → preview → cutter change → export revalidation → path selection → safe write. Cover every blocking issue from design section 11, cancellation at analysis/nesting/preview/export boundaries, error aggregation, no half-built group, no temporary DXF, and preserved last valid preview.

- [ ] **Step 2: Run and verify failure**

Run: `ruby -Itest test/integration/full_workflow_test.rb && npm test -- test/js/error_report.test.js`

Expected: FAIL until export coordination/report rendering is complete.

- [ ] **Step 3: Complete export coordination**

On export click, read current cutter diameter, create a deep export model, apply dogbones, run geometry validation, ask for a path only after validation succeeds, write safely, and return counts/warnings to the dialog. A failed export returns the controller to `:previewed`; success remains `:previewed` so the same reviewed layout may be exported again with another path or cutter diameter.

- [ ] **Step 4: Render actionable issues**

For every issue show severity, stable part ID, component name, instance path, reason, and suggestion. Selecting an issue calls Ruby to select/zoom the source instance when it still exists. Never render raw exception backtraces in the normal UI; log them to SketchUp's Ruby Console with job ID and show a stable error code.

- [ ] **Step 5: Run tests and commit**

Run: `ruby -Itest test/integration/full_workflow_test.rb && npm test -- test/js/error_report.test.js`

Expected: PASS.

```bash
git add marine_plywood_nesting test/integration/full_workflow_test.rb test/js/error_report.test.js
git commit -m "feat: complete review and export workflow"
```

### Task 14: SketchUp 2024 sample matrix and independent acceptance checks

**Files:**
- Create: `samples/README.md`
- Create: `test/sketchup/analyze_samples_test.rb`
- Create: `test/sketchup/full_flow_test.rb`
- Create: `test/fixtures/acceptance/expected.json`
- Modify: `scripts/verify.rb`

- [ ] **Step 1: Define reproducible sample construction**

Document exact dimensions and construction steps for one furniture sample containing multiple thicknesses, repeated component instances, tilted parts, concave outer contours, through holes, blind slots/holes, stepped recesses, plus separate invalid samples for double-sided pockets and sloped/curved bottoms. Record expected part count, thickness groups, feature counts, and blocking issue codes in `expected.json`.

- [ ] **Step 2: Add SketchUp-hosted assertions**

`analyze_samples_test.rb` opens each sample copy, runs analysis, compares counts/features/issues to `expected.json`, and verifies source persistent IDs/transforms. `full_flow_test.rb` runs both modes with fixed seeds, creates preview, exports to a temporary directory, reads DXF back, and asserts part/sheet/layer/depth/entity counts, including one even-vertex 24+ segment approximate circle exported as `CIRCLE` and one odd-vertex 24+ segment approximate circle preserved as a closed polyline with a non-blocking warning.

- [ ] **Step 3: Run all headless verification**

Run: `ruby scripts/verify.rb`

Expected: Ruby tests PASS, JavaScript tests PASS, bundle build PASS, RBZ structure PASS, and no generated files outside `dist/` and `marine_plywood_nesting/ui/nesting/vendor/`.

- [ ] **Step 4: Run the SketchUp 2024 macOS acceptance matrix**

Install the generated RBZ in a clean SketchUp 2024 profile. Run the two SketchUp test files from the Ruby Console and execute the documented manual flow. Expected: no source mutation; all valid leaves counted once; invalid samples blocked with specific parts; both modes cancellable; preview locked and dogbone-free; exported dogbones safe; independent DXF read-back matches `expected.json`.

- [ ] **Step 5: Commit acceptance assets**

```bash
git add samples test/sketchup test/fixtures/acceptance scripts/verify.rb
git commit -m "test: add SketchUp 2024 acceptance matrix"
```

### Task 15: Documentation, licenses, packaging, and release gate

**Files:**
- Create: `README.md`
- Create: `marine_plywood_nesting/THIRD_PARTY_NOTICES.md`
- Modify: `scripts/build_rbz.rb`
- Modify: `marine_plywood_nesting/version.rb`
- Modify: `marine_plywood_nesting.rb`
- Test: `test/integration/package_test.rb`

- [ ] **Step 1: Write failing package tests**

Assert root archive shape, matching loader/support names, no tests/node_modules/source maps, local UI assets present, vendor license present, version consistency, UTF-8 Ruby sources, no network URLs in runtime files, and extension loading with SketchUp API doubles.

- [ ] **Step 2: Run and verify failure**

Run: `ruby -Itest test/integration/package_test.rb`

Expected: FAIL until documentation/notices and final package allowlist exist.

- [ ] **Step 3: Complete user and developer documentation**

Document installation, selection/model constraints, analysis corrections, quick versus fine behavior, preview review, export/dogbone semantics, layer naming, GBK fallback, cancellation, recovery from errors, known first-version exclusions, test commands, and RBZ build. Include `clipper-lib` version/license/source in `marine_plywood_nesting/THIRD_PARTY_NOTICES.md`.

- [ ] **Step 4: Enforce an allowlisted package and aligned release version**

The builder may include only the top-level `marine_plywood_nesting.rb` and files below the top-level `marine_plywood_nesting/` support folder: Ruby files, local UI HTML/CSS/JavaScript, and `THIRD_PARTY_NOTICES.md`. The archive must therefore expose exactly two top-level entries. Read the version from `version.rb` and assert the root extension metadata matches it rather than duplicating an unchecked literal.

- [ ] **Step 5: Run the final release gate and commit**

Run: `ruby scripts/verify.rb && git diff --check && git status --short`

Expected: all automated checks PASS; only the intended documentation/package changes are uncommitted before the commit.

```bash
git add README.md marine_plywood_nesting/THIRD_PARTY_NOTICES.md scripts/build_rbz.rb marine_plywood_nesting.rb marine_plywood_nesting/version.rb test/integration/package_test.rb
git commit -m "docs: prepare marine nesting RBZ release"
```

## Final acceptance gate

- [ ] Run `ruby scripts/verify.rb`; expect zero failures and a deterministic RBZ under `dist/`.
- [ ] Install the RBZ into SketchUp 2024 macOS from a clean profile.
- [ ] Run the valid and invalid sample matrix and save the generated acceptance report.
- [ ] Open the final DXF in an independent parser/viewer and compare part count, sheet count, layers, depths, closed contours, normalized CIRCLE entities, preserved odd-vertex approximate-circle polylines, and coordinates with the internal export manifest.
- [ ] Confirm the original model's persistent IDs, definition entity counts, and instance transforms are unchanged.
- [ ] Confirm cancellation at analysis, quick nesting, fine nesting, preview generation, and export leaves no temporary group/file.
- [ ] Confirm no runtime network request occurs and the extension works with network disabled.

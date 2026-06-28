# 展开板件预览 for SketchUp

SketchUp 2024 macOS extension for selecting a furniture assembly, identifying flat board parts, and building a flattened SketchUp preview for review.

This public `0.2.0` release only exposes `展开板件预览`. The earlier CNC nesting, layout dialog, and DXF export workflow remains in the codebase for future development, but its user-facing menu entry is hidden.

## Install

1. Build the package with `ruby scripts/verify.rb`.
2. In SketchUp 2024, open Extension Manager and install `dist/marine_plywood_nesting-0.2.0.rbz`.
3. Restart SketchUp if the menu item does not appear.
4. Launch from `Extensions > 展开板件预览`.

## Model Requirements

- Select the complete furniture assembly, not individual boards.
- Leaf-level groups or component instances are treated as physical parts.
- Parts must be flat, constant-thickness solids.
- Multiple thickness presets are used to decide which leaf objects are boards.
- Non-board objects are ignored and reported in the completion message.

## Workflow

1. Select the top-level assembly.
2. Run `Extensions > 展开板件预览`.
3. Review the locked preview group named `CNC 展开_YYYYMMDD_HHMMSS`.
4. Check the board layout, labels, and ignored-object count in SketchUp.

## Preview Semantics

- The preview is created in a new locked group next to the selected assembly.
- Each recognized board gets a stable label and is laid flat for top-view checking.
- Hidden objects and non-board objects are ignored.
- Current preview behavior may move recognized source board instances into the flattened result; test against a copy of important models.

## Hidden CNC Workflow

The repository still contains analysis, nesting, preview, export, and JavaScript placement code from the earlier prototype. Those paths are not exposed in the SketchUp menu in `0.2.0`.

## Errors And Recovery

If no boards are recognized, the command reports `没有识别到板件。`. Normal UI errors do not display Ruby backtraces; detailed diagnostics are written to SketchUp's Ruby Console.

## Development

- Ruby tests: `ruby -Itest -e "Dir['test/{unit,integration}/**/*_test.rb'].sort.each { |f| require File.expand_path(f) }"`
- JavaScript tests: `npm test`
- Build vendored JS: `npm run build`
- Build RBZ: `ruby scripts/build_rbz.rb`
- Full gate: `ruby scripts/verify.rb`

SketchUp-hosted acceptance scripts live in `test/sketchup/`. Run them from the SketchUp Ruby Console against copies of the samples described in `samples/README.md`.

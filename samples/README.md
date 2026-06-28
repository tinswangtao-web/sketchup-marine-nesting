# SketchUp 2024 Acceptance Sample Matrix

These samples are construction recipes for a clean SketchUp 2024 macOS profile. Keep the source models as review fixtures and run the SketchUp-hosted tests in `test/sketchup/` against copies.

## `valid_mixed_cabinet`

Build one furniture assembly group containing six physical leaf parts:

- Two repeated 18 mm side-panel component instances, each 500 x 700 mm, with one 80 mm through circle approximated by 24 straight edges.
- One 18 mm shelf, 460 x 300 mm, tilted 12 degrees around the model X axis.
- One 12 mm back panel, 480 x 690 mm, with a 120 x 40 mm blind slot, 6 mm deep.
- One 9 mm concave access cover, 300 x 220 mm, with a rectangular notch in the outer contour.
- One 18 mm rail, 420 x 80 mm, with a stepped recess: 6 mm and 9 mm flat-bottom levels.

Expected preview-only release behavior: recognized board leaves are flattened into a locked `CNC 展开_*` group, non-board leaves are ignored, and repeated component instances are counted as separate physical boards.

Internal CNC workflow regression target for later releases: fast and fine nesting both produce valid placements, preview group is locked and does not contain dogbone geometry, export writes one R12 DXF, the even 24-segment circle exports as `CIRCLE`, and an odd 25-segment approximate circle fixture remains a closed polyline with an `odd_vertex_count` warning.

## `invalid_double_sided_pocket`

Build one 18 mm board with a 5 mm flat-bottom pocket opened from the A face and another 5 mm flat-bottom pocket opened from the B face.

Expected result: analysis is blocked with `double_sided_pocket`, identifying the part ID, component name, and instance path.

## `invalid_sloped_bottom`

Build one 18 mm board with a pocket whose bottom face is not parallel to the board face.

Expected result: analysis is blocked with `unsupported_sloped_bottom`, identifying the part ID, component name, and instance path.

## Manual Acceptance Flow

1. Install `dist/marine_plywood_nesting-0.2.0.rbz` into a clean SketchUp 2024 macOS profile.
2. Open a copy of `valid_mixed_cabinet`, select the top-level assembly, and launch `Extensions > 展开板件预览`.
3. Confirm SketchUp creates one locked `CNC 展开_*` group.
4. Confirm recognized board leaves are laid flat with readable labels.
5. Confirm hidden or non-board objects are ignored and the completion message reports both flattened and ignored counts.
6. Repeat the command on invalid samples and confirm it either reports `没有识别到板件。` or ignores unsupported objects without opening the hidden CNC dialog.

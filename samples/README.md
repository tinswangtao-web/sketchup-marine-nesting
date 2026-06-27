# SketchUp 2024 Acceptance Sample Matrix

These samples are construction recipes for a clean SketchUp 2024 macOS profile. Keep the source models as review fixtures and run the SketchUp-hosted tests in `test/sketchup/` against copies.

## `valid_mixed_cabinet`

Build one furniture assembly group containing six physical leaf parts:

- Two repeated 18 mm side-panel component instances, each 500 x 700 mm, with one 80 mm through circle approximated by 24 straight edges.
- One 18 mm shelf, 460 x 300 mm, tilted 12 degrees around the model X axis.
- One 12 mm back panel, 480 x 690 mm, with a 120 x 40 mm blind slot, 6 mm deep.
- One 9 mm concave access cover, 300 x 220 mm, with a rectangular notch in the outer contour.
- One 18 mm rail, 420 x 80 mm, with a stepped recess: 6 mm and 9 mm flat-bottom levels.

Expected analysis: 6 leaf parts, thickness groups 9, 12, and 18 mm, one repeated component definition counted twice, no blocking issues, and no mutation of persistent_id paths or transforms after preview/export.

Expected full flow: fast and fine nesting both produce valid placements, preview group is locked and does not contain dogbone geometry, export writes one R12 DXF, the even 24-segment circle exports as `CIRCLE`, and an odd 25-segment approximate circle fixture remains a closed polyline with an `odd_vertex_count` warning.

## `invalid_double_sided_pocket`

Build one 18 mm board with a 5 mm flat-bottom pocket opened from the A face and another 5 mm flat-bottom pocket opened from the B face.

Expected result: analysis is blocked with `double_sided_pocket`, identifying the part ID, component name, and instance path.

## `invalid_sloped_bottom`

Build one 18 mm board with a pocket whose bottom face is not parallel to the board face.

Expected result: analysis is blocked with `unsupported_sloped_bottom`, identifying the part ID, component name, and instance path.

## Manual Acceptance Flow

1. Install `dist/marine_plywood_nesting-0.1.0.rbz` into a clean SketchUp 2024 macOS profile.
2. Open a copy of `valid_mixed_cabinet`, select the top-level assembly, and launch `Extensions > 海洋板 CNC 排版`.
3. Run analysis, fast nesting, preview, fine nesting, preview, cutter diameter change, and DXF export.
4. Confirm no source geometry, persistent IDs, definition entity counts, or instance transforms changed.
5. Run cancellation during analysis, quick nesting, fine nesting, preview generation, and export; confirm no temporary groups or files remain.
6. Open the DXF in an independent viewer/parser and compare entity counts, layers, depths, closed contours, `CIRCLE` entities, preserved odd approximate-circle polylines, and coordinates with `test/fixtures/acceptance/expected.json`.
7. Repeat analysis for invalid samples and confirm the blocking issue codes match the matrix.

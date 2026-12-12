# Circuit Rally GT collection
Four original vehicle candidates, generated with Tripo H3.1 and Segment, normalized and decimated in Blender.
All twelve GLBs passed Godot headless wheel pivot, orientation and rotation tests.
Each car has three discrete LOD meshes, forward -Z, four named wheel pivots, and baked PBR liveries.
Lengths normalized to 4.46 m for preview; physical dimensions, suspension and collision compatibility require integration review.
Run: godot --path . scenes/development/art_studio_gt_r1.tscn
Test: godot --headless --path . --script tests/presentation/gt_collection_smoke.gd
Controls: F1-F4 vehicle, 1-3 LOD, arrows orbit, space spin.
Pending: visual QA, performance benchmark, paint contract, automatic LOD, license review before public publication.

## Race preview
The art branch substitutes the four GT candidates into the six-car grid, scales visuals to the existing collision footprint, preserves wheel rest heights, and provides distance-based LOD switching and projected headlights. Physics files are unchanged. Visual QA, frame-rate measurements and definitive paint/light integration remain pending.
## Provenance
AI-generated via Higgsfield/Tripo paid credits, with Blender preparation. Provider terms: https://higgsfield.ai/terms-of-use-agreement and https://studio.tripo3d.ai/sitehost-legal/legal-center/ . No separate open-source asset license is asserted here; confirm redistribution/licensing scope before a public release.

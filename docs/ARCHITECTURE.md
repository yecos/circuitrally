# Arquitectura inicial
Mapa del código existente (no implica una refactorización).
- scenes/main.tscn y scripts/demo_world.gd: entrada y composición del mundo.
- arcade_car.gd, ai_racer.gd: conducción y rivales.
- race_manager.gd, replay_manager.gd, race_camera.gd: carrera, repetición y cámara.
- track_spline.gd, terrain_builder.gd: pista y terreno.
- asset_library.gd, race_car_visual.gd, world_materials.gd: recursos y presentación.
- engine_audio.gd, vehicle_fx_audio.gd, storm_audio.gd: audio.
- hermes_runtime_bridge.gd: interfaz con Hermes; infraestructura externa no incluida.
- assets/generated: GLB; tools/generate_assets_blender.py: generador.
- tests: pruebas SceneTree ejecutables por Godot.
Consultar V5_TRACK_EDITOR.md, V7_DRIVING_PHYSICS.md y V7_2_COLLISIONS_AI.md para detalles existentes.

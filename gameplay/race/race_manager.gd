class_name RaceManager3D
extends Node

@export var total_laps: int = 3
@export var ceremony_enabled: bool = true
@export var full_formation_lap: bool = false
@export var formation_duration: float = 4.8
@export var formation_speed_mps: float = 15.0
@export var full_formation_speed_mps: float = 22.0
@export var pre_grid_hold: float = 0.9
@export var start_light_interval: float = 0.62
@export var lights_out_hold: float = 0.95

signal race_phase_changed(phase: String)
signal race_flag_changed(flag: String)

## Contrato de solo lectura para la presentación. Se actualiza con publish_state().
var state: RaceState = RaceState.new()

var track: TrackSpline
var player: ArcadeCarController3D
var ai_racers: Array[AIRacer3D] = []

var player_lap: int = 0
var current_position: int = 1
var current_sector: int = 1
var best_lap_time: float = 0.0
var current_lap_time: float = 0.0
var last_lap_time: float = 0.0
var last_sector_time: float = 0.0

var race_phase: String = "formation"
var flag_state: String = "yellow"
var start_lights_on: int = 0
var race_started: bool = false

var _last_ratio: float = 0.0
var _lap_started_at: int = 0
var _sector_started_at: int = 0
var _last_sector: int = 1

var _phase_elapsed: float = 0.0
var _grid_transforms: Dictionary = {}
var _grid_ai_laps: Dictionary = {}
var _ai_original_speed_mps: Dictionary = {}
var _ceremony_initialized: bool = false
var _formation_last_ratio: float = 0.0
var _formation_laps: int = 0

func _ready() -> void:
	if player and track:
		_last_ratio = track.get_progress_ratio(player.global_position)
		current_sector = track.get_sector_index(player.global_position)
		_last_sector = current_sector

	_lap_started_at = Time.get_ticks_msec()
	_sector_started_at = _lap_started_at

	if ceremony_enabled and player and track:
		begin_race_ceremony()
	else:
		_enter_race()

func _process(delta: float) -> void:
	if player == null or track == null:
		return
	if player.replay_mode:
		return

	if race_phase != "race" and race_phase != "finished":
		_update_ceremony(delta)
	else:
		_update_race_progress()
	publish_state()

## Copia la competición al contrato que lee la presentación.
func publish_state() -> void:
	state.position = current_position
	state.lap = player_lap
	state.total_laps = total_laps
	state.sector = current_sector
	state.current_lap_time = current_lap_time
	state.last_lap_time = last_lap_time
	state.best_lap_time = best_lap_time
	state.last_sector_time = last_sector_time

func begin_race_ceremony() -> void:
	if player == null or track == null:
		return

	_grid_transforms.clear()
	_grid_ai_laps.clear()
	_ai_original_speed_mps.clear()
	_grid_transforms[player.get_instance_id()] = player.global_transform

	var player_grid_ratio := track.get_progress_ratio(player.global_position)
	for ai in ai_racers:
		_grid_transforms[ai.get_instance_id()] = ai.global_transform
		_ai_original_speed_mps[ai.get_instance_id()] = ai.speed_mps
		var ai_grid_ratio := track.get_progress_ratio(ai.global_position)
		var ai_grid_lap := _grid_lap_relative_to_player(ai_grid_ratio, player_grid_ratio)
		_grid_ai_laps[ai.get_instance_id()] = ai_grid_lap
		ai.reset_race_progress(ai_grid_ratio, ai_grid_lap)

	var formation_speed := full_formation_speed_mps if full_formation_lap else formation_speed_mps
	player.reset_dynamics()
	player.input_enabled = false
	player.autopilot_enabled = true
	player.autopilot_target_speed = formation_speed

	for ai in ai_racers:
		ai.reset_dynamics()
		ai.autopilot_enabled = true
		ai.speed_mps = formation_speed * 0.94
		ai.autopilot_target_speed = formation_speed * 0.94

	race_started = false
	player_lap = 0
	current_lap_time = 0.0
	start_lights_on = 0
	_phase_elapsed = 0.0
	_formation_laps = 0
	_formation_last_ratio = track.get_progress_ratio(player.global_position)
	_ceremony_initialized = true
	_set_phase("formation")
	set_flag_state("yellow")
	_publish_start_lights()

func _update_ceremony(delta: float) -> void:
	if not _ceremony_initialized:
		return

	_phase_elapsed += delta

	match race_phase:
		"formation":
			var formation_ratio := track.get_progress_ratio(player.global_position)
			if _formation_last_ratio > 0.88 and formation_ratio < 0.12:
				_formation_laps += 1
			_formation_last_ratio = formation_ratio
			var formation_complete := (
				_formation_laps >= 1 if full_formation_lap
				else _phase_elapsed >= formation_duration
			)
			if formation_complete:
				_restore_grid()
				_phase_elapsed = 0.0
				_set_phase("grid")
				set_flag_state("yellow")
		"grid":
			if _phase_elapsed >= pre_grid_hold:
				_phase_elapsed = 0.0
				start_lights_on = 0
				_set_phase("lights")
				_publish_start_lights()
		"lights":
			var target_count := mini(5, int(floor(_phase_elapsed / start_light_interval)) + 1)
			if target_count != start_lights_on:
				start_lights_on = target_count
				_publish_start_lights()

			var all_lights_time := start_light_interval * 5.0
			if start_lights_on >= 5 and _phase_elapsed >= all_lights_time + lights_out_hold:
				_enter_race()

func _restore_grid() -> void:
	if player and _grid_transforms.has(player.get_instance_id()):
		player.global_transform = _grid_transforms[player.get_instance_id()]
		player.reset_dynamics()
		player.autopilot_enabled = false
		player.input_enabled = false

	for ai in ai_racers:
		if _grid_transforms.has(ai.get_instance_id()):
			ai.global_transform = _grid_transforms[ai.get_instance_id()]
			ai.reset_dynamics()
			ai.autopilot_enabled = false
			var grid_ratio := track.get_progress_ratio(ai.global_position)
			var grid_lap := int(_grid_ai_laps.get(ai.get_instance_id(), 0))
			ai.reset_race_progress(grid_ratio, grid_lap)

func _enter_race() -> void:
	_phase_elapsed = 0.0
	start_lights_on = 0
	_publish_start_lights()

	if player:
		player.reset_dynamics()
		player.autopilot_enabled = false
		player.input_enabled = true

	for ai in ai_racers:
		if _ai_original_speed_mps.has(ai.get_instance_id()):
			ai.speed_mps = float(_ai_original_speed_mps[ai.get_instance_id()])
		ai.autopilot_enabled = true

	race_started = true
	_ceremony_initialized = true
	_set_phase("race")
	set_flag_state("green")
	_reset_timing_only()

func _grid_lap_relative_to_player(racer_ratio: float, player_ratio: float) -> int:
	var delta := racer_ratio - player_ratio
	if delta > 0.5:
		# Racer is just before start/finish while player is just after it.
		return -1
	if delta < -0.5:
		# Racer is just after start/finish while player is just before it.
		return 1
	return 0

func _update_race_progress() -> void:
	var now := Time.get_ticks_msec()
	var ratio := track.get_progress_ratio(player.global_position)
	current_sector = track.get_sector_index(player.global_position)
	current_lap_time = float(now - _lap_started_at) / 1000.0

	if current_sector != _last_sector:
		last_sector_time = float(now - _sector_started_at) / 1000.0
		_sector_started_at = now
		_last_sector = current_sector

	if _last_ratio > 0.88 and ratio < 0.12:
		player_lap += 1
		last_lap_time = current_lap_time
		if best_lap_time <= 0.0 or last_lap_time < best_lap_time:
			best_lap_time = last_lap_time
		_lap_started_at = now
		_sector_started_at = now
		current_lap_time = 0.0

	_last_ratio = ratio
	var player_total := float(player_lap) + ratio

	current_position = 1
	for ai in ai_racers:
		if ai.total_progress() > player_total:
			current_position += 1

	if player_lap >= total_laps and race_phase != "finished":
		_set_phase("finished")
		set_flag_state("checkered")

func set_flag_state(value: String) -> bool:
	var normalized := value.to_lower()
	if not normalized in ["green", "yellow", "red", "checkered"]:
		return false
	flag_state = normalized
	state.flag = flag_state
	state.flag_changed.emit(flag_state)
	race_flag_changed.emit(flag_state)
	return true

func _set_phase(new_phase: String) -> void:
	if race_phase == new_phase:
		return
	race_phase = new_phase
	state.phase = race_phase
	state.phase_changed.emit(race_phase)
	race_phase_changed.emit(race_phase)

func reset_session() -> void:
	player_lap = 0
	current_position = 1
	current_sector = 1
	best_lap_time = 0.0
	current_lap_time = 0.0
	last_lap_time = 0.0
	last_sector_time = 0.0
	_reset_timing_only()

func restart_race_ceremony() -> void:
	reset_session()
	begin_race_ceremony()

func _reset_timing_only() -> void:
	_last_ratio = track.get_progress_ratio(player.global_position) if track and player else 0.0
	_last_sector = track.get_sector_index(player.global_position) if track and player else 1
	current_sector = _last_sector
	_lap_started_at = Time.get_ticks_msec()
	_sector_started_at = _lap_started_at

func snapshot() -> Dictionary:
	return {
		"lap": player_lap,
		"position": current_position,
		"sector": current_sector,
		"current_lap_time": snappedf(current_lap_time, 0.001),
		"last_lap_time": snappedf(last_lap_time, 0.001),
		"best_lap_time": snappedf(best_lap_time, 0.001),
		"last_sector_time": snappedf(last_sector_time, 0.001),
		"race_phase": race_phase,
		"flag_state": flag_state,
		"start_lights": start_lights_on
	}

func _publish_start_lights() -> void:
	state.start_lights = start_lights_on
	state.start_lights_changed.emit(start_lights_on, false)

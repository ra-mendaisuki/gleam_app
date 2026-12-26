//// Pure Functional Simulation Engine for Starlight Pipeworks.
//// Handles pulse emission, optical routing, pattern-matching prisms,
//// synchronous beam fusion, resonance charging, and tile editing.

import gleam/dict.{type Dict}
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import starlight/types.{
  type Coord, type Pulse, type SimState, type SoundEvent, type StarColor,
  type Tile, type TileKind, type Tool, Chord, ColorLens, ColorPrism, Cyan, East,
  EmitSound, FizzleSound, FuseSound, FusionCore, HarmonicBell, LucyPink,
  MirrorBack, MirrorSlash, NebulaWall, PhaseDelay, PrismSound, Pulsar, Pulse,
  ReflectSound, ResonateSound, Resonator, SimState, SolarGold, SoundEvent,
  Splitter, Tile, ToolEraser, TransformSound, VictoryFanfare, Violet,
  fuse_two_colors, in_bounds, max_pulses, next_color, next_waveform,
  reflect_back, reflect_slash, resonance_decay_ticks, resonance_max, step_coord,
  tool_to_default_tile, turn_left, turn_right,
}

pub fn new_sim(initial_tiles: List(#(Coord, Tile))) -> SimState {
  SimState(
    tick: 0,
    next_pulse_id: 1,
    tiles: dict.from_list(initial_tiles),
    pulses: [],
    sounds: [],
    solved: False,
    just_solved: False,
  )
}

/// Reset active beams and resonator charges while keeping all placed tiles!
pub fn reset_beams(state: SimState) -> SimState {
  let reset_tiles =
    dict.map_values(state.tiles, fn(_coord, tile) {
      case tile.kind {
        Resonator(rc, rw, _, _) -> Tile(..tile, kind: Resonator(rc, rw, 0, 0))
        _ -> tile
      }
    })
  SimState(
    tick: 0,
    next_pulse_id: 1,
    tiles: reset_tiles,
    pulses: [],
    sounds: [],
    solved: False,
    just_solved: False,
  )
}

/// Advance the entire universe by 1 discrete musical beat!
pub fn step(state: SimState) -> SimState {
  let current_tick = state.tick
  let next_tick = current_tick + 1

  // 1. Drop pulses that finished their absorption animation on the previous tick,
  //    release pulses that finished orbiting a PhaseDelay, and move active pulses 1 tile.
  let #(moved_candidates, holding_orbits) =
    advance_existing_pulses(state.pulses)

  // 2. Emit fresh pulses from all Pulsars matching `current_tick % period == 0`.
  let #(emitted_candidates, next_id_after_emit, emit_sounds) =
    emit_from_pulsars(state.tiles, current_tick, state.next_pulse_id)

  let all_entering = list.append(moved_candidates, emitted_candidates)

  // 3. Separate pulses entering FusionCore cells so we can fuse 2+ simultaneous arrivals!
  let #(fusion_arrivals, normal_entering) =
    partition_fusion_arrivals(all_entering, state.tiles)

  let #(fusion_pulses, next_id_after_fusion, fusion_sounds) =
    resolve_fusions(fusion_arrivals, state.tiles, next_id_after_emit)

  // 4. Route all normal entering pulses through Mirrors, Splitters, ColorPrisms,
  //    ColorLenses, HarmonicBells, PhaseDelays, Resonators, and NebulaWalls!
  let #(routed_pulses, updated_tiles, next_id_final, route_sounds) =
    route_entering_pulses(
      normal_entering,
      state.tiles,
      next_id_after_fusion,
      [],
      [],
    )

  // 5. Decay idle Resonators that haven't received a matching pulse recently.
  let decayed_tiles = tick_resonator_decay(updated_tiles, normal_entering)

  // 6. Deduplicate & cap active pulses so closed feedback loops become rhythmic
  //    musical oscillators instead of infinite exponential explosions!
  let combined_pulses =
    holding_orbits
    |> list.append(fusion_pulses)
    |> list.append(routed_pulses)
    |> deduplicate_and_cap_pulses(max_pulses)

  // 7. Check puzzle constellation victory (all Resonators on board at max charge,
  //    provided there is at least 1 Resonator with requirements or in puzzle context).
  let all_resonators_full = check_all_resonators_charged(decayed_tiles)
  let newly_solved = all_resonators_full && !state.solved
  let final_solved = state.solved || all_resonators_full

  let base_sounds =
    emit_sounds
    |> list.append(fusion_sounds)
    |> list.append(route_sounds)

  let final_sounds = case newly_solved {
    True -> [
      SoundEvent(VictoryFanfare, SolarGold, Chord, 7, 4),
      ..base_sounds
    ]
    False -> base_sounds
  }

  SimState(
    tick: next_tick,
    next_pulse_id: next_id_final,
    tiles: decayed_tiles,
    pulses: combined_pulses,
    sounds: deduplicate_sounds(final_sounds),
    solved: final_solved,
    just_solved: newly_solved,
  )
}

fn advance_existing_pulses(
  pulses: List(Pulse),
) -> #(List(Pulse), List(Pulse)) {
  use #(moving, orbiting), p <- list.fold(pulses, #([], []))
  case p.absorbed {
    True -> #(moving, orbiting)
    False ->
      case p.holding {
        True -> {
          // Spends this beat orbiting in place inside PhaseDelay!
          let orbiter =
            Pulse(..p, prev_pos: p.pos, pos: p.pos, holding: False)
          #(moving, [orbiter, ..orbiting])
        }
        False -> {
          let target = step_coord(p.pos, p.dir)
          case in_bounds(target) {
            True -> #([Pulse(..p, prev_pos: p.pos, pos: target), ..moving], orbiting)
            False -> #(moving, orbiting)
          }
        }
      }
  }
}

fn emit_from_pulsars(
  tiles: Dict(Coord, Tile),
  current_tick: Int,
  start_id: Int,
) -> #(List(Pulse), Int, List(SoundEvent)) {
  use #(acc_pulses, next_id, acc_sounds), #(coord, tile) <- list.fold(
    dict.to_list(tiles),
    #([], start_id, []),
  )
  case tile.kind {
    Pulsar(dir, color, alt_color, wave, period) -> {
      let safe_period = int.max(1, period)
      case current_tick % safe_period == 0 {
        False -> #(acc_pulses, next_id, acc_sounds)
        True -> {
          let emit_idx = current_tick / safe_period
          let chosen_color = case alt_color {
            Some(alt) if emit_idx % 2 == 1 -> alt
            _ -> color
          }
          let target = step_coord(coord, dir)
          case in_bounds(target) {
            False -> #(acc_pulses, next_id, acc_sounds)
            True -> {
              let base_pitch = base_pitch_for_color(chosen_color, coord)
              let trace_head =
                "emit("
                <> types.color_name_gleam(chosen_color)
                <> ", "
                <> types.wave_name_gleam(wave)
                <> ")"
              let pulse =
                Pulse(
                  id: next_id,
                  prev_pos: coord,
                  pos: target,
                  dir: dir,
                  color: chosen_color,
                  wave: wave,
                  pitch: base_pitch,
                  holding: False,
                  absorbed: False,
                  trace: [trace_head],
                )
              let snd =
                SoundEvent(EmitSound, chosen_color, wave, base_pitch, coord.x)
              #([pulse, ..acc_pulses], next_id + 1, [snd, ..acc_sounds])
            }
          }
        }
      }
    }
    _ -> #(acc_pulses, next_id, acc_sounds)
  }
}

fn base_pitch_for_color(color: StarColor, coord: Coord) -> Int {
  let color_offset = case color {
    LucyPink -> 0
    Cyan -> 2
    SolarGold -> 4
    Violet -> 6
  }
  { color_offset + { coord.y % 3 } } % 10
}

fn partition_fusion_arrivals(
  entering: List(Pulse),
  tiles: Dict(Coord, Tile),
) -> #(Dict(Coord, List(Pulse)), List(Pulse)) {
  use #(fusion_map, others), p <- list.fold(entering, #(dict.new(), []))
  case dict.get(tiles, p.pos) {
    Ok(Tile(FusionCore(_), _)) -> {
      let existing = case dict.get(fusion_map, p.pos) {
        Ok(items) -> items
        Error(_) -> []
      }
      #(dict.insert(fusion_map, p.pos, [p, ..existing]), others)
    }
    _ -> #(fusion_map, [p, ..others])
  }
}

fn resolve_fusions(
  fusion_map: Dict(Coord, List(Pulse)),
  tiles: Dict(Coord, Tile),
  start_id: Int,
) -> #(List(Pulse), Int, List(SoundEvent)) {
  use #(acc_pulses, next_id, acc_sounds), #(coord, arrivals) <- list.fold(
    dict.to_list(fusion_map),
    #([], start_id, []),
  )
  let out_dir = case dict.get(tiles, coord) {
    Ok(Tile(FusionCore(d), _)) -> d
    _ -> East
  }
  // All incoming pulses visually fly into `coord` on this tick (`absorbed: True`)
  let absorbed_arrivals =
    list.map(arrivals, fn(p) { Pulse(..p, absorbed: True) })

  case arrivals {
    [first, second, ..] -> {
      let fused_color = fuse_two_colors(first.color, second.color)
      let fused_pitch = { int.max(first.pitch, second.pitch) + 3 } % 12
      let fused_trace = [
        "fuse("
          <> types.color_name_gleam(first.color)
          <> " + "
          <> types.color_name_gleam(second.color)
          <> " -> Chord)",
        ..first.trace
      ]
      // Spawn fused Chord pulse stationed at `coord` ready to launch `out_dir` next tick!
      let fused_pulse =
        Pulse(
          id: next_id,
          prev_pos: coord,
          pos: coord,
          dir: out_dir,
          color: fused_color,
          wave: Chord,
          pitch: fused_pitch,
          holding: False,
          absorbed: False,
          trace: list.take(fused_trace, 7),
        )
      let snd =
        SoundEvent(FuseSound, fused_color, Chord, fused_pitch, coord.x)
      #(
        [fused_pulse, ..list.append(absorbed_arrivals, acc_pulses)],
        next_id + 1,
        [snd, ..acc_sounds],
      )
    }
    [lone] -> {
      let snd =
        SoundEvent(FizzleSound, lone.color, lone.wave, lone.pitch, coord.x)
      #(list.append(absorbed_arrivals, acc_pulses), next_id, [snd, ..acc_sounds])
    }
    [] -> #(acc_pulses, next_id, acc_sounds)
  }
}

fn route_entering_pulses(
  pulses: List(Pulse),
  tiles: Dict(Coord, Tile),
  next_id: Int,
  acc_pulses: List(Pulse),
  acc_sounds: List(SoundEvent),
) -> #(List(Pulse), Dict(Coord, Tile), Int, List(SoundEvent)) {
  case pulses {
    [] -> #(list.reverse(acc_pulses), tiles, next_id, acc_sounds)
    [p, ..rest] -> {
      case dict.get(tiles, p.pos) {
        Error(_) ->
          route_entering_pulses(
            rest,
            tiles,
            next_id,
            [p, ..acc_pulses],
            acc_sounds,
          )
        Ok(tile) -> {
          let #(spawned, maybe_new_tile, updated_id, maybe_sound) =
            interact_with_tile(p, tile, next_id)
          let next_tiles = case maybe_new_tile {
            Some(t) -> dict.insert(tiles, p.pos, t)
            None -> tiles
          }
          let next_sounds = case maybe_sound {
            Some(s) -> [s, ..acc_sounds]
            None -> acc_sounds
          }
          route_entering_pulses(
            rest,
            next_tiles,
            updated_id,
            list.append(spawned, acc_pulses),
            next_sounds,
          )
        }
      }
    }
  }
}

fn interact_with_tile(
  p: Pulse,
  tile: Tile,
  next_id: Int,
) -> #(List(Pulse), Option(Tile), Int, Option(SoundEvent)) {
  case tile.kind {
    MirrorSlash -> {
      let nd = reflect_slash(p.dir)
      let np =
        Pulse(
          ..p,
          dir: nd,
          trace: add_trace(p.trace, "reflect_slash(" <> types.dir_name_gleam(nd) <> ")"),
        )
      let snd = SoundEvent(ReflectSound, p.color, p.wave, p.pitch, p.pos.x)
      #([np], None, next_id, Some(snd))
    }

    MirrorBack -> {
      let nd = reflect_back(p.dir)
      let np =
        Pulse(
          ..p,
          dir: nd,
          trace: add_trace(p.trace, "reflect_back(" <> types.dir_name_gleam(nd) <> ")"),
        )
      let snd = SoundEvent(ReflectSound, p.color, p.wave, p.pitch, p.pos.x)
      #([np], None, next_id, Some(snd))
    }

    Splitter -> {
      let dl = turn_left(p.dir)
      let dr = turn_right(p.dir)
      let p_left =
        Pulse(
          ..p,
          dir: dl,
          trace: add_trace(p.trace, "fork(" <> types.dir_name_gleam(dl) <> ")"),
        )
      let p_right =
        Pulse(
          ..p,
          id: next_id,
          dir: dr,
          trace: add_trace(p.trace, "fork(" <> types.dir_name_gleam(dr) <> ")"),
        )
      let snd =
        SoundEvent(ReflectSound, p.color, p.wave, { p.pitch + 1 } % 12, p.pos.x)
      #([p_right, p_left], None, next_id + 1, Some(snd))
    }

    ColorPrism -> {
      let snd =
        SoundEvent(PrismSound, p.color, p.wave, { p.pitch + 2 } % 12, p.pos.x)
      case p.color {
        LucyPink -> {
          let dl = turn_left(p.dir)
          let np =
            Pulse(
              ..p,
              dir: dl,
              trace: add_trace(p.trace, "case_prism(LucyPink -> Left)"),
            )
          #([np], None, next_id, Some(snd))
        }
        Cyan -> {
          let dr = turn_right(p.dir)
          let np =
            Pulse(
              ..p,
              dir: dr,
              trace: add_trace(p.trace, "case_prism(Cyan -> Right)"),
            )
          #([np], None, next_id, Some(snd))
        }
        SolarGold -> {
          let np =
            Pulse(
              ..p,
              trace: add_trace(p.trace, "case_prism(SolarGold -> Straight)"),
            )
          #([np], None, next_id, Some(snd))
        }
        Violet -> {
          let dl = turn_left(p.dir)
          let dr = turn_right(p.dir)
          let pl =
            Pulse(
              ..p,
              dir: dl,
              trace: add_trace(p.trace, "case_prism(Violet -> SplitL)"),
            )
          let pr =
            Pulse(
              ..p,
              id: next_id,
              dir: dr,
              trace: add_trace(p.trace, "case_prism(Violet -> SplitR)"),
            )
          #([pr, pl], None, next_id + 1, Some(snd))
        }
      }
    }

    ColorLens -> {
      let nc = next_color(p.color)
      let np =
        Pulse(
          ..p,
          color: nc,
          pitch: { p.pitch + 1 } % 12,
          trace: add_trace(p.trace, "map_color(" <> types.color_name_gleam(nc) <> ")"),
        )
      let snd = SoundEvent(TransformSound, nc, p.wave, np.pitch, p.pos.x)
      #([np], None, next_id, Some(snd))
    }

    HarmonicBell -> {
      let nw = next_waveform(p.wave)
      let npitch = { p.pitch + 2 } % 12
      let np =
        Pulse(
          ..p,
          wave: nw,
          pitch: npitch,
          trace: add_trace(p.trace, "harmonize(" <> types.wave_name_gleam(nw) <> ")"),
        )
      let snd = SoundEvent(TransformSound, p.color, nw, npitch, p.pos.x)
      #([np], None, next_id, Some(snd))
    }

    PhaseDelay -> {
      let np =
        Pulse(
          ..p,
          holding: True,
          trace: add_trace(p.trace, "delay(1)"),
        )
      #([np], None, next_id, None)
    }

    Resonator(req_color, req_wave, charge, idle_ticks) -> {
      let color_ok = case req_color {
        None -> True
        Some(rc) -> rc == p.color
      }
      let wave_ok = case req_wave {
        None -> True
        Some(rw) -> rw == p.wave
      }
      let absorbed_p =
        Pulse(
          ..p,
          absorbed: True,
          trace: add_trace(p.trace, "resonate()"),
        )
      case color_ok && wave_ok {
        True -> {
          let new_charge = int.min(resonance_max, charge + 1)
          let updated_tile =
            Tile(..tile, kind: Resonator(req_color, req_wave, new_charge, 0))
          let snd =
            SoundEvent(
              ResonateSound,
              p.color,
              p.wave,
              { p.pitch + 4 } % 12,
              p.pos.x,
            )
          #([absorbed_p], Some(updated_tile), next_id, Some(snd))
        }
        False -> {
          let updated_tile =
            Tile(
              ..tile,
              kind: Resonator(req_color, req_wave, charge, idle_ticks),
            )
          let snd =
            SoundEvent(FizzleSound, p.color, p.wave, p.pitch, p.pos.x)
          #([absorbed_p], Some(updated_tile), next_id, Some(snd))
        }
      }
    }

    NebulaWall -> {
      #([Pulse(..p, absorbed: True)], None, next_id, None)
    }

    Pulsar(..) -> {
      // Passing over another pulsar allows starlight to continue unimpeded
      #([p], None, next_id, None)
    }

    FusionCore(_) -> {
      // Handled earlier in `resolve_fusions`
      #([Pulse(..p, absorbed: True)], None, next_id, None)
    }
  }
}

fn add_trace(trace: List(String), item: String) -> List(String) {
  list.take([item, ..trace], 7)
}

fn tick_resonator_decay(
  tiles: Dict(Coord, Tile),
  entering: List(Pulse),
) -> Dict(Coord, Tile) {
  dict.map_values(tiles, fn(coord, tile) {
    case tile.kind {
      Resonator(req_color, req_wave, charge, idle_ticks) -> {
        let matched_this_tick =
          list.any(entering, fn(p) {
            p.pos == coord
            && matches_opt(req_color, p.color)
            && matches_opt(req_wave, p.wave)
          })
        case matched_this_tick {
          True -> tile
          False -> {
            let next_idle = idle_ticks + 1
            case charge > 0 && next_idle >= resonance_decay_ticks {
              True ->
                Tile(
                  ..tile,
                  kind: Resonator(req_color, req_wave, charge - 1, 0),
                )
              False ->
                Tile(
                  ..tile,
                  kind: Resonator(req_color, req_wave, charge, next_idle),
                )
            }
          }
        }
      }
      _ -> tile
    }
  })
}

fn matches_opt(opt: Option(a), val: a) -> Bool {
  case opt {
    None -> True
    Some(expected) -> expected == val
  }
}

pub fn check_all_resonators_charged(tiles: Dict(Coord, Tile)) -> Bool {
  let resonators =
    tiles
    |> dict.values
    |> list.filter_map(fn(t) {
      case t.kind {
        Resonator(Some(_), _, charge, _) -> Ok(charge)
        Resonator(_, Some(_), charge, _) -> Ok(charge)
        _ -> Error(Nil)
      }
    })
  case resonators {
    [] -> False
    charges -> list.all(charges, fn(c) { c >= resonance_max })
  }
}

fn deduplicate_and_cap_pulses(pulses: List(Pulse), cap: Int) -> List(Pulse) {
  let #(_, unique_rev) =
    list.fold(pulses, #([], []), fn(acc, p) {
      let #(seen_keys, kept) = acc
      case p.absorbed {
        // Always allow absorbed arrival animations to render cleanly
        True -> #(seen_keys, [p, ..kept])
        False -> {
          let key = #(p.pos, p.dir, p.color, p.wave, p.holding)
          case list.contains(seen_keys, key) {
            True -> #(seen_keys, kept)
            False -> #([key, ..seen_keys], [p, ..kept])
          }
        }
      }
    })
  unique_rev
  |> list.reverse
  |> list.take(cap)
}

fn deduplicate_sounds(sounds: List(SoundEvent)) -> List(SoundEvent) {
  // Limit simultaneous voices per tick to keep Web Audio crystalline and lush
  list.take(sounds, 8)
}

// BOARD EDITING OPERATIONS ----------------------------------------------------

/// Apply a left-click with `tool` at `coord` (given `allowed_tools` if in Puzzle Mode).
/// Clicking an already-placed player tile of the same tool rotates/cycles it!
pub fn apply_tool(
  state: SimState,
  coord: Coord,
  tool: Tool,
) -> SimState {
  case in_bounds(coord) {
    False -> state
    True ->
      case dict.get(state.tiles, coord) {
        Ok(Tile(_, True)) ->
          // Locked puzzle tile cannot be overwritten
          state
        Ok(Tile(existing_kind, False)) ->
          case tool {
            ToolEraser ->
              SimState(..state, tiles: dict.delete(state.tiles, coord))
            _ ->
              case should_cycle_existing(existing_kind, tool) {
                True -> {
                  let cycled = cycle_tile_kind(existing_kind)
                  SimState(
                    ..state,
                    tiles: dict.insert(
                      state.tiles,
                      coord,
                      Tile(cycled, locked: False),
                    ),
                  )
                }
                False -> place_fresh_tool(state, coord, tool)
              }
          }
        Error(_) -> place_fresh_tool(state, coord, tool)
      }
  }
}

pub fn erase_unlocked_tile(state: SimState, coord: Coord) -> SimState {
  case dict.get(state.tiles, coord) {
    Ok(Tile(_, False)) ->
      SimState(..state, tiles: dict.delete(state.tiles, coord))
    _ -> state
  }
}

fn place_fresh_tool(state: SimState, coord: Coord, tool: Tool) -> SimState {
  case tool_to_default_tile(tool) {
    None -> state
    Some(kind) ->
      SimState(
        ..state,
        tiles: dict.insert(state.tiles, coord, Tile(kind, locked: False)),
      )
  }
}

fn should_cycle_existing(existing: TileKind, tool: Tool) -> Bool {
  case existing, tool {
    MirrorSlash, types.ToolMirrorSlash
    | MirrorBack, types.ToolMirrorSlash
    | MirrorBack, types.ToolMirrorBack
    | MirrorSlash, types.ToolMirrorBack -> True
    FusionCore(_), types.ToolFusionCore -> True
    Pulsar(..), types.ToolPulsar -> True
    Resonator(..), types.ToolResonator -> True
    _, _ -> False
  }
}

pub fn cycle_tile_kind(kind: TileKind) -> TileKind {
  case kind {
    MirrorSlash -> MirrorBack
    MirrorBack -> MirrorSlash
    FusionCore(dir) -> FusionCore(turn_right(dir))
    Pulsar(dir, color, alt, wave, period) -> {
      let nd = turn_right(dir)
      case nd {
        East -> Pulsar(nd, next_color(color), alt, wave, period)
        _ -> Pulsar(nd, color, alt, wave, period)
      }
    }
    Resonator(None, rw, _, _) -> Resonator(Some(LucyPink), rw, 0, 0)
    Resonator(Some(LucyPink), rw, _, _) -> Resonator(Some(Cyan), rw, 0, 0)
    Resonator(Some(Cyan), rw, _, _) -> Resonator(Some(SolarGold), rw, 0, 0)
    Resonator(Some(SolarGold), rw, _, _) -> Resonator(Some(Violet), rw, 0, 0)
    Resonator(Some(Violet), rw, _, _) -> Resonator(None, rw, 0, 0)
    other -> other
  }
}

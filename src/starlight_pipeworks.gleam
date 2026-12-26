//// Main Gleam MVU Browser Entrypoint for Starlight Pipeworks.
//// Connects the pure Gleam simulation engine, immutable time-travel history,
//// and Gleam HTML view builder to the 60fps Canvas & Web Audio FFI.

import gleam/dict
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import starlight/engine
import starlight/history.{type History}
import starlight/levels
import starlight/types.{
  type AppMode, type Coord, type Pulse, type SimState, type SoundEvent,
  type SoundKind, type Tile, type Tool, ColorLens, ColorPrism, Coord,
  EmitSound, FizzleSound, FuseSound, FusionCore, HarmonicBell, MirrorBack,
  MirrorSlash, NebulaWall, PhaseDelay, PrismSound, Pulsar, PuzzleMode,
  ReflectSound, ResonateSound, Resonator, SandboxMode, Splitter, ToolEraser,
  ToolMirrorSlash, TransformSound, VictoryFanfare, color_hex, dir_name_gleam,
  resonance_max, wave_name_gleam,
}
import starlight/view.{ViewContext}

pub type Model {
  Model(
    mode: AppMode,
    history: History,
    selected_tool: Tool,
    is_playing: Bool,
    sound_enabled: Bool,
    tempo_ms: Int,
    show_hint: Bool,
    completed_levels: List(Int),
    hover_coord: Option(Coord),
    selected_coord: Option(Coord),
  )
}

// JAVASCRIPT FFI DECLARATIONS -------------------------------------------------

@external(javascript, "./starlight_ffi.mjs", "boot_browser_app")
fn ffi_boot_browser_app(
  initial_model: Model,
  on_tick: fn(Model) -> Model,
  on_render: fn(Model, Float) -> Nil,
  on_click: fn(Model, Int, Int, Bool) -> Model,
  on_hover: fn(Model, Int, Int) -> Model,
  on_action: fn(Model, String, String) -> Model,
  on_key: fn(Model, String) -> Model,
  get_tempo_ms: fn(Model) -> Int,
  get_is_playing: fn(Model) -> Bool,
) -> Nil

@external(javascript, "./starlight_ffi.mjs", "set_dom_html")
fn ffi_set_dom_html(element_id: String, html: String) -> Nil

@external(javascript, "./starlight_ffi.mjs", "sync_timeline_bar")
fn ffi_sync_timeline_bar(
  cursor: Int,
  max_idx: Int,
  tick: Int,
  is_playing: Bool,
) -> Nil

@external(javascript, "./starlight_ffi.mjs", "begin_canvas_frame")
fn ffi_begin_canvas_frame(
  tick: Int,
  progress: Float,
  hover_x: Int,
  hover_y: Int,
  hover_tool_id: String,
  solved: Bool,
) -> Nil

@external(javascript, "./starlight_ffi.mjs", "draw_tile")
fn ffi_draw_tile(
  x: Int,
  y: Int,
  kind_tag: String,
  dir_tag: String,
  color_hex: String,
  alt_hex: String,
  wave_tag: String,
  charge: Int,
  max_charge: Int,
  locked: Bool,
) -> Nil

@external(javascript, "./starlight_ffi.mjs", "draw_pulse")
fn ffi_draw_pulse(
  prev_x: Int,
  prev_y: Int,
  x: Int,
  y: Int,
  dir_tag: String,
  color_hex: String,
  wave_tag: String,
  holding: Bool,
  absorbed: Bool,
) -> Nil

@external(javascript, "./starlight_ffi.mjs", "end_canvas_frame")
fn ffi_end_canvas_frame() -> Nil

@external(javascript, "./starlight_ffi.mjs", "play_synth_sound")
fn ffi_play_synth_sound(
  kind_tag: String,
  wave_tag: String,
  pitch: Int,
  pan_x: Int,
  color_hex: String,
) -> Nil

@external(javascript, "./starlight_ffi.mjs", "spawn_burst")
fn ffi_spawn_burst(x: Int, y: Int, color_hex: String, count: Int) -> Nil

// ENTRYPOINT ------------------------------------------------------------------

pub fn main() -> Nil {
  let first_level = levels.get_level(0)
  let sim0 = engine.new_sim(first_level.initial_tiles) |> engine.step
  let initial =
    Model(
      mode: PuzzleMode(0),
      history: history.new(sim0),
      selected_tool: ToolMirrorSlash,
      is_playing: True,
      sound_enabled: True,
      tempo_ms: 400,
      show_hint: False,
      completed_levels: [],
      hover_coord: None,
      selected_coord: None,
    )

  ffi_boot_browser_app(
    initial,
    handle_tick,
    render_canvas_frame,
    handle_canvas_click,
    handle_canvas_hover,
    handle_ui_action,
    handle_key_down,
    fn(m: Model) { m.tempo_ms },
    fn(m: Model) { m.is_playing },
  )

  sync_all_dom(initial)
}

// PURE UPDATE HANDLERS --------------------------------------------------------

fn handle_tick(model: Model) -> Model {
  let cur_sim = history.current(model.history)
  let next_sim = engine.step(cur_sim)
  let next_hist = history.push(model.history, next_sim)

  // Trigger procedural Web Audio synth events & particle bursts
  trigger_sim_effects(next_sim, model.sound_enabled)

  let next_completed = case model.mode, next_sim.solved {
    PuzzleMode(idx), True -> {
      let lvl_id = levels.get_level(idx).id
      case list.contains(model.completed_levels, lvl_id) {
        True -> model.completed_levels
        False -> [lvl_id, ..model.completed_levels]
      }
    }
    _, _ -> model.completed_levels
  }

  let updated =
    Model(
      ..model,
      history: next_hist,
      completed_levels: next_completed,
    )

  // Refresh dynamic header metrics, victory banner, inspector, and timeline bar
  case next_sim.just_solved {
    True -> sync_all_dom(updated)
    False -> {
      sync_stage_and_inspector(updated)
      sync_timeline(updated)
    }
  }

  updated
}

fn handle_canvas_click(
  model: Model,
  x: Int,
  y: Int,
  is_right_click: Bool,
) -> Model {
  let coord = Coord(x, y)
  case types.in_bounds(coord) {
    False -> model
    True -> {
      let cur_sim = history.current(model.history)
      let edited_sim = case is_right_click {
        True -> engine.erase_unlocked_tile(cur_sim, coord)
        False -> engine.apply_tool(cur_sim, coord, model.selected_tool)
      }

      // Re-evaluate puzzle solved flag if tiles changed
      let rechecked_solved = case model.mode {
        PuzzleMode(_) ->
          cur_sim.solved && engine.check_all_resonators_charged(edited_sim.tiles)
        SandboxMode(_) -> False
      }
      let final_sim =
        types.SimState(..edited_sim, solved: rechecked_solved, just_solved: False)

      case final_sim.tiles != cur_sim.tiles {
        True -> {
          ffi_spawn_burst(x, y, "#ffaff3", 10)
          case model.sound_enabled {
            True ->
              ffi_play_synth_sound(
                "ui_place",
                "Triangle",
                { x + y } % 10,
                x,
                "#ffaff3",
              )
            False -> Nil
          }
        }
        False -> Nil
      }

      let updated =
        Model(
          ..model,
          history: history.replace_current(model.history, final_sim),
          selected_coord: Some(coord),
        )
      sync_stage_and_inspector(updated)
      sync_timeline(updated)
      updated
    }
  }
}

fn handle_canvas_hover(model: Model, x: Int, y: Int) -> Model {
  let next_hover = case x >= 0 && y >= 0 && types.in_bounds(Coord(x, y)) {
    True -> Some(Coord(x, y))
    False -> None
  }
  case next_hover == model.hover_coord {
    True -> model
    False -> {
      let updated = Model(..model, hover_coord: next_hover)
      ffi_set_dom_html("inspector-root", view.render_inspector(to_view_ctx(updated)))
      updated
    }
  }
}

fn handle_ui_action(model: Model, action: String, value: String) -> Model {
  let updated = case action {
    "mode-puzzle" -> switch_to_puzzle(model, 0)
    "mode-sandbox" -> switch_to_sandbox(model, 0)

    "select-level" ->
      case int.parse(value) {
        Ok(idx) -> switch_to_puzzle(model, idx)
        Error(_) -> model
      }

    "next-level" ->
      case model.mode {
        PuzzleMode(idx) -> switch_to_puzzle(model, idx + 1)
        SandboxMode(_) -> model
      }

    "select-preset" ->
      case int.parse(value) {
        Ok(idx) -> switch_to_sandbox(model, idx)
        Error(_) -> model
      }

    "reload-preset" ->
      case model.mode {
        SandboxMode(idx) -> switch_to_sandbox(model, idx)
        PuzzleMode(idx) -> switch_to_puzzle(model, idx)
      }

    "select-tool" ->
      case view.tool_from_id(value) {
        Some(tool) -> Model(..model, selected_tool: tool)
        None -> model
      }

    "toggle-play" -> Model(..model, is_playing: !model.is_playing)

    "toggle-sound" -> Model(..model, sound_enabled: !model.sound_enabled)

    "cycle-tempo" -> {
      let next_tempo = case model.tempo_ms {
        400 -> 260
        260 -> 560
        _ -> 400
      }
      Model(..model, tempo_ms: next_tempo)
    }

    "toggle-hint" -> Model(..model, show_hint: !model.show_hint)

    "apply-solution" ->
      case model.mode {
        PuzzleMode(idx) -> {
          let lvl = levels.get_level(idx)
          let solved_tiles = levels.solved_board_for_level(lvl)
          let fresh_sim = engine.new_sim(solved_tiles) |> engine.step
          ffi_spawn_burst(4, 3, "#ffd866", 24)
          Model(
            ..model,
            history: history.new(fresh_sim),
            is_playing: True,
          )
        }
        SandboxMode(_) -> model
      }

    "clear-placed" -> {
      let cur = history.current(model.history)
      let locked_only =
        dict.filter(cur.tiles, fn(_coord, tile) { tile.locked })
      let fresh =
        types.SimState(..engine.reset_beams(cur), tiles: locked_only)
      Model(..model, history: history.new(fresh))
    }

    "clear-sandbox" -> {
      let fresh = engine.new_sim([])
      Model(..model, history: history.new(fresh))
    }

    "reset-beams" -> {
      let cur = history.current(model.history)
      let fresh = engine.reset_beams(cur)
      Model(..model, history: history.new(fresh))
    }

    "step-back" ->
      Model(
        ..model,
        is_playing: False,
        history: history.step_back(model.history),
      )

    "step-forward" -> {
      case history.can_step_forward_cached(model.history) {
        True ->
          Model(
            ..model,
            is_playing: False,
            history: history.step_forward_cached(model.history),
          )
        False -> {
          let stepped = handle_tick(Model(..model, is_playing: False))
          Model(..stepped, is_playing: False)
        }
      }
    }

    "scrub-timeline" ->
      case int.parse(value) {
        Ok(cursor) ->
          Model(
            ..model,
            is_playing: False,
            history: history.scrub_to(model.history, cursor),
          )
        Error(_) -> model
      }

    _ -> model
  }

  case action {
    "scrub-timeline" -> {
      sync_stage_and_inspector(updated)
      sync_timeline(updated)
    }
    _ -> sync_all_dom(updated)
  }
  updated
}

fn handle_key_down(model: Model, key: String) -> Model {
  case key {
    " " -> handle_ui_action(model, "toggle-play", "")
    "ArrowLeft" -> handle_ui_action(model, "step-back", "")
    "ArrowRight" -> handle_ui_action(model, "step-forward", "")
    "r" | "R" -> handle_ui_action(model, "reset-beams", "")
    "h" | "H" -> handle_ui_action(model, "toggle-hint", "")
    "m" | "M" -> handle_ui_action(model, "toggle-sound", "")
    "Backspace" | "Delete" | "x" | "X" -> {
      let updated = Model(..model, selected_tool: ToolEraser)
      sync_all_dom(updated)
      updated
    }
    digit ->
      case int.parse(digit) {
        Ok(n) if n >= 1 && n <= 9 -> {
          let tools = current_allowed_tools(model.mode)
          case get_nth_tool(tools, n - 1) {
            Some(t) -> {
              let updated = Model(..model, selected_tool: t)
              sync_all_dom(updated)
              updated
            }
            None -> model
          }
        }
        _ -> model
      }
  }
}

fn switch_to_puzzle(model: Model, idx: Int) -> Model {
  let clamped =
    int.max(0, int.min(list.length(levels.all_levels()) - 1, idx))
  let lvl = levels.get_level(clamped)
  let sim = engine.new_sim(lvl.initial_tiles) |> engine.step
  let default_tool = case lvl.allowed_tools {
    [first, ..] -> first
    [] -> ToolMirrorSlash
  }
  Model(
    ..model,
    mode: PuzzleMode(clamped),
    history: history.new(sim),
    selected_tool: default_tool,
    is_playing: True,
    show_hint: False,
    selected_coord: None,
  )
}

fn switch_to_sandbox(model: Model, idx: Int) -> Model {
  let clamped =
    int.max(0, int.min(list.length(levels.all_presets()) - 1, idx))
  let preset = levels.get_preset(clamped)
  let sim = engine.new_sim(preset.tiles) |> engine.step
  Model(
    ..model,
    mode: SandboxMode(clamped),
    history: history.new(sim),
    selected_tool: ToolMirrorSlash,
    is_playing: True,
    show_hint: False,
    selected_coord: None,
  )
}

fn current_allowed_tools(mode: AppMode) -> List(Tool) {
  case mode {
    PuzzleMode(idx) -> levels.get_level(idx).allowed_tools
    SandboxMode(_) -> levels.all_sandbox_tools()
  }
}

fn get_nth_tool(tools: List(Tool), index: Int) -> Option(Tool) {
  case tools, index {
    [], _ -> None
    [first, ..], 0 -> Some(first)
    [_, ..rest], n -> get_nth_tool(rest, n - 1)
  }
}

// DOM & AUDIO SYNCHRONIZATION -------------------------------------------------

fn to_view_ctx(model: Model) -> view.ViewContext {
  ViewContext(
    mode: model.mode,
    sim: history.current(model.history),
    selected_tool: model.selected_tool,
    is_playing: model.is_playing,
    sound_enabled: model.sound_enabled,
    tempo_ms: model.tempo_ms,
    show_hint: model.show_hint,
    completed_levels: model.completed_levels,
    hover_coord: model.hover_coord,
    selected_coord: model.selected_coord,
  )
}

fn sync_all_dom(model: Model) -> Nil {
  let ctx = to_view_ctx(model)
  ffi_set_dom_html("header-root", view.render_header(ctx))
  ffi_set_dom_html("stage-header-root", view.render_stage_header(ctx))
  ffi_set_dom_html("palette-root", view.render_palette(ctx))
  ffi_set_dom_html("inspector-root", view.render_inspector(ctx))
  sync_timeline(model)
}

fn sync_stage_and_inspector(model: Model) -> Nil {
  let ctx = to_view_ctx(model)
  ffi_set_dom_html("stage-header-root", view.render_stage_header(ctx))
  ffi_set_dom_html("inspector-root", view.render_inspector(ctx))
}

fn sync_timeline(model: Model) -> Nil {
  let sim = history.current(model.history)
  let max_idx = int.max(0, history.length(model.history) - 1)
  ffi_sync_timeline_bar(
    model.history.cursor,
    max_idx,
    sim.tick,
    model.is_playing,
  )
}

fn trigger_sim_effects(sim: SimState, sound_enabled: Bool) -> Nil {
  // Spawn particle bursts on absorbed / resonating / fused pulses
  list.each(sim.pulses, fn(p: Pulse) {
    case p.absorbed {
      True -> ffi_spawn_burst(p.pos.x, p.pos.y, color_hex(p.color), 8)
      False -> Nil
    }
  })

  case sim.just_solved {
    True -> {
      ffi_spawn_burst(2, 2, "#ffaff3", 28)
      ffi_spawn_burst(4, 3, "#ffd866", 36)
      ffi_spawn_burst(6, 2, "#7dcfff", 28)
    }
    False -> Nil
  }

  case sound_enabled {
    False -> Nil
    True ->
      list.each(sim.sounds, fn(s: SoundEvent) {
        ffi_play_synth_sound(
          sound_kind_tag(s.kind),
          wave_name_gleam(s.wave),
          s.pitch,
          s.pan_x,
          color_hex(s.color),
        )
      })
  }
}

fn sound_kind_tag(k: SoundKind) -> String {
  case k {
    EmitSound -> "emit"
    ReflectSound -> "reflect"
    TransformSound -> "transform"
    PrismSound -> "prism"
    FuseSound -> "fuse"
    FizzleSound -> "fizzle"
    ResonateSound -> "resonate"
    VictoryFanfare -> "victory"
  }
}

// 60 FPS CANVAS RENDER BRIDGE -------------------------------------------------

fn render_canvas_frame(model: Model, progress: Float) -> Nil {
  let sim = history.current(model.history)
  let #(hx, hy) = case model.hover_coord {
    Some(c) -> #(c.x, c.y)
    None -> #(-1, -1)
  }
  let eff_progress = case model.is_playing {
    True -> progress
    False -> 1.0
  }

  ffi_begin_canvas_frame(
    sim.tick,
    eff_progress,
    hx,
    hy,
    view.tool_id(model.selected_tool),
    sim.solved,
  )

  // Draw all tiles
  list.each(dict.to_list(sim.tiles), fn(pair: #(Coord, Tile)) {
    let #(coord, tile) = pair
    draw_single_tile(coord, tile)
  })

  // Draw all active starlight pulses
  list.each(sim.pulses, fn(p: Pulse) {
    ffi_draw_pulse(
      p.prev_pos.x,
      p.prev_pos.y,
      p.pos.x,
      p.pos.y,
      dir_name_gleam(p.dir),
      color_hex(p.color),
      wave_name_gleam(p.wave),
      p.holding,
      p.absorbed,
    )
  })

  ffi_end_canvas_frame()
}

fn draw_single_tile(c: Coord, tile: Tile) -> Nil {
  case tile.kind {
    Pulsar(dir, color, alt, wave, _) -> {
      let alt_h = case alt {
        Some(ac) -> color_hex(ac)
        None -> ""
      }
      ffi_draw_tile(
        c.x,
        c.y,
        "pulsar",
        dir_name_gleam(dir),
        color_hex(color),
        alt_h,
        wave_name_gleam(wave),
        0,
        0,
        tile.locked,
      )
    }
    MirrorSlash ->
      ffi_draw_tile(c.x, c.y, "mirror_slash", "", "#7dcfff", "", "", 0, 0, tile.locked)
    MirrorBack ->
      ffi_draw_tile(c.x, c.y, "mirror_back", "", "#7dcfff", "", "", 0, 0, tile.locked)
    Splitter ->
      ffi_draw_tile(c.x, c.y, "splitter", "", "#ffaff3", "", "", 0, 0, tile.locked)
    ColorPrism ->
      ffi_draw_tile(c.x, c.y, "color_prism", "", "#ffffff", "", "", 0, 0, tile.locked)
    ColorLens ->
      ffi_draw_tile(c.x, c.y, "color_lens", "", "#bb9af7", "", "", 0, 0, tile.locked)
    HarmonicBell ->
      ffi_draw_tile(c.x, c.y, "harmonic_bell", "", "#ffd866", "", "", 0, 0, tile.locked)
    FusionCore(out_dir) ->
      ffi_draw_tile(
        c.x,
        c.y,
        "fusion_core",
        dir_name_gleam(out_dir),
        "#ffd866",
        "",
        "Chord",
        0,
        0,
        tile.locked,
      )
    PhaseDelay ->
      ffi_draw_tile(c.x, c.y, "phase_delay", "", "#7dcfff", "", "", 0, 0, tile.locked)
    Resonator(req_color, req_wave, charge, _) -> {
      let c_hex = case req_color {
        Some(rc) -> color_hex(rc)
        None -> "#e2e8f0"
      }
      let has_req_color = case req_color {
        Some(_) -> "req"
        None -> "any"
      }
      let w_tag = case req_wave {
        Some(rw) -> wave_name_gleam(rw)
        None -> ""
      }
      ffi_draw_tile(
        c.x,
        c.y,
        "resonator",
        has_req_color,
        c_hex,
        "",
        w_tag,
        charge,
        resonance_max,
        tile.locked,
      )
    }
    NebulaWall ->
      ffi_draw_tile(c.x, c.y, "nebula_wall", "", "#6366f1", "", "", 0, 0, tile.locked)
  }
}

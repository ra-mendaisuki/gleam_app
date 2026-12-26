//// Core Algebraic Data Types (ADTs) for Starlight Pipeworks.
//// Every starlight pulse, optical node, sound event, and world snapshot is
//// represented as an immutable Gleam custom type.

import gleam/dict.{type Dict}
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/string

pub const grid_width = 9

pub const grid_height = 7

pub const max_pulses = 56

pub const resonance_max = 3

pub const resonance_decay_ticks = 8

/// Grid coordinate (0-indexed, x grows East/Right, y grows South/Down).
pub type Coord {
  Coord(x: Int, y: Int)
}

/// Cardinal travel direction for a starlight pulse.
pub type Direction {
  North
  East
  South
  West
}

/// Gleam mascot & cosmic palette colors.
pub type StarColor {
  LucyPink
  Cyan
  SolarGold
  Violet
}

/// Synth waveform / harmonic timbre carried by a pulse.
pub type Waveform {
  Sine
  Triangle
  Bell
  Chord
}

/// Optical & functional programming devices placed on the constellation grid.
pub type TileKind {
  /// Emits a typed Pulse every `period` ticks. If `alt_color` is `Some(c)`,
  /// alternates between `color` and `c` on each emission.
  Pulsar(
    dir: Direction,
    color: StarColor,
    alt_color: Option(StarColor),
    wave: Waveform,
    period: Int,
  )
  /// `/` mirror: East <-> North, West <-> South
  MirrorSlash
  /// `\` mirror: East <-> South, West <-> North
  MirrorBack
  /// `|> fork`: Splits an incoming pulse into two perpendicular pulses (Left & Right).
  Splitter
  /// `case pulse.color`: Exhaustive pattern-matching prism!
  /// - LucyPink  -> Turn Left (CCW 90°)
  /// - Cyan      -> Turn Right (CW 90°)
  /// - SolarGold -> Continue Straight
  /// - Violet    -> Split Left & Right
  ColorPrism
  /// `|> map_color`: Pure transformation lens cycling Pink -> Cyan -> Gold -> Violet.
  ColorLens
  /// `|> harmonize`: Upgrades waveform (Sine -> Triangle -> Bell -> Chord) and +2 pitch.
  HarmonicBell
  /// `fuse(a, b) -> Result(Pulse, Nil)`: Fuses 2+ pulses arriving on the same tick
  /// into a combined StarColor + `Chord` pulse routed toward `out_dir`.
  FusionCore(out_dir: Direction)
  /// Holds incoming pulses in orbit for 1 extra tick before releasing them.
  PhaseDelay
  /// Target Constellation Star / Musical Chime Pad.
  Resonator(
    req_color: Option(StarColor),
    req_wave: Option(Waveform),
    charge: Int,
    idle_ticks: Int,
  )
  /// Impassable cosmic crystal obstacle.
  NebulaWall
}

/// A tile cell on the board. `locked` tiles belong to the puzzle definition.
pub type Tile {
  Tile(kind: TileKind, locked: Bool)
}

/// An immutable starlight particle flowing through the grid.
pub type Pulse {
  Pulse(
    id: Int,
    prev_pos: Coord,
    pos: Coord,
    dir: Direction,
    color: StarColor,
    wave: Waveform,
    pitch: Int,
    holding: Bool,
    absorbed: Bool,
    trace: List(String),
  )
}

/// Audio trigger produced purely during simulation ticks and played via Web Audio FFI.
pub type SoundKind {
  EmitSound
  ReflectSound
  TransformSound
  PrismSound
  FuseSound
  FizzleSound
  ResonateSound
  VictoryFanfare
}

pub type SoundEvent {
  SoundEvent(
    kind: SoundKind,
    color: StarColor,
    wave: Waveform,
    pitch: Int,
    pan_x: Int,
  )
}

/// Interactive placement tool selected in the palette.
pub type Tool {
  ToolMirrorSlash
  ToolMirrorBack
  ToolSplitter
  ToolColorPrism
  ToolColorLens
  ToolHarmonicBell
  ToolFusionCore
  ToolPhaseDelay
  ToolPulsar
  ToolResonator
  ToolEraser
}

/// Application mode: Puzzle Campaign or Generative Cosmic Synth Sandbox.
pub type AppMode {
  PuzzleMode(level_index: Int)
  SandboxMode(preset_index: Int)
}

/// Complete pure-functional snapshot of the simulation universe at a single tick.
pub type SimState {
  SimState(
    tick: Int,
    next_pulse_id: Int,
    tiles: Dict(Coord, Tile),
    pulses: List(Pulse),
    sounds: List(SoundEvent),
    solved: Bool,
    just_solved: Bool,
  )
}

/// Puzzle level specification.
pub type Level {
  Level(
    id: Int,
    title_ja: String,
    subtitle_gleam: String,
    description_ja: String,
    lucy_hint_ja: String,
    par_nodes: Int,
    allowed_tools: List(Tool),
    initial_tiles: List(#(Coord, Tile)),
    solution_tiles: List(#(Coord, TileKind)),
  )
}

/// Sandbox generative music & light preset.
pub type Preset {
  Preset(
    id: Int,
    title_ja: String,
    subtitle: String,
    description_ja: String,
    tiles: List(#(Coord, Tile)),
  )
}

// PURE HELPERS & GLEAM CODE PRETTY-PRINTERS -----------------------------------

pub fn in_bounds(c: Coord) -> Bool {
  c.x >= 0 && c.x < grid_width && c.y >= 0 && c.y < grid_height
}

pub fn step_coord(c: Coord, dir: Direction) -> Coord {
  case dir {
    North -> Coord(c.x, c.y - 1)
    East -> Coord(c.x + 1, c.y)
    South -> Coord(c.x, c.y + 1)
    West -> Coord(c.x - 1, c.y)
  }
}

pub fn turn_left(dir: Direction) -> Direction {
  case dir {
    North -> West
    West -> South
    South -> East
    East -> North
  }
}

pub fn turn_right(dir: Direction) -> Direction {
  case dir {
    North -> East
    East -> South
    South -> West
    West -> North
  }
}

pub fn reflect_slash(dir: Direction) -> Direction {
  // `/` mirror on screen (bottom-left to top-right):
  // East (+x) <-> North (-y), West (-x) <-> South (+y)
  case dir {
    East -> North
    North -> East
    West -> South
    South -> West
  }
}

pub fn reflect_back(dir: Direction) -> Direction {
  // `\` mirror on screen (top-left to bottom-right):
  // East (+x) <-> South (+y), West (-x) <-> North (-y)
  case dir {
    East -> South
    South -> East
    West -> North
    North -> West
  }
}

pub fn next_color(color: StarColor) -> StarColor {
  case color {
    LucyPink -> Cyan
    Cyan -> SolarGold
    SolarGold -> Violet
    Violet -> LucyPink
  }
}

pub fn fuse_two_colors(a: StarColor, b: StarColor) -> StarColor {
  case a, b {
    LucyPink, Cyan | Cyan, LucyPink -> SolarGold
    Cyan, SolarGold | SolarGold, Cyan -> Violet
    LucyPink, SolarGold | SolarGold, LucyPink -> Violet
    SolarGold, Violet | Violet, SolarGold -> LucyPink
    LucyPink, Violet | Violet, LucyPink -> Cyan
    Cyan, Violet | Violet, Cyan -> LucyPink
    same, _ -> same
  }
}

pub fn next_waveform(wave: Waveform) -> Waveform {
  case wave {
    Sine -> Triangle
    Triangle -> Bell
    Bell -> Chord
    Chord -> Chord
  }
}

pub fn color_hex(color: StarColor) -> String {
  case color {
    LucyPink -> "#ffaff3"
    Cyan -> "#7dcfff"
    SolarGold -> "#ffd866"
    Violet -> "#bb9af7"
  }
}

pub fn color_name_gleam(color: StarColor) -> String {
  case color {
    LucyPink -> "LucyPink"
    Cyan -> "Cyan"
    SolarGold -> "SolarGold"
    Violet -> "Violet"
  }
}

pub fn color_name_ja(color: StarColor) -> String {
  case color {
    LucyPink -> "ルーシーピンク"
    Cyan -> "スターシアン"
    SolarGold -> "ソーラーゴールド"
    Violet -> "ネビュラバイオレット"
  }
}

pub fn wave_name_gleam(wave: Waveform) -> String {
  case wave {
    Sine -> "Sine"
    Triangle -> "Triangle"
    Bell -> "Bell"
    Chord -> "Chord"
  }
}

pub fn wave_name_ja(wave: Waveform) -> String {
  case wave {
    Sine -> "Sine（純音）"
    Triangle -> "Triangle（三角波）"
    Bell -> "Bell（FMベル）"
    Chord -> "Chord（和音）"
  }
}

pub fn dir_name_gleam(dir: Direction) -> String {
  case dir {
    North -> "North"
    East -> "East"
    South -> "South"
    West -> "West"
  }
}

pub fn pitch_note_name(pitch: Int) -> String {
  let notes = [
    "C4", "D4", "E4", "F#4", "G4", "A4", "B4", "C5", "D5", "E5", "F#5", "G5",
  ]
  let idx = case pitch % 12 {
    n if n < 0 -> n + 12
    n -> n
  }
  find_at(notes, idx, "C4")
}

fn find_at(items: List(String), index: Int, fallback: String) -> String {
  case items, index {
    [], _ -> fallback
    [first, ..], 0 -> first
    [_, ..rest], n -> find_at(rest, n - 1, fallback)
  }
}

pub fn tool_to_default_tile(tool: Tool) -> Option(TileKind) {
  case tool {
    ToolMirrorSlash -> Some(MirrorSlash)
    ToolMirrorBack -> Some(MirrorBack)
    ToolSplitter -> Some(Splitter)
    ToolColorPrism -> Some(ColorPrism)
    ToolColorLens -> Some(ColorLens)
    ToolHarmonicBell -> Some(HarmonicBell)
    ToolFusionCore -> Some(FusionCore(East))
    ToolPhaseDelay -> Some(PhaseDelay)
    ToolPulsar -> Some(Pulsar(East, LucyPink, None, Sine, 2))
    ToolResonator -> Some(Resonator(None, None, 0, 0))
    ToolEraser -> None
  }
}

pub fn tool_label_ja(tool: Tool) -> String {
  case tool {
    ToolMirrorSlash -> "ミラー /"
    ToolMirrorBack -> "ミラー \\"
    ToolSplitter -> "分岐 |>"
    ToolColorPrism -> "分光 case"
    ToolColorLens -> "色変換 fn"
    ToolHarmonicBell -> "倍音ベル"
    ToolFusionCore -> "融合コア"
    ToolPhaseDelay -> "位相遅延"
    ToolPulsar -> "パルサー"
    ToolResonator -> "共鳴スター"
    ToolEraser -> "消去"
  }
}

pub fn tool_gleam_hint(tool: Tool) -> String {
  case tool {
    ToolMirrorSlash -> "|> reflect_slash  // 右↔上・左↔下へ90°反射"
    ToolMirrorBack -> "|> reflect_back   // 右↔下・左↔上へ90°反射"
    ToolSplitter -> "|> fork_immutable // 光を左右90°の2方向へ不変コピー分岐"
    ToolColorPrism -> "case color { Pink->左, Cyan->右, Gold->直進, Violet->両分岐 }"
    ToolColorLens -> "|> map_color      // Pink → Cyan → Gold → Violet の純粋関数変換"
    ToolHarmonicBell -> "|> harmonize      // Sine → Triangle → Bell → Chord へ倍音進化"
    ToolFusionCore -> "fuse(a, b)        // 同拍に2つの光が入ると色融合＋Chord和音を発射！（クリックで向き回転）"
    ToolPhaseDelay -> "delay(1)          // 光を1拍だけ軌道保持して発射タイミングを同期"
    ToolPulsar -> "emit_pulse()      // 星光パルスを周期発射（クリックで向き/色を切替）"
    ToolResonator -> "resonate()        // 光を受けると和音を奏でる星座ターゲット"
    ToolEraser -> "dict.delete()     // 配置したノードを取り除く（右クリックでも消去可）"
  }
}

/// Generates live idiomatic Gleam source code representing a tile or active pulse!
pub fn tile_to_gleam_code(coord: Coord, tile: Tile) -> String {
  let pos_comment =
    "// Node at ("
    <> int.to_string(coord.x)
    <> ", "
    <> int.to_string(coord.y)
    <> ")\n"
  case tile.kind {
    Pulsar(dir, color, None, wave, period) ->
      pos_comment
      <> "pub fn pulsar_tick(tick: Int) -> Result(Pulse, Nil) {\n"
      <> "  case tick % "
      <> int.to_string(period)
      <> " == 0 {\n"
      <> "    True -> Ok(emit("
      <> dir_name_gleam(dir)
      <> ", "
      <> color_name_gleam(color)
      <> ", "
      <> wave_name_gleam(wave)
      <> "))\n"
      <> "    False -> Error(Nil)\n"
      <> "  }\n"
      <> "}"
    Pulsar(dir, color, Some(alt), wave, period) ->
      pos_comment
      <> "pub fn dual_pulsar(tick: Int) -> Pulse {\n"
      <> "  let color = case { tick / "
      <> int.to_string(period)
      <> " } % 2 == 0 {\n"
      <> "    True -> "
      <> color_name_gleam(color)
      <> "\n    False -> "
      <> color_name_gleam(alt)
      <> "\n  }\n"
      <> "  emit("
      <> dir_name_gleam(dir)
      <> ", color, "
      <> wave_name_gleam(wave)
      <> ")\n}"
    MirrorSlash ->
      pos_comment
      <> "fn mirror_slash(pulse: Pulse) -> Pulse {\n"
      <> "  let next_dir = case pulse.dir {\n"
      <> "    East -> North  | North -> East\n"
      <> "    West -> South  | South -> West\n"
      <> "  }\n"
      <> "  Pulse(..pulse, dir: next_dir)\n"
      <> "}"
    MirrorBack ->
      pos_comment
      <> "fn mirror_back(pulse: Pulse) -> Pulse {\n"
      <> "  let next_dir = case pulse.dir {\n"
      <> "    East -> South  | South -> East\n"
      <> "    West -> North  | North -> West\n"
      <> "  }\n"
      <> "  Pulse(..pulse, dir: next_dir)\n"
      <> "}"
    Splitter ->
      pos_comment
      <> "fn splitter(pulse: Pulse) -> List(Pulse) {\n"
      <> "  // Immutable values can be safely forked!\n"
      <> "  [\n"
      <> "    Pulse(..pulse, dir: turn_left(pulse.dir)),\n"
      <> "    Pulse(..pulse, dir: turn_right(pulse.dir)),\n"
      <> "  ]\n"
      <> "}"
    ColorPrism ->
      pos_comment
      <> "fn color_prism(pulse: Pulse) -> List(Pulse) {\n"
      <> "  // Exhaustive pattern matching on StarColor\n"
      <> "  case pulse.color {\n"
      <> "    LucyPink  -> [Pulse(..pulse, dir: turn_left(pulse.dir))]\n"
      <> "    Cyan      -> [Pulse(..pulse, dir: turn_right(pulse.dir))]\n"
      <> "    SolarGold -> [pulse]\n"
      <> "    Violet    -> splitter(pulse)\n"
      <> "  }\n"
      <> "}"
    ColorLens ->
      pos_comment
      <> "fn color_lens(pulse: Pulse) -> Pulse {\n"
      <> "  pulse\n"
      <> "  |> map_color(fn(c) {\n"
      <> "    case c {\n"
      <> "      LucyPink -> Cyan  | Cyan -> SolarGold\n"
      <> "      SolarGold -> Violet | Violet -> LucyPink\n"
      <> "    }\n"
      <> "  })\n"
      <> "}"
    HarmonicBell ->
      pos_comment
      <> "fn harmonic_bell(pulse: Pulse) -> Pulse {\n"
      <> "  Pulse(\n"
      <> "    ..pulse,\n"
      <> "    wave: upgrade_wave(pulse.wave),\n"
      <> "    pitch: pulse.pitch + 2,\n"
      <> "  )\n"
      <> "}"
    FusionCore(out_dir) ->
      pos_comment
      <> "fn fusion_core(arrivals: List(Pulse)) -> Result(Pulse, FusionError) {\n"
      <> "  case arrivals {\n"
      <> "    [a, b, ..] -> Ok(Pulse(\n"
      <> "      color: fuse_colors(a.color, b.color),\n"
      <> "      wave: Chord,\n"
      <> "      dir: "
      <> dir_name_gleam(out_dir)
      <> ",\n"
      <> "    ))\n"
      <> "    _ -> Error(NeedSynchronizedPulses)\n"
      <> "  }\n"
      <> "}"
    PhaseDelay ->
      pos_comment
      <> "fn phase_delay(pulse: Pulse) -> Pulse {\n"
      <> "  // Orbits in immutable state for +1 tick\n"
      <> "  Pulse(..pulse, holding: True)\n"
      <> "}"
    Resonator(req_color, req_wave, charge, _) -> {
      let c_pat = case req_color {
        Some(c) -> color_name_gleam(c)
        None -> "_"
      }
      let w_pat = case req_wave {
        Some(w) -> wave_name_gleam(w)
        None -> "_"
      }
      pos_comment
      <> "// Charge: "
      <> int.to_string(charge)
      <> " / "
      <> int.to_string(resonance_max)
      <> "\n"
      <> "case pulse.color, pulse.wave {\n"
      <> "  "
      <> c_pat
      <> ", "
      <> w_pat
      <> " -> Ok(resonate_constellation())\n"
      <> "  _, _ -> Error(TypeMismatch)\n"
      <> "}"
    }
    NebulaWall ->
      pos_comment <> "// Nebula crystal: absorbs incoming starlight\nError(BlockedByNebula)"
  }
}

/// Formats an active pulse's transformation pipeline as a Gleam `|>` chain.
pub fn pulse_to_gleam_code(pulse: Pulse) -> String {
  let steps = list.reverse(pulse.trace)
  let pipeline = case steps {
    [] -> "Pulse(" <> color_name_gleam(pulse.color) <> ", " <> wave_name_gleam(pulse.wave) <> ")"
    [first, ..rest] ->
      list.fold(rest, first, fn(acc, step) { acc <> "\n|> " <> step })
  }
  "// Active Pulse #"
  <> int.to_string(pulse.id)
  <> " → "
  <> color_name_gleam(pulse.color)
  <> " · "
  <> wave_name_gleam(pulse.wave)
  <> " ("
  <> pitch_note_name(pulse.pitch)
  <> ")\n"
  <> pipeline
}

pub fn count_player_nodes(tiles: Dict(Coord, Tile)) -> Int {
  tiles
  |> dict.values
  |> list.filter(fn(t) { !t.locked })
  |> list.length
}

pub fn summarize_requirements(
  req_color: Option(StarColor),
  req_wave: Option(Waveform),
) -> String {
  let c_txt = case req_color {
    Some(c) -> color_name_ja(c)
    None -> "任意の色"
  }
  let w_txt = case req_wave {
    Some(w) -> wave_name_ja(w)
    None -> "任意の波形"
  }
  string.append(c_txt, " / " <> w_txt)
}

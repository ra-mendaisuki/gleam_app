//// Handcrafted Constellation Puzzle Campaign (6 stages) and
//// Generative Cosmic Synth Sandbox Presets (4 presets).

import gleam/list
import gleam/option.{None, Some}
import starlight/types.{
  type Coord, type Level, type Preset, type Tile, type TileKind, Bell, Chord,
  ColorLens, ColorPrism, Coord, Cyan, East, FusionCore, HarmonicBell, Level,
  LucyPink, MirrorBack, MirrorSlash, NebulaWall, PhaseDelay, Preset, Pulsar,
  Resonator, Sine, SolarGold, South, Splitter, Tile, ToolColorLens,
  ToolColorPrism, ToolEraser, ToolFusionCore, ToolHarmonicBell, ToolMirrorBack,
  ToolMirrorSlash, ToolPhaseDelay, ToolPulsar, ToolResonator, ToolSplitter,
  Triangle, West,
}

fn locked(x: Int, y: Int, kind: TileKind) -> #(Coord, Tile) {
  #(Coord(x, y), Tile(kind: kind, locked: True))
}

fn unlocked(x: Int, y: Int, kind: TileKind) -> #(Coord, Tile) {
  #(Coord(x, y), Tile(kind: kind, locked: False))
}

pub fn all_sandbox_tools() {
  [
    ToolMirrorSlash,
    ToolMirrorBack,
    ToolSplitter,
    ToolColorPrism,
    ToolColorLens,
    ToolHarmonicBell,
    ToolFusionCore,
    ToolPhaseDelay,
    ToolPulsar,
    ToolResonator,
    ToolEraser,
  ]
}

pub fn all_levels() -> List(Level) {
  [level_1(), level_2(), level_3(), level_4(), level_5(), level_6()]
}

pub fn get_level(index: Int) -> Level {
  find_or_first(all_levels(), index, level_1())
}

pub fn all_presets() -> List(Preset) {
  [preset_1(), preset_2(), preset_3(), preset_4()]
}

pub fn get_preset(index: Int) -> Preset {
  find_or_first(all_presets(), index, preset_1())
}

fn find_or_first(items: List(a), index: Int, fallback: a) -> a {
  case items, index {
    [], _ -> fallback
    [first, ..], n if n <= 0 -> first
    [_, ..rest], n -> find_or_first(rest, n - 1, fallback)
  }
}

// PUZZLE CAMPAIGN -------------------------------------------------------------

/// Stage 1: Pipe Operator `|>` basics
fn level_1() -> Level {
  Level(
    id: 1,
    title_ja: "Stage 1: はじめてのパイプライン",
    subtitle_gleam: "pulse |> reflect_north |> reflect_east",
    description_ja: "星雲クリスタルを迂回して、ルーシーピンクの星光を右上の共鳴スターへ届けましょう。",
    lucy_hint_ja: "★ ルーシーのヒント: (3, 3) に「ミラー /」を置くと右向きの光が真上へ反射するよ！そのまま (3, 1) にもう1枚「ミラー /」を置いてみてね。",
    par_nodes: 2,
    allowed_tools: [ToolMirrorSlash, ToolMirrorBack, ToolEraser],
    initial_tiles: [
      locked(1, 3, Pulsar(East, LucyPink, None, Sine, 2)),
      locked(4, 3, NebulaWall),
      locked(4, 2, NebulaWall),
      locked(4, 4, NebulaWall),
      locked(7, 1, Resonator(Some(LucyPink), None, 0, 0)),
    ],
    solution_tiles: [
      #(Coord(3, 3), MirrorSlash),
      #(Coord(3, 1), MirrorSlash),
    ],
  )
}

/// Stage 2: Pure Function Transformations
fn level_2() -> Level {
  Level(
    id: 2,
    title_ja: "Stage 2: 純粋関数のレンズと倍音",
    subtitle_gleam: "pulse |> map_color(Cyan) |> harmonize(Triangle)",
    description_ja: "共鳴スターは「スターシアン色 × Triangle（三角波）」の光を求めています。レンズと倍音ベルをパイプラインに組み込みましょう。",
    lucy_hint_ja: "★ ルーシーのヒント: 光の通り道に「色変換 fn」を1つ置くと Pink → Cyan に、「倍音ベル」を1つ置くと Sine → Triangle に進化するよ！",
    par_nodes: 4,
    allowed_tools: [
      ToolMirrorSlash,
      ToolMirrorBack,
      ToolColorLens,
      ToolHarmonicBell,
      ToolEraser,
    ],
    initial_tiles: [
      locked(1, 5, Pulsar(East, LucyPink, None, Sine, 2)),
      locked(3, 2, NebulaWall),
      locked(3, 3, NebulaWall),
      locked(7, 2, Resonator(Some(Cyan), Some(Triangle), 0, 0)),
    ],
    solution_tiles: [
      #(Coord(3, 5), ColorLens),
      #(Coord(5, 5), MirrorSlash),
      #(Coord(5, 3), HarmonicBell),
      #(Coord(5, 2), MirrorSlash),
    ],
  )
}

/// Stage 3: Exhaustive `case` Pattern-Matching Prism
fn level_3() -> Level {
  Level(
    id: 3,
    title_ja: "Stage 3: case パターンマッチ分光器",
    subtitle_gleam: "case pulse.color { LucyPink -> Left | Cyan -> Right }",
    description_ja: "ピンクとシアンの光を交互に放つ連星パルサー！狭い星雲の隙間 (4, 3) を通したあと、「分光 case」で上下2つの共鳴スターへ自動仕分けしましょう。",
    lucy_hint_ja: "★ ルーシーのヒント: まず (3, 1) と (3, 3) に「ミラー \\」を置いて隙間 (4, 3) に光を通そう！次に (6, 3) に「分光 case」を置くと、Pinkは左（上）、Cyanは右（下）へ自動で振り分けられるよ！",
    par_nodes: 3,
    allowed_tools: [
      ToolMirrorSlash,
      ToolMirrorBack,
      ToolColorPrism,
      ToolEraser,
    ],
    initial_tiles: [
      locked(1, 1, Pulsar(East, LucyPink, Some(Cyan), Sine, 2)),
      locked(4, 0, NebulaWall),
      locked(4, 1, NebulaWall),
      locked(4, 2, NebulaWall),
      locked(4, 4, NebulaWall),
      locked(4, 5, NebulaWall),
      locked(4, 6, NebulaWall),
      locked(6, 1, Resonator(Some(LucyPink), None, 0, 0)),
      locked(6, 5, Resonator(Some(Cyan), None, 0, 0)),
    ],
    solution_tiles: [
      #(Coord(3, 1), MirrorBack),
      #(Coord(3, 3), MirrorBack),
      #(Coord(6, 3), ColorPrism),
    ],
  )
}

/// Stage 4: Immutable Data Forking (`Splitter`)
fn level_4() -> Level {
  Level(
    id: 4,
    title_ja: "Stage 4: 不変データの分岐リファクタリング",
    subtitle_gleam: "let cyan = map_color(p) in [top(cyan), bottom(cyan)]",
    description_ja: "上のスターは「Cyan」、下のスターは「Gold × Triangle」が必要ですが、分岐後の上ルートには空きマスがありません。分岐する『前』に共通変換を行いましょう！",
    lucy_hint_ja: "★ ルーシーのヒント: (5, 2) に「分岐 |>」を置く前に、(3, 2) で「色変換 fn」を使って Pink → Cyan に変えておこう！そうすれば上はそのまま Cyan で届き、下はあと1回の色変換で Gold になるよ！",
    par_nodes: 4,
    allowed_tools: [
      ToolMirrorSlash,
      ToolMirrorBack,
      ToolSplitter,
      ToolColorLens,
      ToolHarmonicBell,
      ToolEraser,
    ],
    initial_tiles: [
      locked(1, 2, Pulsar(East, LucyPink, None, Sine, 2)),
      locked(4, 1, NebulaWall),
      locked(6, 1, NebulaWall),
      locked(5, 1, Resonator(Some(Cyan), None, 0, 0)),
      locked(5, 6, Resonator(Some(SolarGold), Some(Triangle), 0, 0)),
    ],
    solution_tiles: [
      #(Coord(3, 2), ColorLens),
      #(Coord(5, 2), Splitter),
      #(Coord(5, 4), ColorLens),
      #(Coord(5, 5), HarmonicBell),
    ],
  )
}

/// Stage 5: Synchronous Beam Fusion & Phase Delay (`Result` / Async Sync)
fn level_5() -> Level {
  Level(
    id: 5,
    title_ja: "Stage 5: 非同期ストリームの位相同期と融合",
    subtitle_gleam: "fuse(pink_stream, delay(cyan_stream, 1)) -> Ok(Chord)",
    description_ja: "右のスターは「SolarGold × Chord（和音）」を要求しています！PinkとCyanを同じ拍に「融合コア」へ飛び込ませるため、距離が1マス短い下ルートを「位相遅延」で同期させましょう。",
    lucy_hint_ja: "★ ルーシーのヒント: (4, 1) に「ミラー \\」、(4, 5) に「ミラー /」、中央 (4, 3) に右向きの「融合コア」を置こう。下のCyan光が1拍早く着いてしまうので、(3, 5) か (4, 4) に「位相遅延」を置けばピタッと同時融合するよ！",
    par_nodes: 4,
    allowed_tools: [
      ToolMirrorSlash,
      ToolMirrorBack,
      ToolFusionCore,
      ToolPhaseDelay,
      ToolEraser,
    ],
    initial_tiles: [
      locked(1, 1, Pulsar(East, LucyPink, None, Sine, 3)),
      locked(2, 5, Pulsar(East, Cyan, None, Sine, 3)),
      locked(5, 1, NebulaWall),
      locked(5, 5, NebulaWall),
      locked(7, 3, Resonator(Some(SolarGold), Some(Chord), 0, 0)),
    ],
    solution_tiles: [
      #(Coord(4, 1), MirrorBack),
      #(Coord(3, 5), PhaseDelay),
      #(Coord(4, 5), MirrorSlash),
      #(Coord(4, 3), FusionCore(East)),
    ],
  )
}

/// Stage 6: Grand Constellation Finale
fn level_6() -> Level {
  Level(
    id: 6,
    title_ja: "Stage 6: ルーシーの黄金星座（Grand Pipeline）",
    subtitle_gleam: "pulsar |> fork_diamond |> transform |> fuse_harmony",
    description_ja: "最終ステージ！たった1つのパルサーから星光をダイヤモンド状に分岐・変換・再融合させ、3つすべての共鳴スターを同時に輝かせましょう！",
    lucy_hint_ja: "★ ルーシーのヒント: (2, 3) で上下に分岐！上は (2, 1) でさらに左右分岐して左のPinkスターと右の (5, 1)「\\」へ。下は (2, 4) でCyanに変換してから (2, 5) で左右分岐し、左は (1, 5) 倍音ベル経由で下のスターへ、右は (5, 5)「/」経由で (5, 3) の「融合コア」へ合流させよう！",
    par_nodes: 8,
    allowed_tools: [
      ToolMirrorSlash,
      ToolMirrorBack,
      ToolSplitter,
      ToolColorPrism,
      ToolColorLens,
      ToolHarmonicBell,
      ToolFusionCore,
      ToolPhaseDelay,
      ToolEraser,
    ],
    initial_tiles: [
      locked(0, 3, Pulsar(East, LucyPink, None, Sine, 2)),
      locked(0, 1, Resonator(Some(LucyPink), None, 0, 0)),
      locked(0, 5, Resonator(Some(Cyan), Some(Triangle), 0, 0)),
      locked(8, 3, Resonator(Some(SolarGold), Some(Chord), 0, 0)),
      locked(3, 3, NebulaWall),
    ],
    solution_tiles: [
      #(Coord(2, 3), Splitter),
      #(Coord(2, 1), Splitter),
      #(Coord(5, 1), MirrorBack),
      #(Coord(2, 4), ColorLens),
      #(Coord(2, 5), Splitter),
      #(Coord(1, 5), HarmonicBell),
      #(Coord(5, 5), MirrorSlash),
      #(Coord(5, 3), FusionCore(East)),
    ],
  )
}

// GENERATIVE SANDBOX PRESETS --------------------------------------------------

/// Preset 1: Lucy's Starlight Canon (Launched initially in Sandbox or 1-click!)
fn preset_1() -> Preset {
  Preset(
    id: 1,
    title_ja: "♪ ルーシーの星光カノン",
    subtitle: "Lucy's Lydian Starlight Canon",
    description_ja: "連星パルサーと分光器・倍音ベル・位相遅延が織りなすリディア旋法の自動演奏オルゴール。自由にミラーを足してメロディを変えてみましょう！",
    tiles: [
      unlocked(0, 3, Pulsar(East, LucyPink, Some(Cyan), Sine, 2)),
      unlocked(3, 3, ColorPrism),
      unlocked(3, 1, MirrorSlash),
      unlocked(5, 1, HarmonicBell),
      unlocked(7, 1, MirrorBack),
      unlocked(7, 3, Resonator(None, None, 0, 0)),
      unlocked(3, 5, MirrorBack),
      unlocked(4, 5, PhaseDelay),
      unlocked(5, 5, ColorLens),
      unlocked(6, 5, HarmonicBell),
      unlocked(8, 5, Resonator(None, None, 0, 0)),
    ],
  )
}

/// Preset 2: BEAM Concurrent Swarm
fn preset_2() -> Preset {
  Preset(
    id: 2,
    title_ja: "⚡ BEAM 並行プロセスの群れ",
    subtitle: "Concurrent Immutable Actors",
    description_ja: "四方から放たれた不変パルスが中央のプリズム群で交差・分岐し、星座のように共鳴し続けるポリリズム回路。",
    tiles: [
      unlocked(0, 1, Pulsar(East, LucyPink, None, Triangle, 3)),
      unlocked(8, 5, Pulsar(West, Cyan, None, Triangle, 3)),
      unlocked(4, 0, Pulsar(South, SolarGold, None, Bell, 4)),
      unlocked(3, 1, ColorPrism),
      unlocked(5, 5, ColorPrism),
      unlocked(3, 5, MirrorBack),
      unlocked(5, 1, MirrorBack),
      unlocked(4, 3, Splitter),
      unlocked(1, 3, HarmonicBell),
      unlocked(7, 3, HarmonicBell),
      unlocked(0, 3, Resonator(None, None, 0, 0)),
      unlocked(8, 3, Resonator(None, None, 0, 0)),
      unlocked(4, 6, Resonator(None, None, 0, 0)),
    ],
  )
}

/// Preset 3: Twin Reactor Chord Symphony
fn preset_3() -> Preset {
  Preset(
    id: 3,
    title_ja: "★ 連星リアクターの和音交響曲",
    subtitle: "Dual Fusion Core Harmonic Pad",
    description_ja: "2基の融合コアが色と倍音を合成し、重厚な Chord（3和音パッド）と FM ベルのハーモニーを響かせます。",
    tiles: [
      unlocked(1, 0, Pulsar(South, LucyPink, None, Sine, 4)),
      unlocked(0, 2, Pulsar(East, Cyan, None, Sine, 4)),
      unlocked(1, 1, PhaseDelay),
      unlocked(1, 2, FusionCore(East)),
      unlocked(4, 2, Splitter),
      unlocked(4, 0, Resonator(None, None, 0, 0)),
      unlocked(4, 4, ColorLens),
      unlocked(4, 5, FusionCore(East)),
      unlocked(2, 5, Pulsar(East, SolarGold, None, Bell, 2)),
      unlocked(7, 5, Resonator(None, None, 0, 0)),
    ],
  )
}

/// Preset 4: Blank Cosmic Canvas
fn preset_4() -> Preset {
  Preset(
    id: 4,
    title_ja: "✦ 白紙の宇宙キャンバス",
    subtitle: "Blank Cosmic Synth Grid",
    description_ja: "ゼロから自分だけの光シンセサイザーやオリジナルパズルを設計できるフリーキャンバスです。",
    tiles: [
      unlocked(1, 3, Pulsar(East, LucyPink, None, Sine, 2)),
      unlocked(7, 3, Resonator(None, None, 0, 0)),
    ],
  )
}

/// Helper for applying a level's reference solution onto its initial tiles.
pub fn solved_board_for_level(level: Level) -> List(#(Coord, Tile)) {
  let solution =
    list.map(level.solution_tiles, fn(pair) {
      let #(coord, kind) = pair
      #(coord, Tile(kind: kind, locked: False))
    })
  list.append(level.initial_tiles, solution)
}

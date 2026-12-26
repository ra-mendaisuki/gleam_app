//// Pure Gleam HTML View Builder for Starlight Pipeworks.
//// Generates declarative HTML strings with `data-action` attributes
//// for zero-dependency event delegation back into the Gleam MVU loop.

import gleam/dict
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/string
import starlight/levels
import starlight/types.{
  type AppMode, type Coord, type Level, type Preset, type SimState, type Tool,
  PuzzleMode, Resonator, SandboxMode, ToolColorLens, ToolColorPrism, ToolEraser,
  ToolFusionCore, ToolHarmonicBell, ToolMirrorBack, ToolMirrorSlash,
  ToolPhaseDelay, ToolPulsar, ToolResonator, ToolSplitter, color_hex,
  count_player_nodes, pulse_to_gleam_code, resonance_max,
  summarize_requirements, tile_to_gleam_code, tool_gleam_hint, tool_label_ja,
}

pub type ViewContext {
  ViewContext(
    mode: AppMode,
    sim: SimState,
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

pub fn render_header(ctx: ViewContext) -> String {
  let is_puzzle = case ctx.mode {
    PuzzleMode(_) -> True
    SandboxMode(_) -> False
  }
  let solved_count = list.length(ctx.completed_levels)
  let total_levels = list.length(levels.all_levels())

  let puzzle_tab_cls = case is_puzzle {
    True -> "mode-tab active"
    False -> "mode-tab"
  }
  let sandbox_tab_cls = case is_puzzle {
    True -> "mode-tab"
    False -> "mode-tab active"
  }

  let sound_cls = case ctx.sound_enabled {
    True -> "pill-btn sound-on"
    False -> "pill-btn sound-off"
  }
  let sound_txt = case ctx.sound_enabled {
    True -> "🔊 Synth ON"
    False -> "🔇 Muted"
  }

  let tempo_txt = case ctx.tempo_ms {
    n if n >= 500 -> "⏱ Chill (105 BPM)"
    n if n <= 300 -> "⏱ Hyper (210 BPM)"
    _ -> "⏱ Cosmic (150 BPM)"
  }

  "<div class=\"topbar-inner\">"
  <> "<div class=\"brand\">"
  <> "<span class=\"lucy-star\" title=\"Lucy the Gleam Starfish\">★</span>"
  <> "<div>"
  <> "<h1 class=\"brand-title\">Starlight Pipeworks <span class=\"gleam-badge\">Built with Gleam 1.19</span></h1>"
  <> "<p class=\"brand-sub\">星光のパイプライン工房 — 純粋関数・パターンマッチ・宇宙シンセパズル</p>"
  <> "</div>"
  <> "</div>"
  <> "<div class=\"mode-tabs\">"
  <> "<button class=\""
  <> puzzle_tab_cls
  <> "\" data-action=\"mode-puzzle\">🧩 星座パズル <span class=\"tab-count\">"
  <> int.to_string(solved_count)
  <> "/"
  <> int.to_string(total_levels)
  <> " ★</span></button>"
  <> "<button class=\""
  <> sandbox_tab_cls
  <> "\" data-action=\"mode-sandbox\">🎹 宇宙シンセ・サンドボックス</button>"
  <> "</div>"
  <> "<div class=\"top-controls\">"
  <> "<button class=\"pill-btn\" data-action=\"cycle-tempo\">"
  <> tempo_txt
  <> "</button>"
  <> "<button class=\""
  <> sound_cls
  <> "\" data-action=\"toggle-sound\">"
  <> sound_txt
  <> "</button>"
  <> "</div>"
  <> "</div>"
}

pub fn render_stage_header(ctx: ViewContext) -> String {
  case ctx.mode {
    PuzzleMode(idx) -> render_puzzle_header(ctx, levels.get_level(idx), idx)
    SandboxMode(idx) -> render_sandbox_header(ctx, levels.get_preset(idx), idx)
  }
}

fn render_puzzle_header(ctx: ViewContext, level: Level, idx: Int) -> String {
  let stage_pills =
    levels.all_levels()
    |> list.index_map(fn(lvl, i) {
      let is_cur = i == idx
      let is_done = list.contains(ctx.completed_levels, lvl.id)
      let cls = case is_cur, is_done {
        True, True -> "stage-pill current solved"
        True, False -> "stage-pill current"
        False, True -> "stage-pill solved"
        False, False -> "stage-pill"
      }
      let star = case is_done {
        True -> " ★"
        False -> ""
      }
      "<button class=\""
      <> cls
      <> "\" data-action=\"select-level\" data-value=\""
      <> int.to_string(i)
      <> "\">Stage "
      <> int.to_string(lvl.id)
      <> star
      <> "</button>"
    })
    |> string.join("")

  let placed = count_player_nodes(ctx.sim.tiles)
  let par_cls = case placed <= level.par_nodes {
    True -> "metric-badge good"
    False -> "metric-badge"
  }

  let req_badges = render_target_summary(ctx.sim)

  let hint_box = case ctx.show_hint {
    True ->
      "<div class=\"lucy-hint-box\">"
      <> escape_html(level.lucy_hint_ja)
      <> "</div>"
    False -> ""
  }

  let victory_banner = case ctx.sim.solved {
    False -> ""
    True -> {
      let next_btn = case idx + 1 < list.length(levels.all_levels()) {
        True ->
          "<button class=\"victory-next-btn\" data-action=\"next-level\">次のステージへ進む ▶</button>"
        False ->
          "<button class=\"victory-next-btn\" data-action=\"mode-sandbox\">🎹 サンドボックスで自由に作曲する ▶</button>"
      }
      "<div class=\"victory-banner\">"
      <> "<div class=\"victory-text\">"
      <> "<span class=\"victory-star\">★</span> "
      <> "<strong>CONSTELLATION COMPLETE!</strong> すべての共鳴スターが輝き、美しいリディア和音が完成しました！"
      <> "</div>"
      <> next_btn
      <> "</div>"
    }
  }

  "<div class=\"stage-nav\">"
  <> stage_pills
  <> "</div>"
  <> "<div class=\"stage-card\">"
  <> "<div class=\"stage-card-top\">"
  <> "<div>"
  <> "<h2 class=\"stage-title\">"
  <> escape_html(level.title_ja)
  <> "</h2>"
  <> "<code class=\"stage-gleam-sig\">"
  <> escape_html(level.subtitle_gleam)
  <> "</code>"
  <> "</div>"
  <> "<div class=\"stage-actions\">"
  <> "<span class=\""
  <> par_cls
  <> "\">配置ノード: "
  <> int.to_string(placed)
  <> " / Par "
  <> int.to_string(level.par_nodes)
  <> "</span>"
  <> "<button class=\"action-btn hint-btn\" data-action=\"toggle-hint\">💡 ヒント</button>"
  <> "<button class=\"action-btn solve-btn\" data-action=\"apply-solution\" title=\"模範解答のパイプラインを自動配置します\">✨ 解答例を配置</button>"
  <> "<button class=\"action-btn danger-btn\" data-action=\"clear-placed\">🧹 クリア</button>"
  <> "</div>"
  <> "</div>"
  <> "<p class=\"stage-desc\">"
  <> escape_html(level.description_ja)
  <> "</p>"
  <> req_badges
  <> hint_box
  <> victory_banner
  <> "</div>"
}

fn render_target_summary(sim: SimState) -> String {
  let targets =
    sim.tiles
    |> dict.to_list
    |> list.filter_map(fn(pair) {
      let #(coord, tile) = pair
      case tile.kind {
        Resonator(rc, rw, charge, _) ->
          case rc, rw {
            None, None -> Error(Nil)
            _, _ -> Ok(#(coord, rc, rw, charge))
          }
        _ -> Error(Nil)
      }
    })

  case targets {
    [] -> ""
    items -> {
      let chips =
        list.map(items, fn(item) {
          let #(coord, rc, rw, charge) = item
          let done_cls = case charge >= resonance_max {
            True -> "target-chip charged"
            False -> "target-chip"
          }
          let dot_color = case rc {
            Some(c) -> color_hex(c)
            None -> "#e2e8f0"
          }
          "<span class=\""
          <> done_cls
          <> "\">"
          <> "<span class=\"chip-dot\" style=\"background:"
          <> dot_color
          <> "\"></span>"
          <> "★("
          <> int.to_string(coord.x)
          <> ","
          <> int.to_string(coord.y)
          <> "): "
          <> escape_html(summarize_requirements(rc, rw))
          <> " <strong>["
          <> int.to_string(charge)
          <> "/"
          <> int.to_string(resonance_max)
          <> "]</strong></span>"
        })
        |> string.join("")
      "<div class=\"target-chips\">" <> chips <> "</div>"
    }
  }
}

fn render_sandbox_header(ctx: ViewContext, preset: Preset, idx: Int) -> String {
  let preset_pills =
    levels.all_presets()
    |> list.index_map(fn(p, i) {
      let cls = case i == idx {
        True -> "stage-pill current"
        False -> "stage-pill"
      }
      "<button class=\""
      <> cls
      <> "\" data-action=\"select-preset\" data-value=\""
      <> int.to_string(i)
      <> "\">"
      <> escape_html(p.title_ja)
      <> "</button>"
    })
    |> string.join("")

  let active_pulses = list.length(ctx.sim.pulses)

  "<div class=\"stage-nav\">"
  <> preset_pills
  <> "</div>"
  <> "<div class=\"stage-card\">"
  <> "<div class=\"stage-card-top\">"
  <> "<div>"
  <> "<h2 class=\"stage-title\">"
  <> escape_html(preset.title_ja)
  <> "</h2>"
  <> "<code class=\"stage-gleam-sig\">"
  <> escape_html(preset.subtitle)
  <> "</code>"
  <> "</div>"
  <> "<div class=\"stage-actions\">"
  <> "<span class=\"metric-badge good\">アクティブ光線: "
  <> int.to_string(active_pulses)
  <> "</span>"
  <> "<button class=\"action-btn\" data-action=\"reload-preset\">↻ プリセット復元</button>"
  <> "<button class=\"action-btn danger-btn\" data-action=\"clear-sandbox\">🧹 全消去</button>"
  <> "</div>"
  <> "</div>"
  <> "<p class=\"stage-desc\">"
  <> escape_html(preset.description_ja)
  <> "（パルサーや融合コアを再クリックすると向きや発射色が切り替わります）</p>"
  <> "</div>"
}

pub fn render_palette(ctx: ViewContext) -> String {
  let tools = case ctx.mode {
    PuzzleMode(idx) -> levels.get_level(idx).allowed_tools
    SandboxMode(_) -> levels.all_sandbox_tools()
  }

  let cards =
    list.index_map(tools, fn(tool, i) {
      let active_cls = case tool == ctx.selected_tool {
        True -> "tool-btn active"
        False -> "tool-btn"
      }
      let key_hint = case i < 9 {
        True -> "[" <> int.to_string(i + 1) <> "]"
        False -> ""
      }
      "<button class=\""
      <> active_cls
      <> "\" data-action=\"select-tool\" data-value=\""
      <> tool_id(tool)
      <> "\">"
      <> "<span class=\"tool-glyph "
      <> tool_accent_class(tool)
      <> "\">"
      <> tool_glyph(tool)
      <> "</span>"
      <> "<span class=\"tool-meta\">"
      <> "<span class=\"tool-name\">"
      <> escape_html(tool_label_ja(tool))
      <> "</span>"
      <> "<span class=\"tool-key\">"
      <> key_hint
      <> "</span>"
      <> "</span>"
      <> "</button>"
    })
    |> string.join("")

  "<div class=\"panel-section\">"
  <> "<div class=\"panel-header\">"
  <> "<h3>🛠 光の関数パレット</h3>"
  <> "<span class=\"panel-tip\">左クリック: 配置/回転 · 右クリック: 消去</span>"
  <> "</div>"
  <> "<div class=\"tool-grid\">"
  <> cards
  <> "</div>"
  <> "<div class=\"tool-hint-bar\">"
  <> "<code>"
  <> escape_html(tool_gleam_hint(ctx.selected_tool))
  <> "</code>"
  <> "</div>"
  <> "</div>"
}

pub fn render_inspector(ctx: ViewContext) -> String {
  let focus_coord = case ctx.hover_coord {
    Some(c) -> Some(c)
    None -> ctx.selected_coord
  }

  let code_snippet = pick_inspector_code(ctx, focus_coord)

  "<div class=\"panel-section inspector-section\">"
  <> "<div class=\"panel-header\">"
  <> "<h3>⚡ Live Gleam コード・インスペクタ</h3>"
  <> "<span class=\"panel-tip\">盤面ホバーで実際の型と関数を表示</span>"
  <> "</div>"
  <> "<pre class=\"gleam-code-box\"><code>"
  <> escape_html(code_snippet)
  <> "</code></pre>"
  <> "<div class=\"rules-legend\">"
  <> "<div class=\"legend-title\">📖 光学＆関数リファレンス</div>"
  <> "<div class=\"legend-row\"><span class=\"leg-tag pink\">分光 case</span><span>Pink ↰左折 · Cyan ↱右折 · Gold ⇡直進 · Violet ⑂両分岐</span></div>"
  <> "<div class=\"legend-row\"><span class=\"leg-tag cyan\">色変換 fn</span><span>Pink → Cyan → Gold → Violet → Pink</span></div>"
  <> "<div class=\"legend-row\"><span class=\"leg-tag gold\">倍音ベル</span><span>Sine → Triangle → Bell → Chord (+音程)</span></div>"
  <> "<div class=\"legend-row\"><span class=\"leg-tag violet\">融合コア</span><span>同拍に2光線合流で色合成＋Chord発射（Pink+Cyan=Gold）</span></div>"
  <> "</div>"
  <> "</div>"
}

fn pick_inspector_code(ctx: ViewContext, focus: Option(Coord)) -> String {
  case focus {
    Some(c) -> {
      // Check if an active pulse is currently on `c`
      let pulse_here =
        list.find(ctx.sim.pulses, fn(p) { p.pos == c && !p.absorbed })
      case pulse_here, dict.get(ctx.sim.tiles, c) {
        Ok(p), Ok(tile) ->
          pulse_to_gleam_code(p) <> "\n\n" <> tile_to_gleam_code(c, tile)
        Ok(p), Error(_) -> pulse_to_gleam_code(p)
        Error(_), Ok(tile) -> tile_to_gleam_code(c, tile)
        Error(_), Error(_) ->
          "// Empty space at ("
          <> int.to_string(c.x)
          <> ", "
          <> int.to_string(c.y)
          <> ")\n// クリックして「"
          <> tool_label_ja(ctx.selected_tool)
          <> "」を配置\n"
          <> tool_gleam_hint(ctx.selected_tool)
      }
    }
    None -> {
      case list.find(ctx.sim.pulses, fn(p) { !p.absorbed }) {
        Ok(p) -> pulse_to_gleam_code(p)
        Error(_) ->
          "// Gleam 1.19 Pure Functional Simulation\n"
          <> "// 盤面のノードや光パルスにマウスを重ねると、\n"
          <> "// その場で評価されている Gleam のパイプライン式が表示されます。\n"
          <> "SimState(tick: "
          <> int.to_string(ctx.sim.tick)
          <> ", pulses: []) |> engine.step()"
      }
    }
  }
}

pub fn tool_id(tool: Tool) -> String {
  case tool {
    ToolMirrorSlash -> "mirror_slash"
    ToolMirrorBack -> "mirror_back"
    ToolSplitter -> "splitter"
    ToolColorPrism -> "color_prism"
    ToolColorLens -> "color_lens"
    ToolHarmonicBell -> "harmonic_bell"
    ToolFusionCore -> "fusion_core"
    ToolPhaseDelay -> "phase_delay"
    ToolPulsar -> "pulsar"
    ToolResonator -> "resonator"
    ToolEraser -> "eraser"
  }
}

pub fn tool_from_id(id: String) -> Option(Tool) {
  case id {
    "mirror_slash" -> Some(ToolMirrorSlash)
    "mirror_back" -> Some(ToolMirrorBack)
    "splitter" -> Some(ToolSplitter)
    "color_prism" -> Some(ToolColorPrism)
    "color_lens" -> Some(ToolColorLens)
    "harmonic_bell" -> Some(ToolHarmonicBell)
    "fusion_core" -> Some(ToolFusionCore)
    "phase_delay" -> Some(ToolPhaseDelay)
    "pulsar" -> Some(ToolPulsar)
    "resonator" -> Some(ToolResonator)
    "eraser" -> Some(ToolEraser)
    _ -> None
  }
}

fn tool_glyph(tool: Tool) -> String {
  case tool {
    ToolMirrorSlash -> "／"
    ToolMirrorBack -> "＼"
    ToolSplitter -> "|>"
    ToolColorPrism -> "△"
    ToolColorLens -> "◎"
    ToolHarmonicBell -> "♪"
    ToolFusionCore -> "⊕"
    ToolPhaseDelay -> "⏳"
    ToolPulsar -> "✦"
    ToolResonator -> "★"
    ToolEraser -> "✕"
  }
}

fn tool_accent_class(tool: Tool) -> String {
  case tool {
    ToolMirrorSlash | ToolMirrorBack -> "acc-cyan"
    ToolSplitter -> "acc-pink"
    ToolColorPrism -> "acc-prism"
    ToolColorLens -> "acc-violet"
    ToolHarmonicBell -> "acc-gold"
    ToolFusionCore -> "acc-fusion"
    ToolPhaseDelay -> "acc-cyan"
    ToolPulsar -> "acc-pink"
    ToolResonator -> "acc-gold"
    ToolEraser -> "acc-muted"
  }
}

fn escape_html(text: String) -> String {
  text
  |> string.replace("&", "&amp;")
  |> string.replace("<", "&lt;")
  |> string.replace(">", "&gt;")
  |> string.replace("\"", "&quot;")
}

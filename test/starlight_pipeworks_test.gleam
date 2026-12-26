import gleam/list
import gleam/option.{None, Some}
import gleeunit
import server
import starlight/engine
import starlight/history
import starlight/levels
import starlight/types.{
  type SimState, Chord, ColorPrism, Coord, Cyan, East, FusionCore, LucyPink,
  North, PhaseDelay, Pulsar, Resonator, Sine, SolarGold, South, Tile,
  ToolMirrorSlash, Violet, West, reflect_back, reflect_slash,
}

pub fn main() -> Nil {
  gleeunit.main()
}

fn run_ticks(sim: SimState, n: Int) -> SimState {
  case n <= 0 {
    True -> sim
    False -> run_ticks(engine.step(sim), n - 1)
  }
}

// 1. Optical Reflection Geometry Tests
pub fn mirror_reflection_geometry_test() {
  assert reflect_slash(East) == North
  assert reflect_slash(North) == East
  assert reflect_slash(West) == South
  assert reflect_slash(South) == West

  assert reflect_back(East) == South
  assert reflect_back(South) == East
  assert reflect_back(West) == North
  assert reflect_back(North) == West
}

// 2. Exhaustive `case` ColorPrism Pattern Matching Test
pub fn color_prism_pattern_matching_test() {
  // Pink turns Left (East -> North), Cyan turns Right (East -> South),
  // Gold goes Straight (East -> East), Violet splits both North & South!
  let check_color = fn(color) {
    let sim0 =
      engine.new_sim([
        #(Coord(1, 3), Tile(Pulsar(East, color, None, Sine, 10), True)),
        #(Coord(2, 3), Tile(ColorPrism, False)),
      ])
    // Tick 1: emits from (1,3) into (2,3) ColorPrism
    let sim1 = engine.step(sim0)
    list.map(sim1.pulses, fn(p) { p.dir })
  }

  assert check_color(LucyPink) == [North]
  assert check_color(Cyan) == [South]
  assert check_color(SolarGold) == [East]
  assert check_color(Violet) == [North, South]
}

// 3. Synchronous FusionCore & PhaseDelay Test
pub fn fusion_core_requires_synchronized_streams_test() {
  // Unsynchronized: Pink at (1,3) -> (3,3) takes 2 ticks; Cyan at (2,4) -> (2,3)?
  // Here Pink is 1 tile further from (3,3) than Cyan at (3,4):
  let unsynced =
    engine.new_sim([
      #(Coord(1, 3), Tile(Pulsar(East, LucyPink, None, Sine, 5), True)),
      #(Coord(3, 4), Tile(Pulsar(North, Cyan, None, Sine, 5), True)),
      #(Coord(3, 3), Tile(FusionCore(East), False)),
      #(Coord(5, 3), Tile(Resonator(Some(SolarGold), Some(Chord), 0, 0), True)),
    ])
    |> run_ticks(20)
  assert unsynced.solved == False

  // Add PhaseDelay so Cyan waits 1 extra beat before hitting FusionCore:
  let synced =
    engine.new_sim([
      #(Coord(1, 3), Tile(Pulsar(East, LucyPink, None, Sine, 5), True)),
      #(Coord(3, 5), Tile(Pulsar(North, Cyan, None, Sine, 5), True)),
      #(Coord(3, 4), Tile(PhaseDelay, False)),
      #(Coord(3, 3), Tile(FusionCore(East), False)),
      #(Coord(5, 3), Tile(Resonator(Some(SolarGold), Some(Chord), 0, 0), True)),
    ])
    |> run_ticks(25)

  // Wait: let's check distance for `synced`:
  // Pink: (1,3)->(2,3) [t1], (2,3)->(3,3) [t2]!
  // Cyan from (3,5) with PhaseDelay at (3,4):
  // (3,5)->(3,4) [t1, holding=True], (3,4) orbit [t2], (3,4)->(3,3) [t3]!
  // That's t2 vs t3 (1 off!), so Pink from (0,3) arrives at (3,3) on t3!
  assert synced.solved == False

  let exact_synced =
    engine.new_sim([
      #(Coord(0, 3), Tile(Pulsar(East, LucyPink, None, Sine, 5), True)),
      #(Coord(3, 5), Tile(Pulsar(North, Cyan, None, Sine, 5), True)),
      #(Coord(3, 4), Tile(PhaseDelay, False)),
      #(Coord(3, 3), Tile(FusionCore(East), False)),
      #(Coord(5, 3), Tile(Resonator(Some(SolarGold), Some(Chord), 0, 0), True)),
    ])
    |> run_ticks(25)
  assert exact_synced.solved == True
}

// 4. Immutable Time-Travel History Rewind & Branching Test
pub fn history_time_travel_and_branching_test() {
  let lvl1 = levels.get_level(0)
  let h0 = history.new(engine.new_sim(lvl1.initial_tiles))
  let h1 = history.push(h0, engine.step(history.current(h0)))
  let h2 = history.push(h1, engine.step(history.current(h1)))
  assert history.current(h2).tick == 2

  // Rewind back to tick 1
  let rewound = history.step_back(h2)
  assert history.current(rewound).tick == 1

  // Edit board in the past and push a new branched tick 2!
  let edited =
    engine.apply_tool(history.current(rewound), Coord(3, 3), ToolMirrorSlash)
  let branched =
    rewound
    |> history.replace_current(edited)
  let branched_next = history.push(branched, engine.step(history.current(branched)))
  assert history.current(branched_next).tick == 2
  assert history.length(branched_next) == 3
}

// 5. End-to-End Verification of ALL 6 Puzzle Levels!
pub fn all_six_campaign_puzzles_solvable_test() {
  list.each(levels.all_levels(), fn(lvl) {
    // Unsolved board must NOT auto-solve
    let initial_after_run =
      engine.new_sim(lvl.initial_tiles)
      |> run_ticks(24)
    assert initial_after_run.solved == False

    // Reference solution board MUST solve cleanly within 28 ticks!
    let solved_after_run =
      engine.new_sim(levels.solved_board_for_level(lvl))
      |> run_ticks(28)
    assert solved_after_run.solved == True
  })
}

// 6. HTTP Router Security & Content-Type Test
pub fn server_router_test() {
  let #(status_root, mime_root, file_root) = server.route_request("/")
  assert status_root == 200
  assert mime_root == "text/html; charset=utf-8"
  assert file_root == "index.html"

  let #(status_mjs, mime_mjs, _) =
    server.route_request("/build/dev/javascript/starlight_pipeworks/starlight_pipeworks.mjs")
  assert status_mjs == 200
  assert mime_mjs == "text/javascript; charset=utf-8"

  let #(status_traversal, _, _) = server.route_request("/../secret.txt")
  assert status_traversal == 403
}

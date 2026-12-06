// Maze Box - a money tube that opens only when you find the way through a hidden maze.
//
// Single-file OpenSCAD source: the same file runs locally (build.py) and in the
// MakerWorld Parametric Model Maker (Customize). No includes, no libraries.
//
// How it works: the CORE carries the money and has a maze cut into its outside.
// The SLEEVE slides over it, one NUB inside the sleeve rides in the maze grooves.
// The sleeve comes off only when the nub finds the way from START (bottom row)
// to EXIT (top row, the cell farthest from START). The maze is a random spanning
// tree on a grid that wraps around the cylinder, so there is exactly one way out.
// The Seed picks the maze, everything else stays the same.
//
// Assembled coordinates: z up, core base at z = 0, START column at +X.
// Names in CAPS are the names in sketch.png, preview.html and README.md.

/* [Maze] */
// Easy = big cells, short way out and a marker on the sleeve that shows where the nub is. Custom = use CellPitch.
Difficulty = "Medium"; // [Easy, Medium, Hard, Custom]
// Maze number. Every seed gives a different maze with exactly one way out.
Seed = 2611; // [1:1:99999]
// Grid pitch of the maze in mm, only with Difficulty = Custom. Smaller = more cells = longer way out.
CellPitch = 5; // [5:0.5:8]
// Marker line on the outside of the sleeve above the nub. auto = only on Easy.
NubMarker = "auto"; // [auto, on, off]

/* [Size] */
// Money cavity length in mm. 85 fits every common banknote (EUR 500 is 82 mm tall).
CavityLength = 85; // [40:1:120]
// Money cavity diameter in mm. 20 holds 3 to 5 rolled banknotes.
CavityDiameter = 20; // [14:1:28]

/* [Tolerances] */
// Radial gap between the sleeve and the core.
SleeveClearance = 0.2; // [0.1:0.05:0.6]
// Gap around the nub in the maze grooves.
NubClearance = 0.25; // [0.15:0.05:0.6]

/* [Colors] */
CoreColor = "#2F5D8A"; // color
SleeveColor = "#E3A72F"; // color

/* [Hidden] */
// MakerWorld adds top-level geometry to every plate, so the default draws nothing at the top level.
Part = "none";          // none | assembly | core | sleeve | sleeve_print | dims
TestPiece = false;      // short core and sleeve with a 2-row maze for the fit test

// ---------- dimensions (mm) ----------
FLOOR = 2;                       // core floor under the cavity
CORE_WALL = 1.3;                 // core wall under the groove floor
GROOVE_D = 1.8;                  // maze groove depth
NUB_TIP_CLR = 0.15;              // nub tip to the groove floor (NubClearance is the gap at the sides)
GROOVE_W = 2.8;                  // maze groove width (at the groove floor)
SLEEVE_WALL = 2.0;               // sleeve wall under the flutes
FLUTE_D = 0.8;                   // depth of the zigzag flutes on the outside
FLUTES = 24;
TWIST = 50;                      // flute twist from the sleeve rim to its middle, degrees
FLANGE_H = 10;                   // BASE: grip ring at the bottom of the core
NUB_OFF = 3.5;                   // nub centre above the sleeve rim
TOP_GAP = 0.5;                   // core top to the sleeve inner top
TOP_T = 2;                       // sleeve top
CH_BED = 0.6;                    // chamfer of the edges on the print bed (elephant foot)
CH = 0.4;                        // chamfer of the other outer edges
FN = 128;

// Difficulty: [cell pitch, way out as a share of all cells: min, max]
LEVELS = [["Easy", 7, 0.30, 0.50], ["Medium", 6, 0.45, 0.60], ["Hard", 5, 0.55, 1.00]];
MAX_TRIES = 25;                  // seeds tried until the way out lands in the range

// ---------- derived ----------
DIFF = TestPiece ? "Custom" : Difficulty;
LEVEL = [for (l = LEVELS) if (l[0] == DIFF) l];
assert(DIFF == "Custom" || len(LEVEL) == 1, str("Difficulty must be Easy, Medium, Hard or Custom, got \"", Difficulty, "\""));
PITCH = DIFF == "Custom" ? CellPitch : LEVEL[0][1];
MARKER = NubMarker == "on" || (NubMarker == "auto" && DIFF == "Easy");
CAV_LEN = TestPiece ? 22 : CavityLength;
R_CAV = CavityDiameter / 2;
R_FLOOR = R_CAV + CORE_WALL;
R_CORE = R_FLOOR + GROOVE_D;
R_SIN = R_CORE + SleeveClearance;
R_OUT = R_SIN + SLEEVE_WALL + FLUTE_D;
R_TIP = R_FLOOR + NUB_TIP_CLR;
NUB_S = GROOVE_W - 2 * NubClearance;
CORE_TOP = FLOOR + CAV_LEN;
SLEEVE_IN_TOP = CORE_TOP + TOP_GAP;
SLEEVE_TOP = SLEEVE_IN_TOP + TOP_T;
Z0 = FLANGE_H + NUB_OFF;         // row 0 centre = nub centre with the box closed

COLS = floor(2 * PI * R_CORE / PITCH);
A = 360 / COLS;
ROWS = floor((CORE_TOP - 1 - GROOVE_D - GROOVE_W / 2 - Z0) / PITCH) + 1;
NC = ROWS * COLS;

function deg(mm, r) = mm / r * 180 / PI;
// All grooves are swept on one angular grid G, so overlapping groove floors share their vertices exactly.
NSUB = 10;
G = A / NSUB;
HW_N = max(1, round(deg(GROOVE_W / 2, R_FLOOR) / G));
HW_A = HW_N * G;

assert(ROWS >= (TestPiece ? 2 : 4), str("CavityLength too short for a maze, got ", ROWS, " rows"));
assert(PITCH - GROOVE_W - GROOVE_D >= 0.4, "CellPitch too small, the maze walls get too thin");
assert(NUB_S >= 1.6, "NubClearance too large, the nub gets too thin");

// ---------- maze: randomized depth-first search on a ROWS x COLS grid that wraps around ----------
function cell(r, c) = r * COLS + ((c % COLS) + COLS) % COLS;
function row(i) = floor(i / COLS);
function col(i) = i % COLS;
function nbrs(i) = let(r = row(i), c = col(i))
    concat([cell(r, c - 1), cell(r, c + 1)], r > 0 ? [cell(r - 1, c)] : [], r < ROWS - 1 ? [cell(r + 1, c)] : []);
function setv(v, i, x) = [for (j = [0:len(v) - 1]) j == i ? x : v[j]];
function popv(s) = len(s) <= 1 ? [] : [for (j = [0:len(s) - 2]) s[j]];

// tail-recursive, returns [edges, parent, dist]
function dfs(rnd, vis, stack, edges, parent, dist, k) =
    len(stack) == 0 ? [edges, parent, dist]
    : let(cur = stack[len(stack) - 1], nb = [for (n = nbrs(cur)) if (!vis[n]) n])
      len(nb) == 0 ? dfs(rnd, vis, popv(stack), edges, parent, dist, k)
      : let(n = nb[min(len(nb) - 1, floor(rnd[k] * len(nb)))])
        dfs(rnd, setv(vis, n, true), concat(stack, [n]), concat(edges, [[cur, n]]),
            setv(parent, n, cur), setv(dist, n, dist[cur] + 1), k + 1);

START = cell(0, 0);
TOP_CELLS = [for (c = [0:COLS - 1]) cell(ROWS - 1, c)];
function argmax(l, dist, i = 0, best = 0) = i >= len(l) ? best : argmax(l, dist, i + 1, dist[l[i]] > dist[l[best]] ? i : best);
function trace(parent, i, acc = []) = i == START ? concat([START], acc) : trace(parent, parent[i], concat([i], acc));

// One maze for one seed: [seed, edges, exit, solution]. EXIT = the top row cell farthest from START.
function maze(seed) =
    let(t = dfs(rands(0, 1, NC + 1, seed), setv([for (i = [0:NC - 1]) false], START, true), [START], [],
                [for (i = [0:NC - 1]) -1], [for (i = [0:NC - 1]) 0], 0),
        ex = TOP_CELLS[argmax(TOP_CELLS, t[2])])
    [seed, t[0], ex, trace(t[1], ex)];

// Difficulty: the first of Seed, Seed + 1, ... whose way out is within the level's share of the cells.
function steps_ok(m) = DIFF == "Custom" || (let(f = (len(m[3]) - 1) / NC) f >= LEVEL[0][2] && f <= LEVEL[0][3]);
function pick(k = 0) = let(m = maze(Seed + k)) steps_ok(m) || k >= MAX_TRIES - 1 ? m : pick(k + 1);

MAZE = pick();
SEED_USED = MAZE[0];
EDGES = MAZE[1];
EXIT = MAZE[2];
SOLUTION = MAZE[3];

assert(len(EDGES) == NC - 1, "maze is not a spanning tree");
assert(steps_ok(MAZE), str("no maze for ", DIFF, " in ", MAX_TRIES, " seeds from ", Seed, ", try another Seed"));

// machine-readable dimensions and the maze for build.py and test_maze.py
echo(str("MAZE_JSON{",
    "\"seed\":", SEED_USED, ",\"seed_asked\":", Seed, ",\"difficulty\":\"", DIFF, "\",\"marker\":", MARKER,
    ",\"rows\":", ROWS, ",\"cols\":", COLS, ",\"a\":", A, ",\"pitch\":", PITCH,
    ",\"z0\":", Z0, ",\"start\":", START, ",\"exit\":", EXIT,
    ",\"edges\":", EDGES, ",\"solution\":", SOLUTION,
    ",\"r_cav\":", R_CAV, ",\"r_floor\":", R_FLOOR, ",\"r_core\":", R_CORE, ",\"r_sin\":", R_SIN,
    ",\"r_out\":", R_OUT, ",\"r_tip\":", R_TIP, ",\"nub_s\":", NUB_S,
    ",\"groove_w\":", GROOVE_W, ",\"groove_d\":", GROOVE_D, ",\"hw_a\":", HW_A,
    ",\"floor\":", FLOOR, ",\"flange_h\":", FLANGE_H, ",\"core_top\":", CORE_TOP,
    ",\"sleeve_in_top\":", SLEEVE_IN_TOP, ",\"sleeve_top\":", SLEEVE_TOP, ",\"nub_off\":", NUB_OFF,
    ",\"sleeve_clr\":", SleeveClearance, ",\"nub_clr\":", NubClearance,
    "}"));

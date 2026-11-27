// Connect 4: rules, a small alpha-beta engine, and a client that runs the
// engine in a web worker.
//
// This one module is both imported by the page (for the rules) and started as
// a module worker (for the search) via its own import.meta.url, so there's a
// single copy of the logic and nothing extra to build or serve.

export const COLUMNS = 7
export const ROWS = 6
const SIZE = COLUMNS * ROWS
const CENTER_FIRST = [3, 2, 4, 1, 5, 0, 6]

// Cells are numbered row * COLUMNS + column, with row 0 at the bottom.
// WINDOWS holds every line of four cells (69 of them, flattened);
// CELL_WINDOWS[cell] lists the offsets of the windows through that cell.
const WINDOWS = []
const CELL_WINDOWS = Array.from({ length: SIZE }, () => [])

for (let row = 0; row < ROWS; row++) {
  for (let col = 0; col < COLUMNS; col++) {
    for (const [dRow, dCol] of [[0, 1], [1, 0], [1, 1], [1, -1]]) {
      const endRow = row + 3 * dRow
      const endCol = col + 3 * dCol
      if (endRow >= ROWS || endCol < 0 || endCol >= COLUMNS) continue

      const offset = WINDOWS.length
      for (let i = 0; i < 4; i++) {
        const cell = (row + i * dRow) * COLUMNS + col + i * dCol
        WINDOWS.push(cell)
        CELL_WINDOWS[cell].push(offset)
      }
    }
  }
}

// Zobrist keys: one 32-bit hash to index the transposition table and a second
// to verify entries. Seeded so every run (page and worker) agrees.
const ZOBRIST = (() => {
  let seed = 0x9e3779b9
  const next = () => {
    seed ^= seed << 13
    seed ^= seed >>> 17
    seed ^= seed << 5
    return seed | 0
  }
  return Array.from({ length: 4 }, () => Int32Array.from({ length: SIZE }, next))
})()

// Board ----------------------------------------------------------------------

// Players are 1 (moves first) and 2.
export class Board {
  cells = new Int8Array(SIZE)
  heights = new Int8Array(COLUMNS)
  moves = []
  hash = 0
  lock = 0

  // Replays a list of columns, rejecting anything that isn't a legal game.
  static from(moves) {
    if (!Array.isArray(moves) || moves.length > SIZE) throw new TypeError("Invalid moves")
    const board = new Board()
    for (const col of moves) {
      if (!board.canPlay(col) || board.winner) throw new TypeError("Invalid moves")
      board.play(col)
    }
    return board
  }

  get turn() {
    return (this.moves.length & 1) + 1
  }

  get full() {
    return this.moves.length === SIZE
  }

  get lastCell() {
    const col = this.moves.at(-1)
    return col === undefined ? null : (this.heights[col] - 1) * COLUMNS + col
  }

  // The player who completed four in a row with the last move, if any.
  get winner() {
    const cell = this.lastCell
    return cell !== null && this.winningLine(cell) ? this.cells[cell] : 0
  }

  canPlay(col) {
    return Number.isInteger(col) && col >= 0 && col < COLUMNS && this.heights[col] < ROWS
  }

  // Drops the current player's disc; returns the cell it lands in.
  play(col) {
    const player = this.turn
    const cell = this.heights[col]++ * COLUMNS + col
    this.cells[cell] = player
    this.moves.push(col)
    this.hash ^= ZOBRIST[player - 1][cell]
    this.lock ^= ZOBRIST[player + 1][cell]
    return cell
  }

  undo() {
    const col = this.moves.pop()
    const cell = --this.heights[col] * COLUMNS + col
    const player = this.cells[cell]
    this.hash ^= ZOBRIST[player - 1][cell]
    this.lock ^= ZOBRIST[player + 1][cell]
    this.cells[cell] = 0
    return col
  }

  // The four cells through `cell` owned by its player, or null.
  winningLine(cell) {
    const player = this.cells[cell]
    if (!player) return null
    for (const w of CELL_WINDOWS[cell]) {
      const line = WINDOWS.slice(w, w + 4)
      if (line.every((c) => this.cells[c] === player)) return line
    }
    return null
  }

  // Would dropping in `col` win immediately for the player to move?
  isWinningMove(col) {
    const cell = this.heights[col] * COLUMNS + col
    const player = this.turn
    const cells = this.cells
    for (const w of CELL_WINDOWS[cell]) {
      let count = 0
      for (let i = w; i < w + 4; i++) if (cells[WINDOWS[i]] === player) count++
      if (count === 3) return true
    }
    return false
  }
}

// Search ---------------------------------------------------------------------

export const LEVELS = {
  1: { depth: 1, noise: 40 },
  2: { depth: 2, noise: 14 },
  3: { depth: 4, noise: 4 },
  4: { depth: 8, timeLimit: 400 },
  5: { depth: SIZE, timeLimit: 900 }
}

const WIN = 10_000
const WEIGHTS = [0, 1, 4, 16]
const TIMEOUT = Symbol("timeout")
const TT_BITS = 18
const TT_MASK = (1 << TT_BITS) - 1
const EXACT = 0, LOWER = 1, UPPER = 2

let table = null // Allocated on first search (~2.3 MB), then reused.

function transpositionTable() {
  const size = 1 << TT_BITS
  table ??= {
    lock: new Int32Array(size),
    score: new Int16Array(size),
    depth: new Int8Array(size).fill(-1),
    flag: new Int8Array(size),
    move: new Int8Array(size).fill(-1)
  }
  return table
}

const threats = new Int8Array(SIZE) // Scratch: bit 1/2 = player 1/2 threatens this cell.

// Static evaluation for the player to move: open lines of 1–3 discs, the
// empty cells that would complete a four ("threats"), and a small bonus for
// the centre column. Threats are worth more on the rows their owner can
// eventually claim when the board fills up — odd rows (1st, 3rd, 5th) for the
// first player, even rows for the second — which is what decides most
// endgames between players who always block.
function evaluate(board) {
  const me = board.turn
  const them = 3 - me
  const cells = board.cells
  let score = 0
  threats.fill(0)

  for (let w = 0; w < WINDOWS.length; w += 4) {
    let mine = 0
    let theirs = 0
    let gap = -1
    for (let i = w; i < w + 4; i++) {
      const v = cells[WINDOWS[i]]
      if (v === me) mine++
      else if (v) theirs++
      else gap = WINDOWS[i]
    }
    if (!theirs) {
      score += WEIGHTS[mine]
      if (mine === 3) threats[gap] |= me
    } else if (!mine) {
      score -= WEIGHTS[theirs]
      if (theirs === 3) threats[gap] |= them
    }
  }
  for (let cell = 0; cell < SIZE; cell++) {
    const mark = threats[cell]
    if (!mark) continue
    const oddRow = ((cell / COLUMNS) | 0) % 2 === 0 // Row index 0 is the 1st row.
    for (const player of [1, 2]) {
      if (!(mark & player)) continue
      const value = (player === 1) === oddRow ? 40 : 12
      score += player === me ? value : -value
    }
  }
  for (let row = 0; row < ROWS; row++) {
    const v = cells[row * COLUMNS + 3]
    if (v) score += v === me ? 3 : -3
  }
  return score
}

class Search {
  nodes = 0

  constructor(board, deadline) {
    this.board = board
    this.deadline = deadline
    this.tt = transpositionTable()
  }

  // Negamax with alpha-beta and a transposition table. Wins score
  // WIN - plies, so quicker wins (and slower losses) are preferred.
  negamax(depth, alpha, beta, ply) {
    if ((++this.nodes & 2047) === 0 && performance.now() > this.deadline) throw TIMEOUT

    const board = this.board
    if (board.full) return 0
    for (const col of CENTER_FIRST) {
      if (board.canPlay(col) && board.isWinningMove(col)) return WIN - ply - 1
    }
    if (depth === 0) return evaluate(board)

    const tt = this.tt
    const slot = board.hash & TT_MASK
    let ttMove = -1
    if (tt.lock[slot] === board.lock) {
      ttMove = tt.move[slot]
      // Exact depth only: reusing a deeper result mixes evaluations from odd
      // and even horizons, which this side-to-move evaluation doesn't tolerate.
      if (tt.depth[slot] === depth) {
        const score = tt.score[slot]
        const flag = tt.flag[slot]
        if (flag === EXACT || (flag === LOWER && score >= beta) || (flag === UPPER && score <= alpha)) return score
      }
    }

    const alphaStart = alpha
    let best = -Infinity
    let bestMove = -1
    for (let i = -1; i < COLUMNS; i++) {
      const col = i < 0 ? ttMove : CENTER_FIRST[i]
      if (col < 0 || (i >= 0 && col === ttMove) || !board.canPlay(col)) continue

      board.play(col)
      const score = -this.negamax(depth - 1, -beta, -alpha, ply + 1)
      board.undo()

      if (score > best) {
        best = score
        bestMove = col
      }
      if (score > alpha) alpha = score
      if (alpha >= beta) break
    }

    // Win/loss scores depend on the ply they were found at, so only the move
    // is kept for those; everything else can be reused as a bound.
    tt.lock[slot] = board.lock
    tt.move[slot] = bestMove
    if (Math.abs(best) < WIN - SIZE) {
      tt.score[slot] = best
      tt.depth[slot] = depth
      tt.flag[slot] = best <= alphaStart ? UPPER : best >= beta ? LOWER : EXACT
    } else {
      tt.depth[slot] = -1
    }
    return best
  }

  scoreMove(col, depth) {
    this.board.play(col)
    const score = -this.negamax(depth - 1, -WIN - 1, WIN + 1, 1)
    this.board.undo()
    return score
  }
}

// Picks a column for the player to move. Lower levels search shallowly and add
// noise to their choice; higher levels deepen until their time runs out.
export function bestMove(board, { depth, noise = 0, timeLimit = Infinity }) {
  board = Board.from(board.moves) // Work on a copy: a timed-out search leaves discs behind.
  const legal = CENTER_FIRST.filter((col) => board.canPlay(col))
  if (legal.length === 0) throw new Error("No legal moves")

  const winning = legal.find((col) => board.isWinningMove(col))
  if (winning !== undefined) return winning

  const search = new Search(board, performance.now() + timeLimit)

  if (noise > 0) {
    let choice = legal[0]
    let top = -Infinity
    for (const col of legal) {
      const score = search.scoreMove(col, depth) + Math.random() * noise
      if (score > top) [top, choice] = [score, col]
    }
    return choice
  }

  let choice = legal[0]
  for (let d = 1; d <= depth; d++) {
    try {
      let alpha = -WIN - 1
      let best = legal[0]
      for (const col of [choice, ...legal.filter((c) => c !== choice)]) {
        board.play(col)
        const score = -search.negamax(d - 1, -WIN - 1, -alpha, 1)
        board.undo()
        if (score > alpha) [alpha, best] = [score, col]
      }
      choice = best
      if (Math.abs(alpha) >= WIN - SIZE) break // Forced result found.
    } catch (error) {
      if (error !== TIMEOUT) throw error
      break // Keep the move from the last completed depth.
    }
  }
  return choice
}

// Worker ---------------------------------------------------------------------

const isWorker = typeof WorkerGlobalScope !== "undefined" && self instanceof WorkerGlobalScope

if (isWorker) {
  self.onmessage = ({ data }) => {
    const { id, moves, level } = data ?? {}
    try {
      self.postMessage({ id, column: bestMove(Board.from(moves), LEVELS[level] ?? LEVELS[3]) })
    } catch (error) {
      self.postMessage({ id, error: String(error?.message ?? error) })
    }
  }
}

// Page-side client. Searches run in a module worker started from this file;
// if workers are unavailable it falls back to searching on the page.
export class Engine {
  #worker = null
  #workerFailed = false
  #pending = new Map()
  #nextId = 0

  bestMove(moves, level) {
    return new Promise((resolve, reject) => {
      const id = ++this.#nextId
      const request = { moves: [...moves], level, resolve, reject }
      this.#pending.set(id, request)

      if (this.#workerFailed) return this.#searchOnPage(id)
      try {
        this.#worker ??= this.#spawn()
        this.#worker.postMessage({ id, moves: request.moves, level })
      } catch {
        this.#workerFailed = true
        this.#searchOnPage(id)
      }
    })
  }

  // Abandons pending searches (the worker finishes and its answer is dropped).
  stop() {
    for (const request of this.#pending.values()) request.reject(abortError())
    this.#pending.clear()
  }

  terminate() {
    this.stop()
    this.#worker?.terminate()
    this.#worker = null
  }

  #spawn() {
    const worker = new Worker(import.meta.url, { type: "module" })
    worker.onmessage = ({ data }) => {
      const request = this.#pending.get(data?.id)
      if (!request) return
      this.#pending.delete(data.id)
      data.error ? request.reject(new Error(data.error)) : request.resolve(data.column)
    }
    worker.onerror = (event) => {
      event.preventDefault()
      worker.terminate()
      this.#worker = null
      this.#workerFailed = true
      for (const id of [...this.#pending.keys()]) this.#searchOnPage(id)
    }
    return worker
  }

  #searchOnPage(id) {
    const request = this.#pending.get(id)
    if (!request) return
    this.#pending.delete(id)
    try {
      request.resolve(bestMove(Board.from(request.moves), LEVELS[request.level] ?? LEVELS[3]))
    } catch (error) {
      request.reject(error)
    }
  }
}

function abortError() {
  return new DOMException("Search abandoned", "AbortError")
}

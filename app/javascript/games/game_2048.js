// 2048: the game (with tile identities, for animating) and an expectimax
// player.
//
// The page imports this module for Game; games/worker_client.js also starts
// it as a module worker to run handle() off the main thread. Workers can't use
// the import map, so this module must not import anything.
//
// Cells are numbered row * 4 + column from the top left. Tiles store their
// exponent: 1 is a 2, 11 is a 2048. Directions: 0 up, 1 down, 2 left, 3 right.

const SIZE = 4
const CELLS = SIZE * SIZE
const VECTORS = [[-1, 0], [1, 0], [0, -1], [0, 1]]

// Game -------------------------------------------------------------------------

export class Game {
  cells = new Array(CELLS).fill(null)
  score = 0
  moves = 0
  over = false
  removed = [] // Tiles merged away by the last move: { id, cell } where they slid to.
  #nextId = 1

  constructor(random = Math.random) {
    this.random = random
    this.spawn()
    this.spawn()
  }

  get tiles() {
    return this.cells.filter(Boolean)
  }

  get topTile() {
    return this.tiles.reduce((top, tile) => Math.max(top, 2 ** tile.value), 0)
  }

  exponents() {
    return this.cells.map((tile) => tile?.value ?? 0)
  }

  // Slides and merges; spawns a tile if anything moved. Returns whether it moved.
  move(direction) {
    const [dRow, dCol] = VECTORS[direction]
    const rows = dRow === 1 ? [3, 2, 1, 0] : [0, 1, 2, 3]
    const cols = dCol === 1 ? [3, 2, 1, 0] : [0, 1, 2, 3]
    const merged = new Set()
    let moved = false

    this.removed = []
    for (const tile of this.tiles) {
      tile.isNew = false
      tile.merged = false
    }

    for (const row of rows) {
      for (const col of cols) {
        const tile = this.cells[row * SIZE + col]
        if (!tile) continue

        // Slide as far as possible, then look at what's in the way.
        let r = row
        let c = col
        while (inBounds(r + dRow, c + dCol) && !this.cells[(r + dRow) * SIZE + c + dCol]) {
          r += dRow
          c += dCol
        }
        const nextCell = (r + dRow) * SIZE + c + dCol
        const next = inBounds(r + dRow, c + dCol) ? this.cells[nextCell] : null

        this.cells[tile.cell] = null
        if (next && next.value === tile.value && !merged.has(next)) {
          const result = { id: this.#nextId++, value: tile.value + 1, cell: nextCell, merged: true }
          this.cells[nextCell] = result
          merged.add(result)
          this.removed.push({ id: tile.id, cell: nextCell }, { id: next.id, cell: nextCell })
          this.score += 2 ** result.value
          moved = true
        } else {
          const cell = r * SIZE + c
          if (cell !== tile.cell) moved = true
          tile.cell = cell
          this.cells[cell] = tile
        }
      }
    }

    if (moved) {
      this.moves++
      this.spawn()
      this.over = !this.canMove()
    }
    return moved
  }

  canMove() {
    for (let cell = 0; cell < CELLS; cell++) {
      const tile = this.cells[cell]
      if (!tile) return true
      const right = cell % SIZE < SIZE - 1 ? this.cells[cell + 1] : null
      const below = cell + SIZE < CELLS ? this.cells[cell + SIZE] : null
      if (right?.value === tile.value || below?.value === tile.value) return true
    }
    return false
  }

  spawn() {
    const empty = []
    for (let cell = 0; cell < CELLS; cell++) if (!this.cells[cell]) empty.push(cell)
    if (!empty.length) return

    const cell = empty[Math.floor(this.random() * empty.length)]
    this.cells[cell] = { id: this.#nextId++, value: this.random() < 0.9 ? 1 : 2, cell, isNew: true }
  }
}

function inBounds(row, col) {
  return row >= 0 && row < SIZE && col >= 0 && col < SIZE
}

// Expectimax player --------------------------------------------------------------
//
// The board is packed into two 32-bit ints, `hi` (rows 0–1) and `lo` (rows
// 2–3); each row is 16 bits, one 4-bit exponent per cell with column 0 in the
// lowest bits. Moves and the heuristic are table lookups per row (or per
// column, gathered into a row), built once on first use (~1 MB).
//
// The search averages over every tile that could spawn (a 2 with probability
// 0.9, a 4 with 0.1) and maximises over the player's moves, skipping branches
// too unlikely to matter. The heuristic rewards empty cells, mergeable
// neighbours and rows/columns that rise or fall steadily.

let ROW_LEFT, ROW_RIGHT, ROW_SCORE

function buildTables() {
  ROW_LEFT = new Uint16Array(65536)
  ROW_RIGHT = new Uint16Array(65536)
  ROW_SCORE = new Float64Array(65536)
  const line = [0, 0, 0, 0]

  for (let row = 0; row < 65536; row++) {
    for (let i = 0; i < 4; i++) line[i] = (row >> (4 * i)) & 15
    ROW_SCORE[row] = scoreLine(line)
    ROW_LEFT[row] = packLine(slideLeft(line))
  }
  for (let row = 0; row < 65536; row++) ROW_RIGHT[reverseRow(row)] = reverseRow(ROW_LEFT[row])
}

function slideLeft(line) {
  const tiles = line.filter(Boolean)
  const out = []
  for (let i = 0; i < tiles.length; i++) {
    if (tiles[i] === tiles[i + 1] && tiles[i] < 15) {
      out.push(tiles[i] + 1)
      i++
    } else {
      out.push(tiles[i])
    }
  }
  while (out.length < 4) out.push(0)
  return out
}

function packLine(line) {
  return line[0] | (line[1] << 4) | (line[2] << 8) | (line[3] << 12)
}

function reverseRow(row) {
  return ((row & 0xf) << 12) | ((row & 0xf0) << 4) | ((row >> 4) & 0xf0) | (row >> 12)
}

// Weights from Robert Xiao's well-known 2048 AI.
function scoreLine(line) {
  let sum = 0
  let empty = 0
  let merges = 0
  let previous = 0
  let counter = 0
  for (const rank of line) {
    sum += rank ** 3.5
    if (rank === 0) {
      empty++
    } else {
      if (previous === rank) counter++
      else if (counter > 0) {
        merges += 1 + counter
        counter = 0
      }
      previous = rank
    }
  }
  if (counter > 0) merges += 1 + counter

  let monoLeft = 0
  let monoRight = 0
  for (let i = 1; i < 4; i++) {
    if (line[i - 1] > line[i]) monoLeft += line[i - 1] ** 4 - line[i] ** 4
    else monoRight += line[i] ** 4 - line[i - 1] ** 4
  }
  return 200000 + 270 * empty + 700 * merges - 47 * Math.min(monoLeft, monoRight) - 11 * sum
}


function columnOf(hi, lo, c) {
  const shift = 4 * c
  return ((hi >>> (16 + shift)) & 0xf) | (((hi >>> shift) & 0xf) << 4) |
    (((lo >>> (16 + shift)) & 0xf) << 8) | (((lo >>> shift) & 0xf) << 12)
}

// Results of executeMove(); read immediately, before recursing.
let movedHi = 0
let movedLo = 0

function executeMove(direction, hi, lo) {
  if (direction >= 2) {
    const table = direction === 2 ? ROW_LEFT : ROW_RIGHT
    movedHi = (table[hi >>> 16] << 16) | table[hi & 0xffff]
    movedLo = (table[lo >>> 16] << 16) | table[lo & 0xffff]
    return
  }
  const table = direction === 0 ? ROW_LEFT : ROW_RIGHT // A column read top-down is a row.
  let h = 0
  let l = 0
  for (let c = 0; c < 4; c++) {
    const col = table[columnOf(hi, lo, c)]
    const shift = 4 * c
    h |= ((col & 0xf) << (16 + shift)) | (((col >> 4) & 0xf) << shift)
    l |= (((col >> 8) & 0xf) << (16 + shift)) | (((col >> 12) & 0xf) << shift)
  }
  movedHi = h
  movedLo = l
}

function heuristic(hi, lo) {
  return ROW_SCORE[hi >>> 16] + ROW_SCORE[hi & 0xffff] + ROW_SCORE[lo >>> 16] + ROW_SCORE[lo & 0xffff] +
    ROW_SCORE[columnOf(hi, lo, 0)] + ROW_SCORE[columnOf(hi, lo, 1)] +
    ROW_SCORE[columnOf(hi, lo, 2)] + ROW_SCORE[columnOf(hi, lo, 3)]
}

function nibble(hi, lo, cell) {
  const word = cell < 8 ? hi : lo
  return (word >>> (cell % 8 < 4 ? 16 + 4 * (cell % 4) : 4 * (cell % 4))) & 0xf
}

function withTile(hi, lo, cell, value) {
  const shift = cell % 8 < 4 ? 16 + 4 * (cell % 4) : 4 * (cell % 4)
  return cell < 8 ? [hi | (value << shift), lo] : [hi, lo | (value << shift)]
}

// Transposition table for chance nodes, reset (by generation) every move.
const TT_BITS = 17
const TT_SIZE = 1 << TT_BITS
const PROBABILITY_CUTOFF = 0.0001
let tt = null
let generation = 0
let depthLimit = 0

function ttIndex(hi, lo) {
  return (Math.imul(hi ^ Math.imul(lo, 0x85ebca6b), 0x9e3779b1) >>> (32 - TT_BITS))
}

function chanceNode(hi, lo, probability, depth) {
  if (probability < PROBABILITY_CUTOFF || depth >= depthLimit) return heuristic(hi, lo)

  const slot = ttIndex(hi, lo)
  if (tt.generation[slot] === generation && tt.hi[slot] === hi && tt.lo[slot] === lo && tt.depth[slot] <= depth) {
    return tt.score[slot]
  }

  let empty = 0
  for (let cell = 0; cell < CELLS; cell++) if (!nibble(hi, lo, cell)) empty++
  probability /= empty

  let total = 0
  for (let cell = 0; cell < CELLS; cell++) {
    if (nibble(hi, lo, cell)) continue
    const [h2, l2] = withTile(hi, lo, cell, 1)
    const [h4, l4] = withTile(hi, lo, cell, 2)
    total += moveNode(h2, l2, probability * 0.9, depth) * 0.9
    total += moveNode(h4, l4, probability * 0.1, depth) * 0.1
  }
  const score = total / empty

  tt.generation[slot] = generation
  tt.hi[slot] = hi
  tt.lo[slot] = lo
  tt.depth[slot] = depth
  tt.score[slot] = score
  return score
}

function moveNode(hi, lo, probability, depth) {
  let best = 0
  for (let direction = 0; direction < 4; direction++) {
    executeMove(direction, hi, lo)
    const h = movedHi
    const l = movedLo
    if (h !== hi || l !== lo) best = Math.max(best, chanceNode(h, l, probability, depth + 1))
  }
  return best
}

// Best direction for a board of 16 exponents, or -1 if no move is possible.
export function bestMove(exponents) {
  if (!ROW_LEFT) buildTables()
  tt ??= {
    generation: new Int32Array(TT_SIZE),
    hi: new Int32Array(TT_SIZE),
    lo: new Int32Array(TT_SIZE),
    depth: new Int8Array(TT_SIZE),
    score: new Float64Array(TT_SIZE)
  }
  generation++

  let hi = 0
  let lo = 0
  const distinct = new Set()
  exponents.forEach((value, cell) => {
    if (value) distinct.add(value)
    ;[hi, lo] = withTile(hi, lo, cell, value)
  })
  // Look further ahead as the board fills with different tiles, as the
  // original does, but cap it so a move stays quick in JavaScript.
  depthLimit = Math.min(4, Math.max(2, distinct.size - 3))

  let best = -1
  let bestScore = -Infinity
  for (let direction = 0; direction < 4; direction++) {
    executeMove(direction, hi, lo)
    if (movedHi === hi && movedLo === lo) continue
    const score = chanceNode(movedHi, movedLo, 1, 0)
    if (score > bestScore) {
      bestScore = score
      best = direction
    }
  }
  return best
}

// Worker -------------------------------------------------------------------------

// { board: [16 exponents] } → direction (0–3) or -1.
export function handle({ board } = {}) {
  if (!Array.isArray(board) || board.length !== CELLS || !board.every((v) => Number.isInteger(v) && v >= 0)) {
    throw new TypeError("Invalid board")
  }
  return bestMove(board.map((v) => Math.min(v, 15)))
}

if (typeof WorkerGlobalScope !== "undefined" && self instanceof WorkerGlobalScope) {
  self.onmessage = ({ data }) => {
    try {
      self.postMessage({ id: data?.id, result: handle(data?.payload) })
    } catch (error) {
      self.postMessage({ id: data?.id, error: String(error?.message ?? error) })
    }
  }
}

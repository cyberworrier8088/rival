import { Controller } from "@hotwired/stimulus"
import { Chess } from "chess.js"
import Engine from "chess/engine"

// Human vs. Stockfish. chess.js owns the rules and game state; the engine is
// a web worker fetched lazily the first time it's needed (or when the player
// first picks up a piece). The board markup is rendered by the server and
// this controller only patches what changes.

const FILES = "abcdefgh"
const COLORS = { w: "white", b: "black" }
const NAMES = { p: "pawn", n: "knight", b: "bishop", r: "rook", q: "queen", k: "king" }

// Difficulty 1–5 → Stockfish search limits.
const LEVELS = {
  1: { skill: 0, depth: 1, movetime: 100 },
  2: { skill: 4, depth: 2, movetime: 200 },
  3: { skill: 8, depth: 5, movetime: 400 },
  4: { skill: 14, depth: 9, movetime: 700 },
  5: { skill: 20, depth: 14, movetime: 1200 }
}

const MOVE_MS = 220
const MIN_REPLY_MS = 450 // Instant replies feel jarring; let the player's move land first.
const DRAG_THRESHOLD = 4
const EASING = "cubic-bezier(0.22, 1, 0.36, 1)"

const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms))

export default class extends Controller {
  static targets = ["board", "ghost", "promotion", "status", "statusText", "retry", "undo", "announcer"]
  static values = { engineUrl: String, level: { type: Number, default: 3 } }

  connect() {
    this.game = new Chess()
    this.player = "w"
    this.orientation = "w"
    this.selected = null
    this.moveTargets = new Map()
    this.lastMove = null
    this.focusSquare = "e2"
    this.thinking = false
    this.engineError = false
    this.promoting = false
    this.drag = null
    this.searchId = 0
    this.motion = window.matchMedia("(prefers-reduced-motion: reduce)")
    // Server order: a8 → h1.
    this.squareList = [...this.boardTarget.querySelectorAll("[data-square]")]
    this.squares = new Map(this.squareList.map((el) => [el.dataset.square, el]))

    this.positionChanged()
  }

  disconnect() {
    this.searchId++
    this.resolvePromotion?.(null)
    this.engine?.terminate()
    this.engine = null
  }

  // Actions ------------------------------------------------------------------

  newGame() {
    this.cancelSearch()
    this.closePromotion()
    this.engine?.newGame()
    this.game.reset()
    this.lastMove = null
    this.deselect()
    this.positionChanged()
    this.announce("New game.")
    this.maybeEngineMove()
  }

  undo() {
    if (!this.canUndo) return
    this.cancelSearch()
    this.closePromotion()
    // Take back to the player's most recent turn (one or two plies).
    do {
      this.game.undo()
    } while (this.game.turn() !== this.player && this.game.history().length > 0)
    this.lastMove = this.game.history({ verbose: true }).at(-1) ?? null
    this.deselect()
    this.positionChanged()
    this.announce("Move taken back.")
    this.maybeEngineMove()
  }

  swapSides() {
    this.cancelSearch()
    this.closePromotion()
    this.player = this.player === "w" ? "b" : "w"
    this.focusSquare = this.player === "w" ? "e2" : "e7"
    this.deselect()
    this.orient()
    this.positionChanged()
    this.announce(`You are now playing ${COLORS[this.player]}.`)
    this.maybeEngineMove()
  }

  setLevel({ target }) {
    const level = Number(target.value)
    if (LEVELS[level]) this.levelValue = level
  }

  retry() {
    this.engineError = false
    this.maybeEngineMove()
  }

  promote({ params: { piece } }) {
    this.resolvePromotion?.(piece || null)
  }

  promotionKeydown(event) {
    if (event.key === "Escape") this.resolvePromotion?.(null)
  }

  // Keyboard & assistive tech: Enter/Space on a square fires a click with
  // detail 0. Mouse/touch/pen are handled by the pointer events below.
  activate(event) {
    if (event.detail !== 0) return
    const square = this.squareFromEvent(event)
    if (!square || !this.canMove) return

    this.focusSquare = square
    if (this.selected && this.moveTargets.has(square)) {
      this.tryMove(this.selected, square, { animate: true })
    } else {
      this.isOwnPiece(square) && this.selected !== square ? this.select(square) : this.deselect()
      this.render()
    }
  }

  navigate(event) {
    const square = this.squareFromEvent(event)
    if (!square) return

    if (event.key === "Escape" && this.selected) {
      this.deselect()
      this.render()
      return
    }

    const step = { ArrowUp: [0, -1], ArrowDown: [0, 1], ArrowLeft: [-1, 0], ArrowRight: [1, 0] }[event.key]
    if (!step) return

    event.preventDefault()
    const { col, row } = this.visual(square)
    const next = this.squareAt(clamp(col + step[0]), clamp(row + step[1]))
    this.focusSquare = next
    this.render()
    this.squares.get(next).focus()
  }

  // Pointer input: click-to-move and drag-and-drop ---------------------------

  pointerDown(event) {
    if (event.button !== 0 || !event.isPrimary || this.drag) return
    const square = this.squareFromEvent(event)
    if (!square || !this.canMove) return

    this.focusSquare = square
    if (this.selected && this.moveTargets.has(square)) {
      this.tryMove(this.selected, square, { animate: true })
      return
    }
    if (!this.isOwnPiece(square)) {
      this.deselect()
      this.render()
      return
    }

    const reselect = this.selected === square
    this.select(square)
    this.render()
    this.drag = { square, reselect, active: false, pointerId: event.pointerId, x: event.clientX, y: event.clientY }
    this.boardTarget.setPointerCapture(event.pointerId)
  }

  pointerMove(event) {
    const drag = this.drag
    if (!drag || event.pointerId !== drag.pointerId) return

    if (!drag.active) {
      if (Math.hypot(event.clientX - drag.x, event.clientY - drag.y) < DRAG_THRESHOLD) return
      drag.active = true
      drag.rect = this.boardTarget.getBoundingClientRect()
      this.ghostTarget.dataset.piece = this.pieceElement(drag.square).dataset.piece
      this.ghostTarget.hidden = false
      this.squares.get(drag.square).toggleAttribute("data-dragging", true)
    }

    const x = event.clientX - drag.rect.left
    const y = event.clientY - drag.rect.top
    this.ghostTarget.style.transform = `translate(${x}px, ${y}px) translate(-50%, -50%)`
  }

  pointerUp(event) {
    const drag = this.drag
    if (!drag || event.pointerId !== drag.pointerId) return
    this.drag = null

    if (drag.active) {
      this.endDrag(drag)
      const target = this.squareAtPoint(event.clientX, event.clientY)
      if (target && this.moveTargets.has(target)) {
        this.tryMove(drag.square, target, { animate: false })
        return
      }
    } else if (drag.reselect) {
      this.deselect()
    }
    this.render()
  }

  pointerCancel(event) {
    const drag = this.drag
    if (!drag || event.pointerId !== drag.pointerId) return
    this.drag = null
    if (drag.active) this.endDrag(drag)
  }

  endDrag(drag) {
    this.ghostTarget.hidden = true
    this.ghostTarget.style.transform = ""
    this.squares.get(drag.square).toggleAttribute("data-dragging", false)
  }

  // Moves --------------------------------------------------------------------

  select(square) {
    this.selected = square
    this.moveTargets = new Map(
      this.game.moves({ square, verbose: true }).map((move) => [move.to, { capture: Boolean(move.captured), promotion: Boolean(move.promotion) }])
    )
    this.warmEngine()
  }

  deselect() {
    this.selected = null
    this.moveTargets = new Map()
  }

  async tryMove(from, to, { animate }) {
    const target = this.moveTargets.get(to)
    if (!target) return

    let promotion
    if (target.promotion) {
      const fen = this.game.fen()
      promotion = await this.choosePromotion()
      if (!promotion || fen !== this.game.fen()) {
        this.render()
        return
      }
    }
    this.applyMove({ from, to, promotion }, { animate, by: "You" })
  }

  applyMove(move, { animate, by }) {
    let result
    try {
      result = this.game.move(move)
    } catch {
      return false
    }

    this.lastMove = result
    this.deselect()
    this.positionChanged()
    if (animate) this.animate(result)
    this.announce(`${by} played ${result.san}.${this.outcome ? ` ${this.outcome}` : ""}`)
    this.maybeEngineMove()
    return true
  }

  maybeEngineMove() {
    if (!this.outcome && !this.engineError && this.game.turn() !== this.player) this.engineMove()
  }

  async engineMove() {
    const id = ++this.searchId
    this.thinking = true
    this.render()

    try {
      this.engine ??= new Engine(this.engineUrlValue)
      const level = LEVELS[this.levelValue] ?? LEVELS[3]
      const [uci] = await Promise.all([this.engine.bestMove(this.game.fen(), level), wait(MIN_REPLY_MS)])
      if (id !== this.searchId) return

      this.thinking = false
      const move = { from: uci.slice(0, 2), to: uci.slice(2, 4), promotion: uci[4] }
      if (!this.applyMove(move, { animate: true, by: "Stockfish" })) throw new Error(`Illegal engine move: ${uci}`)
    } catch (error) {
      if (id !== this.searchId) return
      console.error(error)
      this.thinking = false
      this.engineError = true
      this.render()
    }
  }

  cancelSearch() {
    this.searchId++
    this.engine?.stop()
    this.thinking = false
    this.engineError = false
  }

  warmEngine() {
    this.engine ??= new Engine(this.engineUrlValue)
    this.engine.load().catch(() => {}) // Failures surface (and retry) on the real search.
  }

  choosePromotion() {
    this.promoting = true
    for (const piece of this.promotionTarget.querySelectorAll("[data-kind]")) {
      piece.dataset.piece = this.player + piece.dataset.kind
    }
    this.promotionTarget.hidden = false
    this.promotionTarget.querySelector("button").focus()

    return new Promise((resolve) => {
      this.resolvePromotion = (piece) => {
        this.resolvePromotion = null
        this.promoting = false
        this.promotionTarget.hidden = true
        resolve(piece)
      }
    })
  }

  closePromotion() {
    this.resolvePromotion?.(null)
  }

  // State --------------------------------------------------------------------

  get canMove() {
    return !this.thinking && !this.promoting && !this.outcome && this.game.turn() === this.player
  }

  get canUndo() {
    return !this.promoting && this.game.history({ verbose: true }).some((move) => move.color === this.player)
  }

  isOwnPiece(square) {
    return this.game.get(square)?.color === this.player
  }

  positionChanged() {
    this.outcome = this.computeOutcome()
    this.render()
  }

  computeOutcome() {
    const game = this.game
    if (game.isCheckmate()) return game.turn() === this.player ? "Checkmate. Stockfish wins." : "Checkmate. You win!"
    if (game.isStalemate()) return "Stalemate. It's a draw."
    if (game.isInsufficientMaterial()) return "Draw by insufficient material."
    if (game.isThreefoldRepetition()) return "Draw by repetition."
    if (game.isDrawByFiftyMoves()) return "Draw by the fifty-move rule."
    return null
  }

  // Rendering ----------------------------------------------------------------

  orient() {
    this.orientation = this.player
    this.element.dataset.player = this.player
    const order = this.player === "w" ? this.squareList : this.squareList.toReversed()
    this.boardTarget.append(...order)
  }

  render() {
    const checked = this.game.inCheck() ? this.game.turn() : null
    const last = this.lastMove

    this.game.board().forEach((row, r) => row.forEach((cell, f) => {
      const name = FILES[f] + (8 - r)
      const el = this.squares.get(name)
      const piece = cell ? cell.color + cell.type.toUpperCase() : ""
      const target = this.moveTargets.get(name)
      const pieceEl = el.firstElementChild

      if (pieceEl.dataset.piece !== piece) pieceEl.dataset.piece = piece
      el.toggleAttribute("data-selected", name === this.selected)
      el.toggleAttribute("data-last", Boolean(last) && (name === last.from || name === last.to))
      el.toggleAttribute("data-check", cell?.type === "k" && cell.color === checked)
      if (target) el.dataset.target = target.capture ? "capture" : "move"
      else delete el.dataset.target

      const label = squareLabel(name, cell, Boolean(target))
      if (el.getAttribute("aria-label") !== label) el.setAttribute("aria-label", label)
      el.tabIndex = name === this.focusSquare ? 0 : -1
    }))

    this.boardTarget.toggleAttribute("data-locked", !this.canMove)
    this.renderStatus()
  }

  renderStatus() {
    let text, state
    if (this.outcome) [text, state] = [this.outcome, "over"]
    else if (this.engineError) [text, state] = ["Stockfish couldn't load.", "error"]
    else if (this.thinking) [text, state] = ["Stockfish is thinking…", "thinking"]
    else [text, state] = [this.game.inCheck() ? "Check! Your move." : "Your move.", "turn"]

    if (this.statusTextTarget.textContent !== text) this.statusTextTarget.textContent = text
    this.statusTarget.dataset.state = state
    this.retryTarget.hidden = state !== "error"
    this.undoTarget.disabled = !this.canUndo
  }

  animate(move) {
    if (this.motion.matches) return

    const slides = [[move.from, move.to]]
    const rank = move.from[1]
    if (move.flags.includes("k")) slides.push([`h${rank}`, `f${rank}`])
    if (move.flags.includes("q")) slides.push([`a${rank}`, `d${rank}`])

    for (const [from, to] of slides) {
      const a = this.visual(from)
      const b = this.visual(to)
      const piece = this.pieceElement(to)
      piece.style.zIndex = 2
      const reset = () => { piece.style.zIndex = "" }
      piece.animate(
        [{ transform: `translate(${(a.col - b.col) * 100}%, ${(a.row - b.row) * 100}%)` }, { transform: "none" }],
        { duration: MOVE_MS, easing: EASING }
      ).finished.then(reset, reset)
    }
  }

  announce(text) {
    this.announcerTarget.textContent = text
  }

  // Geometry -----------------------------------------------------------------

  pieceElement(square) {
    return this.squares.get(square).firstElementChild
  }

  squareFromEvent(event) {
    return event.target.closest?.("[data-square]")?.dataset.square ?? null
  }

  // Board coordinates as drawn: col 0 is the left edge, row 0 the top.
  visual(square) {
    const file = FILES.indexOf(square[0])
    const rank = Number(square[1])
    return this.orientation === "w" ? { col: file, row: 8 - rank } : { col: 7 - file, row: rank - 1 }
  }

  squareAt(col, row) {
    return this.orientation === "w" ? FILES[col] + (8 - row) : FILES[7 - col] + (row + 1)
  }

  squareAtPoint(x, y) {
    const rect = this.boardTarget.getBoundingClientRect()
    const col = Math.floor(((x - rect.left) / rect.width) * 8)
    const row = Math.floor(((y - rect.top) / rect.height) * 8)
    return col >= 0 && col < 8 && row >= 0 && row < 8 ? this.squareAt(col, row) : null
  }
}

function clamp(n) {
  return Math.min(7, Math.max(0, n))
}

// Kept in sync with ChessHelper::ChessSquare#label.
function squareLabel(square, cell, isTarget) {
  const piece = cell ? `${COLORS[cell.color]} ${NAMES[cell.type]}` : "empty"
  return `${square}, ${piece}${isTarget ? ", legal move" : ""}`
}

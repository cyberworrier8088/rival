import GameController from "games/game_controller"
import { Board, COLUMNS, ROWS, handle } from "games/connect_four"
import WorkerClient from "games/worker_client"

// Human vs. the computer at Connect 4. The board is server-rendered: 42 cells
// (data-cell = row * 7 + column, row 0 at the bottom) drawn behind a frame,
// and 7 column buttons on top that take clicks, taps and the keyboard.
// The engine runs in a web worker (see games/worker_client.js).

const OPPONENT = "The computer"
const EASING_FALL = "cubic-bezier(0.55, 0, 1, 0.45)"

export default class extends GameController {
  static targets = ["board", "cell", "column", "preview", "legend"]

  opponentName = OPPONENT
  minReplyMs = 650 // Leaves time for the player's disc to land.

  connect() {
    super.connect()
    this.board = new Board()
    this.human = 1
    this.focusColumn = 3
    this.hoverColumn = null
    this.motion = window.matchMedia("(prefers-reduced-motion: reduce)")
    this.cells = []
    for (const el of this.cellTargets) this.cells[Number(el.dataset.cell)] = el
    this.positionChanged()
  }

  disconnect() {
    super.disconnect()
    this.engine?.terminate()
    this.engine = null
  }

  // Actions ------------------------------------------------------------------

  newGame() {
    this.cancelThinking()
    this.board = new Board()
    this.positionChanged()
    this.announce("New game.")
    this.maybeOpponentMove()
  }

  undo() {
    if (!this.canUndo) return
    this.cancelThinking()
    // Take back to the player's most recent turn (one or two discs).
    do {
      this.board.undo()
    } while (this.board.turn !== this.human && this.board.moves.length > 0)
    this.positionChanged()
    this.announce("Move taken back.")
    this.maybeOpponentMove()
  }

  swapSides() {
    this.cancelThinking()
    this.human = 3 - this.human
    this.positionChanged()
    this.announce(`You are now playing ${this.human === 1 ? "black" : "red"}.`)
    this.maybeOpponentMove()
  }

  drop({ params: { column } }) {
    this.focusColumn = column
    if (this.canMove && this.board.canPlay(column)) this.play(column, "You")
  }

  // Preview for a mouse/pen pointer or keyboard focus — not for taps, where it
  // would linger above the column after the finger lifts.
  hover(event) {
    const keyboard = event.type === "focus" && event.target.matches(":focus-visible")
    const pointer = event.type === "pointerenter" && event.pointerType !== "touch"
    if (!keyboard && !pointer) return
    this.hoverColumn = event.params.column
    this.renderPreview()
  }

  unhover() {
    this.hoverColumn = null
    this.renderPreview()
  }

  navigate(event) {
    const current = this.columnTargets.indexOf(event.target)
    if (current < 0) return

    let next
    if (event.key === "ArrowLeft") next = Math.max(0, current - 1)
    else if (event.key === "ArrowRight") next = Math.min(COLUMNS - 1, current + 1)
    else if (event.key === "Home") next = 0
    else if (event.key === "End") next = COLUMNS - 1
    else if (/^[1-7]$/.test(event.key)) {
      event.preventDefault()
      this.drop({ params: { column: Number(event.key) - 1 } })
      return
    } else return

    event.preventDefault()
    this.focusColumn = next
    this.render()
    this.columnTargets[next].focus()
  }

  // Moves --------------------------------------------------------------------

  play(column, by) {
    const cell = this.board.play(column)
    this.positionChanged()
    this.animateDrop(cell)
    this.announce(`${by} dropped a disc in column ${column + 1}.${this.outcome ? ` ${this.outcome}` : ""}`)
    this.maybeOpponentMove()
  }

  // GameController hooks -------------------------------------------------------

  get isOpponentTurn() {
    return this.board.turn !== this.human
  }

  get canMove() {
    return !this.thinking && !this.outcome && this.board.turn === this.human
  }

  get canUndo() {
    // The human's discs are the even-numbered moves when they go first, odd otherwise.
    return this.board.moves.length > (this.human === 1 ? 0 : 1)
  }

  think() {
    this.engine ??= new WorkerClient("games/connect_four", handle)
    return this.engine.run({ moves: this.board.moves, level: this.levelValue })
  }

  playOpponentMove(column) {
    if (!this.board.canPlay(column)) return false
    this.play(column, OPPONENT)
    return true
  }

  stopThinking() {
    this.engine?.stop()
  }

  // State & rendering --------------------------------------------------------

  positionChanged() {
    const board = this.board
    const last = board.lastCell
    this.winLine = last === null ? null : board.winningLine(last)

    if (this.winLine) {
      this.outcome = board.cells[last] === this.human ? "Four in a row. You win!" : `Four in a row. ${OPPONENT} wins.`
    } else {
      this.outcome = board.full ? "Board full. It's a draw." : null
    }
    this.render()
  }

  render() {
    const { cells, heights } = this.board
    const win = new Set(this.winLine)
    const last = this.board.lastCell

    for (let cell = 0; cell < cells.length; cell++) {
      const el = this.cells[cell]
      const player = cells[cell] ? String(cells[cell]) : ""
      const disc = el.firstElementChild
      if (disc.dataset.player !== player) disc.dataset.player = player
      el.toggleAttribute("data-win", win.has(cell))
      el.toggleAttribute("data-last", cell === last && !this.winLine)
    }

    this.columnTargets.forEach((button, column) => {
      const full = heights[column] === ROWS
      button.setAttribute("aria-disabled", String(full || !this.canMove))
      button.tabIndex = column === this.focusColumn ? 0 : -1
      const label = this.columnLabel(column)
      if (button.getAttribute("aria-label") !== label) button.setAttribute("aria-label", label)
    })

    this.element.dataset.human = this.human
    for (const el of this.legendTargets) el.textContent = Number(el.dataset.player) === this.human ? "You" : "Computer"
    this.boardTarget.toggleAttribute("data-locked", !this.canMove)
    this.renderPreview()
    this.renderStatus()
  }

  // The disc hovering above the column the player is aiming at.
  renderPreview() {
    const column = this.hoverColumn
    const show = column !== null && this.canMove && this.board.canPlay(column)
    this.previewTarget.hidden = !show
    if (show) {
      this.previewTarget.style.setProperty("--column", column)
      this.previewTarget.dataset.player = this.human
    }
  }

  // "Column 4: black, red, black. 3 spaces left." — bottom to top.
  columnLabel(column) {
    const discs = []
    for (let row = 0; row < this.board.heights[column]; row++) {
      const player = this.board.cells[row * COLUMNS + column]
      discs.push(`${player === 1 ? "black" : "red"}${player === this.human ? " (you)" : ""}`)
    }
    const left = ROWS - discs.length
    const contents = discs.length ? discs.join(", ") : "empty"
    return `Column ${column + 1}: ${contents}. ${left ? `${left} space${left === 1 ? "" : "s"} left.` : "Full."}`
  }

  animateDrop(cell) {
    if (this.motion.matches) return

    const disc = this.cells[cell].firstElementChild
    const fall = (ROWS - Math.floor(cell / COLUMNS)) * this.cells[cell].offsetHeight // Rows above it, plus one.
    const duration = 160 + 55 * Math.sqrt(fall / this.cells[cell].offsetHeight) * 2
    disc.animate(
      [
        { transform: `translateY(${-fall}px)`, easing: EASING_FALL },
        { transform: "translateY(0)", offset: 0.75, easing: "ease-out" },
        { transform: "translateY(-10%)", offset: 0.87, easing: "ease-in" },
        { transform: "translateY(0)" }
      ],
      { duration }
    )
  }
}

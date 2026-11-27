import { Controller } from "@hotwired/stimulus"

// Shared plumbing for "you vs. the computer" cards (shared/_game_card):
// difficulty, the status line, screen-reader announcements, and the
// opponent's turn — think, then play — ignoring answers that arrive after the
// game has moved on (new game, undo, switch sides).
//
// Subclasses provide:
//   opponentName           e.g. "Stockfish"
//   outcome                result text once the game is over, otherwise null
//   isOpponentTurn         whether the computer should move now
//   canUndo                whether Undo is available
//   think()                → Promise of the opponent's move
//   playOpponentMove(move) → false if the move couldn't be played
//   render()               redraw the board, then call renderStatus()
// and may override stopThinking(), turnText and minReplyMs.

const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms))

export default class GameController extends Controller {
  static targets = ["status", "statusText", "retry", "undo", "announcer"]
  static values = { level: { type: Number, default: 3 } }

  // Instant replies feel jarring; let the player's move land first.
  minReplyMs = 450

  connect() {
    this.thinking = false
    this.engineError = false
    this.searchId = 0
  }

  disconnect() {
    this.searchId++
    this.stopThinking()
  }

  // Actions ------------------------------------------------------------------

  setLevel({ target }) {
    const level = Number(target.value)
    if (Number.isInteger(level) && level >= 1 && level <= 5) this.levelValue = level
  }

  retry() {
    this.engineError = false
    this.maybeOpponentMove()
  }

  // Opponent -----------------------------------------------------------------

  maybeOpponentMove() {
    if (!this.outcome && !this.engineError && this.isOpponentTurn) this.opponentMove()
  }

  async opponentMove() {
    const id = ++this.searchId
    this.thinking = true
    this.render()

    try {
      const [move] = await Promise.all([this.think(), wait(this.minReplyMs)])
      if (id !== this.searchId) return

      this.thinking = false
      if (!this.playOpponentMove(move)) throw new Error(`Illegal move from ${this.opponentName}: ${move}`)
    } catch (error) {
      if (id !== this.searchId) return
      console.error(error)
      this.thinking = false
      this.engineError = true
      this.render()
    }
  }

  // Abandons any pending opponent move; its answer will be ignored.
  cancelThinking() {
    this.searchId++
    this.stopThinking()
    this.thinking = false
    this.engineError = false
  }

  stopThinking() {}

  // Status -------------------------------------------------------------------

  get turnText() {
    return "Your move."
  }

  renderStatus() {
    let text, state
    if (this.outcome) [text, state] = [this.outcome, "over"]
    else if (this.engineError) [text, state] = [`${this.opponentName} couldn't load.`, "error"]
    else if (this.thinking) [text, state] = [`${this.opponentName} is thinking…`, "thinking"]
    else [text, state] = [this.turnText, "turn"]

    if (this.statusTextTarget.textContent !== text) this.statusTextTarget.textContent = text
    this.statusTarget.dataset.state = state
    this.retryTarget.hidden = state !== "error"
    this.undoTarget.disabled = !this.canUndo
  }

  announce(text) {
    this.announcerTarget.textContent = text
  }
}

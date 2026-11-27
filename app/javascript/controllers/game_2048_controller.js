import { Controller } from "@hotwired/stimulus"
import { Game, handle } from "games/game_2048"
import WorkerClient from "games/worker_client"

// The computer plays 2048 by itself (expectimax, in a web worker — see
// games/game_2048.js); the viewer can pause, change the speed or restart.
//
// Play only runs while the card can actually be seen: not paused, the tab is
// visible, the board is on screen and its deck card is the selected one
// (card-deck:change is dispatched when that changes). Tiles are elements
// keyed by tile id that slide between cells with CSS transitions.

const SPEEDS = {
  1: { delay: 320, slide: 130 },
  2: { delay: 150, slide: 100 },
  4: { delay: 60, slide: 60 },
  max: { delay: 0, slide: 0 }
}
const BEST_KEY = "rival:2048:best"
const NUMBER = new Intl.NumberFormat("en")

const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms))

export default class extends Controller {
  static targets = ["board", "tiles", "overlay", "overlayText", "score", "top", "best", "status", "statusText", "pause", "announcer"]

  connect() {
    this.engine = new WorkerClient("games/game_2048", handle)
    this.speed = SPEEDS[2]
    // Respect reduced motion: don't start animating until asked to.
    this.paused = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    this.inView = false
    this.runId = 0
    this.looping = false
    this.best = readBest()
    this.newGame()

    this.observer = new IntersectionObserver(([entry]) => {
      this.inView = entry.isIntersecting
      this.sync()
    })
    this.observer.observe(this.boardTarget)
  }

  disconnect() {
    this.observer.disconnect()
    this.runId++
    this.engine.terminate()
  }

  // Actions ------------------------------------------------------------------

  restart() {
    this.newGame()
    this.paused = false
    this.announce("New game.")
    this.sync()
  }

  togglePause() {
    this.paused = !this.paused
    this.sync()
  }

  setSpeed({ target }) {
    this.speed = SPEEDS[target.value] ?? SPEEDS[2]
    this.element.style.setProperty("--t2048-slide", `${this.speed.slide}ms`)
  }

  // Starts or stops play to match whether it should be running.
  sync() {
    this.renderStatus()
    if (this.shouldRun && !this.looping) this.loop()
  }

  // Play ---------------------------------------------------------------------

  get shouldRun() {
    return !this.paused && !this.game.over && this.inView && !document.hidden &&
      this.element.checkVisibility({ visibilityProperty: true })
  }

  newGame() {
    this.runId++
    this.looping = false
    this.engine.stop()
    this.game = new Game()
    this.tileElements = new Map()
    this.tilesTarget.replaceChildren()
    this.render()
  }

  async loop() {
    const runId = this.runId
    this.looping = true

    try {
      while (this.shouldRun) {
        // Think while the previous move animates.
        const [direction] = await Promise.all([this.engine.run({ board: this.game.exponents() }), wait(this.speed.delay)])
        if (runId !== this.runId) return
        if (!this.shouldRun) break // Paused or hidden mid-think: drop this move.

        if (direction < 0 || !this.game.move(direction)) this.game.over = true
        this.render()
        if (this.game.over) this.finish()
      }
    } catch (error) {
      if (runId !== this.runId || error.name === "AbortError") return
      console.error(error)
      this.paused = true
    } finally {
      if (runId === this.runId) {
        this.looping = false
        this.renderStatus()
      }
    }
  }

  finish() {
    const summary = `Top tile ${NUMBER.format(this.game.topTile)}, score ${NUMBER.format(this.game.score)}.`
    this.overlayTextTarget.textContent = summary
    this.overlayTarget.hidden = false
    this.announce(`Game over. ${summary}`)
  }

  // Rendering ----------------------------------------------------------------

  render() {
    const game = this.game
    const seen = new Set()

    for (const tile of game.tiles) {
      seen.add(tile.id)
      let el = this.tileElements.get(tile.id)
      if (!el) {
        el = document.createElement("div")
        el.className = `t2048__tile${tile.merged ? " is-merged" : tile.isNew ? " is-new" : ""}`
        const value = 2 ** tile.value
        el.textContent = value
        el.dataset.value = value <= 2048 ? value : "super"
        el.dataset.digits = String(value).length
        this.tilesTarget.append(el)
        this.tileElements.set(tile.id, el)
      }
      place(el, tile.cell)
    }

    // Tiles merged away slide into their partner's cell, then go.
    for (const { id, cell } of game.removed) {
      const el = this.tileElements.get(id)
      if (!el) continue
      this.tileElements.delete(id)
      el.classList.add("is-leaving")
      place(el, cell)
      setTimeout(() => el.remove(), this.speed.slide)
    }
    game.removed = []

    if (game.score > this.best) {
      this.best = game.score
      writeBest(this.best)
    }
    this.scoreTarget.textContent = NUMBER.format(game.score)
    this.topTarget.textContent = NUMBER.format(game.topTile)
    this.bestTarget.textContent = NUMBER.format(this.best)
    this.boardTarget.setAttribute("aria-label", `2048 board. Top tile ${game.topTile}, score ${game.score}.`)
    this.overlayTarget.hidden = !game.over
  }

  renderStatus() {
    let text, state
    if (this.game.over) [text, state] = ["Game over.", "over"]
    else if (this.paused) [text, state] = [this.game.moves ? "Paused." : "Press play to watch.", "paused"]
    else [text, state] = [this.game.topTile >= 2048 ? "Past 2048 and still going…" : "The computer is playing…", "thinking"]

    if (this.statusTextTarget.textContent !== text) this.statusTextTarget.textContent = text
    this.statusTarget.dataset.state = state
    this.pauseTarget.textContent = this.paused ? "Play" : "Pause"
    this.pauseTarget.disabled = this.game.over
  }

  announce(text) {
    this.announcerTarget.textContent = text
  }
}

function place(el, cell) {
  el.style.setProperty("--row", Math.floor(cell / 4))
  el.style.setProperty("--col", cell % 4)
}

// The best score is a per-browser nicety; storage may be unavailable.
function readBest() {
  try {
    return Number(localStorage.getItem(BEST_KEY)) || 0
  } catch {
    return 0
  }
}

function writeBest(score) {
  try {
    localStorage.setItem(BEST_KEY, String(score))
  } catch {
    // Ignore.
  }
}

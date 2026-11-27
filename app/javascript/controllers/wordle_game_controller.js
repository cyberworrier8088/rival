import { Controller } from "@hotwired/stimulus"
import { feedback, handle, parseWordList, MAX_GUESSES, SOLVED, WORD_LENGTH } from "games/wordle"
import WorkerClient from "games/worker_client"

// The player sets a secret word; the bot (games/wordle.js, in a web worker)
// guesses it. The secret never leaves the page: it's checked against the word
// list and each guess is scored here, and the bot is only ever sent its
// previous guesses and their colour patterns.

const STATES = ["absent", "present", "correct"]
const NAMES = { absent: "not in word", present: "wrong spot", correct: "right spot" }
const FLIP_MS = 160

const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms))

export default class extends Controller {
  static targets = ["form", "input", "hint", "board", "row", "status", "statusText", "announcer"]
  static values = { wordsUrl: String }

  connect() {
    this.engine = new WorkerClient("games/wordle", handle)
    this.motion = window.matchMedia("(prefers-reduced-motion: reduce)")
    this.runId = 0
    this.checkId = 0
    this.defaultHint = this.hintTarget.textContent
  }

  disconnect() {
    this.runId++
    this.engine.terminate()
  }

  // Actions ------------------------------------------------------------------

  // Fetch the word list in the background once the player shows interest.
  warm() {
    this.words().catch(() => {}) // Errors surface (and retry) on use.
  }

  // The word list as a Set of words, most common first. The worker fetches the
  // same (cached) file for the bot.
  words() {
    this.wordList ??= fetch(this.wordsUrlValue, { credentials: "same-origin" })
      .then((response) => {
        if (!response.ok) throw new Error(`Word list: HTTP ${response.status}`)
        return response.text()
      })
      .then((text) => new Set(parseWordList(text)))
      .catch((error) => {
        this.wordList = null
        throw error
      })
    return this.wordList
  }

  // Letters only, at most five.
  tidy() {
    const input = this.inputTarget
    const clean = input.value.replace(/[^a-z]/gi, "").slice(0, WORD_LENGTH)
    if (clean !== input.value) input.value = clean
    this.showHint(this.defaultHint)
  }

  async surprise() {
    const check = ++this.checkId
    try {
      // Any of the most common words.
      const common = [...(await this.words())].slice(0, 1000)
      if (check !== this.checkId) return
      const word = common[Math.floor(Math.random() * common.length)]
      this.inputTarget.value = word
      this.formTarget.requestSubmit()
    } catch (error) {
      if (check === this.checkId && error.name !== "AbortError") this.failed(error)
    }
  }

  // Checks the word, then (and only then) replaces any game in progress.
  async start(event) {
    event.preventDefault()
    const word = this.inputTarget.value.trim().toLowerCase()
    if (!new RegExp(`^[a-z]{${WORD_LENGTH}}$`).test(word)) {
      this.showHint(`Enter exactly ${WORD_LENGTH} letters.`, true)
      return
    }

    const check = ++this.checkId
    try {
      const known = (await this.words()).has(word)
      if (check !== this.checkId) return
      if (!known) {
        this.showHint(`“${word.toUpperCase()}” isn't in the bot's word list. Try another.`, true)
        return
      }

      const runId = ++this.runId
      this.engine.stop() // Drop any guess still being worked out for the old word.
      this.showHint(this.defaultHint)
      await this.play(word, runId)
    } catch (error) {
      if (check === this.checkId && error.name !== "AbortError") this.failed(error)
    }
  }

  // Play ---------------------------------------------------------------------

  async play(secret, runId) {
    this.clearBoard()
    const history = []
    const url = this.wordsUrlValue

    for (let turn = 0; turn < MAX_GUESSES; turn++) {
      this.setStatus(turn === 0 ? "The bot is thinking…" : `Thinking about guess ${turn + 1}…`, "thinking")
      const [{ guess, remaining }] = await Promise.all([
        this.engine.run({ action: "guess", url, history }),
        wait(this.motion.matches ? 0 : turn === 0 ? 300 : 500)
      ])
      if (runId !== this.runId) return
      if (turn > 0) this.setRemaining(turn - 1, remaining)

      const pattern = feedback(guess, secret)
      await this.reveal(this.rowTargets[turn], guess, pattern, runId)
      if (runId !== this.runId) return

      history.push({ guess, pattern })
      this.describeBoard(history)
      if (pattern === SOLVED) {
        this.setRemaining(turn, 1)
        const result = turn === 0 ? "Got it in one!" : `Solved in ${turn + 1} guesses.`
        this.setStatus(result, "over")
        this.announce(`${describe(turn, guess, pattern)} ${result}`)
        return
      }
      this.announce(describe(turn, guess, pattern))
    }

    const remaining = await this.engine.run({ action: "remaining", url, history })
    if (runId !== this.runId) return
    this.setRemaining(MAX_GUESSES - 1, remaining)
    const result = `You stumped the bot! ${remaining} possible word${remaining === 1 ? " was" : "s were"} left.`
    this.setStatus(result, "over")
    this.announce(result)
  }

  // Types the guess in, then flips each tile to show its colour.
  async reveal(row, guess, pattern, runId) {
    const tiles = [...row.querySelectorAll(".wordle__tile")]
    const states = tiles.map((_, i) => STATES[Math.floor(pattern / 3 ** i) % 3])
    const animate = !this.motion.matches

    for (const [i, tile] of tiles.entries()) {
      tile.textContent = guess[i]
      tile.dataset.state = "typed"
      if (animate) await wait(70)
      if (runId !== this.runId) return
    }

    if (!animate) {
      tiles.forEach((tile, i) => { tile.dataset.state = states[i] })
      return
    }
    await Promise.all(tiles.map((tile, i) => this.flip(tile, states[i], i * 140, runId)))
  }

  async flip(tile, state, delay, runId) {
    await wait(delay)
    try {
      if (runId !== this.runId) return
      await tile.animate([{ transform: "rotateX(0)" }, { transform: "rotateX(90deg)" }], { duration: FLIP_MS, easing: "ease-in" }).finished
      if (runId !== this.runId) return
      tile.dataset.state = state
      await tile.animate([{ transform: "rotateX(90deg)" }, { transform: "rotateX(0)" }], { duration: FLIP_MS, easing: "ease-out" }).finished
    } catch {
      // Cancelled by a new game.
    }
  }

  // Rendering ----------------------------------------------------------------

  clearBoard() {
    for (const row of this.rowTargets) {
      for (const tile of row.querySelectorAll(".wordle__tile")) {
        tile.getAnimations().forEach((animation) => animation.cancel())
        tile.textContent = ""
        tile.dataset.state = "empty"
      }
      row.querySelector(".wordle__left").textContent = ""
    }
    this.boardTarget.setAttribute("aria-label", "The bot's guesses will appear here.")
  }

  // How many words still fit after a row's feedback.
  setRemaining(row, count) {
    const label = this.rowTargets[row].querySelector(".wordle__left")
    label.textContent = count === 1 ? "1 left" : `${count.toLocaleString("en")} left`
  }

  describeBoard(history) {
    this.boardTarget.setAttribute("aria-label", history.map(({ guess, pattern }, turn) => describe(turn, guess, pattern)).join(" "))
  }

  setStatus(text, state) {
    if (this.statusTextTarget.textContent !== text) this.statusTextTarget.textContent = text
    this.statusTarget.dataset.state = state
  }

  showHint(text, error = false) {
    this.hintTarget.textContent = text
    this.hintTarget.toggleAttribute("data-error", error)
    if (error) this.inputTarget.setAttribute("aria-invalid", "true")
    else this.inputTarget.removeAttribute("aria-invalid")
    if (error) {
      this.announce(text)
      this.inputTarget.focus()
    }
  }

  failed(error) {
    console.error(error)
    this.setStatus("The bot couldn't load its word list. Try again.", "error")
  }

  announce(text) {
    this.announcerTarget.textContent = text
  }
}

// "Guess 2: UNTIL. U not in word, N right spot, …"
function describe(turn, guess, pattern) {
  const letters = [...guess].map((letter, i) => `${letter.toUpperCase()} ${NAMES[STATES[Math.floor(pattern / 3 ** i) % 3]]}`)
  return `Guess ${turn + 1}: ${guess.toUpperCase()}. ${letters.join(", ")}.`
}

// Promise-based client for a Stockfish web worker speaking UCI.
//
// The worker (and its wasm) is only fetched on the first call to load() or
// bestMove(). One search runs at a time: stop() abandons the current search,
// and the "bestmove" Stockfish still sends for it is discarded so it can never
// be mistaken for the answer to a later search.

const LOAD_TIMEOUT = 15_000
const SEARCH_TIMEOUT = 20_000

export class AbortError extends Error {
  name = "AbortError"
}

export default class Engine {
  #url
  #worker = null
  #ready = null
  #waiter = null
  #searching = false
  #discard = 0
  #generation = 0

  constructor(url) {
    this.#url = url
  }

  load() {
    this.#ready ??= this.#boot().catch((error) => {
      this.terminate()
      throw error
    })
    return this.#ready
  }

  // Resolves with the engine's move in UCI notation, e.g. "e2e4" or "e7e8q".
  async bestMove(fen, { skill, depth, movetime }) {
    this.stop()
    const generation = this.#generation
    await this.load()
    if (generation !== this.#generation) throw new AbortError()

    this.#send(`setoption name Skill Level value ${skill}`)
    this.#send(`position fen ${fen}`)
    this.#send(`go depth ${depth} movetime ${movetime}`)
    this.#searching = true

    const line = await this.#expect("bestmove", SEARCH_TIMEOUT)
    return line.split(/\s+/)[1]
  }

  stop() {
    this.#generation++
    if (this.#searching) {
      this.#send("stop")
      this.#discard++
      this.#searching = false
    }
    if (this.#waiter?.prefix === "bestmove") this.#settle(null, new AbortError())
  }

  newGame() {
    this.stop()
    if (this.#worker) this.#send("ucinewgame")
  }

  terminate() {
    this.#generation++
    this.#worker?.terminate()
    this.#worker = null
    this.#ready = null
    this.#searching = false
    this.#discard = 0
    this.#settle(null, new AbortError())
  }

  async #boot() {
    this.#worker = new Worker(this.#url)
    this.#worker.onmessage = ({ data }) => this.#receive(String(data))
    this.#worker.onerror = (event) => {
      event.preventDefault()
      this.#settle(null, new Error("Stockfish failed to load"))
    }

    this.#send("uci")
    await this.#expect("uciok", LOAD_TIMEOUT)
    this.#send("isready")
    await this.#expect("readyok", LOAD_TIMEOUT)
  }

  #receive(line) {
    if (line.startsWith("bestmove")) {
      if (this.#discard > 0) {
        this.#discard--
        return
      }
      this.#searching = false
    }
    if (this.#waiter && line.startsWith(this.#waiter.prefix)) this.#settle(line)
  }

  #expect(prefix, timeout) {
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        this.#settle(null, new Error(`Stockfish timed out waiting for ${prefix}`))
        this.terminate()
      }, timeout)
      this.#waiter = { prefix, resolve, reject, timer }
    })
  }

  #settle(line, error) {
    const waiter = this.#waiter
    if (!waiter) return
    this.#waiter = null
    clearTimeout(waiter.timer)
    error ? waiter.reject(error) : waiter.resolve(line)
  }

  #send(command) {
    this.#worker?.postMessage(command)
  }
}

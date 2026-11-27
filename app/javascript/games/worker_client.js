// Runs a game engine module in a module worker so searches never block the
// page.
//
// An engine module exports a pure `handle(payload)` and, when it finds itself
// running as a worker, answers { id, payload } messages with { id, result } or
// { id, error }. Workers can't use the page's import map, so engine modules
// must not import anything; this client resolves the module's URL through the
// import map and starts the worker from it.
//
//   const engine = new WorkerClient("games/connect_four", handle)
//   const move = await engine.run({ moves, level })
//
// If workers are unavailable (or the worker fails), searches fall back to
// calling `handle` on the page.
export default class WorkerClient {
  #specifier
  #handle
  #worker = null
  #failed = false
  #pending = new Map()
  #nextId = 0

  constructor(specifier, handle) {
    this.#specifier = specifier
    this.#handle = handle
  }

  run(payload) {
    return new Promise((resolve, reject) => {
      const id = ++this.#nextId
      this.#pending.set(id, { payload, resolve, reject })

      if (this.#failed) return this.#runOnPage(id)
      try {
        this.#worker ??= this.#spawn()
        this.#worker.postMessage({ id, payload })
      } catch {
        this.#failed = true
        this.#runOnPage(id)
      }
    })
  }

  // Abandons pending runs; their promises reject with an AbortError and any
  // late answers from the worker are dropped.
  stop() {
    for (const request of this.#pending.values()) request.reject(new DOMException("Abandoned", "AbortError"))
    this.#pending.clear()
  }

  terminate() {
    this.stop()
    this.#worker?.terminate()
    this.#worker = null
  }

  #spawn() {
    const worker = new Worker(import.meta.resolve(this.#specifier), { type: "module" })
    worker.onmessage = ({ data }) => {
      const request = this.#pending.get(data?.id)
      if (!request) return
      this.#pending.delete(data.id)
      "error" in data ? request.reject(new Error(data.error)) : request.resolve(data.result)
    }
    worker.onerror = (event) => {
      event.preventDefault()
      worker.terminate()
      this.#worker = null
      this.#failed = true
      for (const id of [...this.#pending.keys()]) this.#runOnPage(id)
    }
    return worker
  }

  #runOnPage(id) {
    const request = this.#pending.get(id)
    if (!request) return
    this.#pending.delete(id)
    try {
      request.resolve(this.#handle(request.payload))
    } catch (error) {
      request.reject(error)
    }
  }
}

// Wordle: feedback scoring and a bot that guesses a hidden word.
//
// The page imports this module for feedback(); games/worker_client.js also
// starts it as a module worker to run handle() off the main thread. Workers
// can't use the import map, so this module must not import anything.
//
// The bot never sees the secret word. Each turn it gets only its previous
// guesses and their colour patterns, keeps the words still consistent with
// them, and picks the guess whose feedback is expected to tell it the most
// (highest entropy), weighting candidates by how common they are.

export const WORD_LENGTH = 5
export const MAX_GUESSES = 6

// A pattern is a base-3 number, one digit per letter (first letter is the
// lowest digit): 0 = not in the word, 1 = elsewhere in the word, 2 = right spot.
export const SOLVED = 3 ** WORD_LENGTH - 1
const PATTERNS = SOLVED + 1
const POW3 = [1, 3, 9, 27, 81]

// Pattern for `guess` against `answer` (lowercase, five letters each).
// Repeated letters follow the game's rules: right-spot matches are counted
// first, then each remaining letter of the answer can mark one guess letter.
export function feedback(guess, answer) {
  const remaining = {}
  let pattern = 0
  for (let i = 0; i < WORD_LENGTH; i++) {
    if (guess[i] === answer[i]) pattern += 2 * POW3[i]
    else remaining[answer[i]] = (remaining[answer[i]] ?? 0) + 1
  }
  for (let i = 0; i < WORD_LENGTH; i++) {
    if (guess[i] !== answer[i] && remaining[guess[i]] > 0) {
      pattern += POW3[i]
      remaining[guess[i]]--
    }
  }
  return pattern
}

// Word list ----------------------------------------------------------------------

const MAX_LIST_BYTES = 256 * 1024
const lists = new Map() // URL → Promise of the parsed list

// Fetches and parses the word list once per URL. Only same-origin URLs are
// accepted, so a message can't make the worker fetch arbitrary resources.
function loadWords(url) {
  const resolved = new URL(String(url), self.location.href)
  if (resolved.origin !== self.location.origin) throw new Error("Word list must be same-origin")

  const key = resolved.href
  if (!lists.has(key)) {
    const promise = fetch(resolved, { credentials: "same-origin" })
      .then((response) => {
        if (!response.ok) throw new Error(`Word list: HTTP ${response.status}`)
        return response.text()
      })
      .then(parseWords)
      .catch((error) => {
        lists.delete(key) // Allow a retry.
        throw error
      })
    lists.set(key, promise)
  }
  return lists.get(key)
}

// Words from the list file, most common first. Anything that isn't five
// lowercase letters is ignored.
export function parseWordList(text) {
  if (typeof text !== "string" || text.length > MAX_LIST_BYTES) throw new Error("Invalid word list")
  const words = [...new Set(text.split("\n").map((w) => w.trim()).filter((w) => /^[a-z]{5}$/.test(w)))]
  if (words.length === 0) throw new Error("Word list is empty")
  return words
}

function parseWords(text) {
  const words = parseWordList(text)

  const letters = new Uint8Array(words.length * WORD_LENGTH)
  const weights = new Float64Array(words.length)
  words.forEach((word, i) => {
    for (let j = 0; j < WORD_LENGTH; j++) letters[i * WORD_LENGTH + j] = word.charCodeAt(j) - 97
    // Most common first: a smooth fall-off from "everyday word" to "Scrabble
    // word", so obscure words are possible but rarely guessed early.
    weights[i] = 1 / (1 + Math.exp((i - 2500) / 350)) + 1e-4
  })
  return { words, letters, weights, index: new Map(words.map((w, i) => [w, i])) }
}

// Solver --------------------------------------------------------------------------

// Upper bound on (guesses considered × candidates) per turn, ~100 ms.
const BUDGET = 3_000_000
// Probe guesses come from this many of the most common words, so the bot's
// guesses look like words people know; candidates are always considered too.
const PROBE_WORDS = 3000
const counts = new Uint8Array(26)
const buckets = new Float64Array(PATTERNS)

// feedback() on letter codes, for speed.
function patternOf(letters, g, a) {
  g *= WORD_LENGTH
  a *= WORD_LENGTH
  let pattern = 0
  for (let i = 0; i < WORD_LENGTH; i++) {
    if (letters[g + i] === letters[a + i]) pattern += 2 * POW3[i]
    else counts[letters[a + i]]++
  }
  for (let i = 0; i < WORD_LENGTH; i++) {
    const letter = letters[g + i]
    if (letters[a + i] !== letter && counts[letter] > 0) {
      pattern += POW3[i]
      counts[letter]--
    }
  }
  for (let i = 0; i < WORD_LENGTH; i++) counts[letters[a + i]] = 0
  return pattern
}

// Indices of words consistent with every { guess, pattern } so far.
function candidatesFor(list, history) {
  if (!Array.isArray(history) || history.length > MAX_GUESSES) throw new TypeError("Invalid history")
  let candidates = list.words.map((_, i) => i)
  for (const { guess, pattern } of history) {
    const g = list.index.get(guess)
    if (g === undefined || !Number.isInteger(pattern) || pattern < 0 || pattern > SOLVED) throw new TypeError("Invalid history")
    candidates = candidates.filter((a) => patternOf(list.letters, g, a) === pattern)
  }
  return candidates
}

function chooseGuess(list, candidates) {
  const { letters, weights } = list
  const byWeight = (a, b) => weights[b] - weights[a]
  if (candidates.length <= 2) return candidates.toSorted(byWeight)[0]

  // Guesses to consider: common words (a non-candidate can split the field
  // better), as many as the budget allows, plus every remaining candidate.
  const total = list.words.length
  const poolSize = Math.min(total, PROBE_WORDS, Math.max(64, Math.floor(BUDGET / candidates.length)))
  const pool = candidates.length <= poolSize ? [...Array(poolSize).keys(), ...candidates.filter((a) => a >= poolSize)] : [...Array(poolSize).keys()]
  const isCandidate = new Uint8Array(total)
  let mass = 0
  for (const a of candidates) {
    isCandidate[a] = 1
    mass += weights[a]
  }

  let best = candidates[0]
  let bestScore = -Infinity
  for (const g of pool) {
    buckets.fill(0)
    for (const a of candidates) buckets[patternOf(letters, g, a)] += weights[a]

    let entropy = 0
    for (let p = 0; p < PATTERNS; p++) {
      if (buckets[p] > 0) {
        const share = buckets[p] / mass
        entropy -= share * Math.log2(share)
      }
    }
    // Information gained, plus a bonus for the chance of winning outright.
    const score = entropy + (isCandidate[g] ? (2 * weights[g]) / mass : 0)
    if (score > bestScore) {
      bestScore = score
      best = g
    }
  }
  return best
}

// Worker --------------------------------------------------------------------------

// Actions (both take `url`, the word list, and `history`, the bot's previous
// guesses with their patterns — never the secret word):
//   { action: "guess" }     → { guess, remaining }: the bot's next guess and
//                             how many words fit the history so far
//   { action: "remaining" } → how many words fit the history
export async function handle({ action, url, history = [] } = {}) {
  const list = await loadWords(url)

  switch (action) {
    case "guess": {
      if (history.length >= MAX_GUESSES) throw new TypeError("Out of guesses")
      const candidates = candidatesFor(list, history)
      if (candidates.length === 0) throw new Error("No words fit that feedback")
      // The opening guess depends only on the list: work it out once.
      const guess = history.length === 0 ? (list.opener ??= chooseGuess(list, candidates)) : chooseGuess(list, candidates)
      return { guess: list.words[guess], remaining: candidates.length }
    }
    case "remaining":
      return candidatesFor(list, history).length
    default:
      throw new TypeError(`Unknown action: ${action}`)
  }
}

if (typeof WorkerGlobalScope !== "undefined" && self instanceof WorkerGlobalScope) {
  self.onmessage = async ({ data }) => {
    try {
      self.postMessage({ id: data?.id, result: await handle(data?.payload) })
    } catch (error) {
      self.postMessage({ id: data?.id, error: String(error?.message ?? error) })
    }
  }
}

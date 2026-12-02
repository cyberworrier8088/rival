import { Controller } from "@hotwired/stimulus"

// Swaps a default message for another one on demand (e.g. what's still
// missing when Ship! is pressed too early).
export default class extends Controller {
  static targets = ["default", "extra"]

  show() {
    this.defaultTargets.forEach((el) => (el.hidden = true))
    this.extraTargets.forEach((el) => (el.hidden = false))
  }
}

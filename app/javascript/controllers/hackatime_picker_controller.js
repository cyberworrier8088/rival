import { Controller } from "@hotwired/stimulus"

// The Hackatime project dropdown: keeps its summary in step with the ticked
// boxes, and closes on a click outside it or Escape.
export default class extends Controller {
  static targets = ["details", "summary"]

  connect() {
    this.closeOutside = (event) => {
      if (!this.detailsTarget.contains(event.target)) this.detailsTarget.open = false
    }
    this.closeOnEscape = (event) => {
      if (event.key !== "Escape" || !this.detailsTarget.open) return
      event.preventDefault() // keep the popup itself open
      this.detailsTarget.open = false
      this.detailsTarget.querySelector("summary").focus()
    }
    document.addEventListener("click", this.closeOutside)
    this.element.addEventListener("keydown", this.closeOnEscape)
  }

  disconnect() {
    document.removeEventListener("click", this.closeOutside)
    this.element.removeEventListener("keydown", this.closeOnEscape)
  }

  update() {
    const picked = [...this.element.querySelectorAll("input[type=checkbox]:checked")].map((box) => box.value)
    this.summaryTarget.textContent = picked.length ? picked.join(", ") : this.summaryTarget.dataset.placeholder
  }
}

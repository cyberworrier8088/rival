import { Controller } from "@hotwired/stimulus"

// Opens and closes a native <dialog> as a modal. Set data-dialog-open-value
// to "true" to open it straight away (e.g. a form re-rendered with errors).
export default class extends Controller {
  static targets = ["dialog"]
  static values = { open: Boolean }

  connect() {
    if (this.openValue) this.open()
  }

  open() {
    if (this.dialogTarget.open) return
    this.dialogTarget.showModal()
    const firstInvalid = this.dialogTarget.querySelector("[aria-invalid=true]")
    if (firstInvalid) firstInvalid.focus()
  }

  close() {
    this.dialogTarget.close()
  }

  // A click on the dialog element itself (not its panel) is the backdrop.
  closeOnBackdrop(event) {
    if (event.target === this.dialogTarget) this.close()
  }
}

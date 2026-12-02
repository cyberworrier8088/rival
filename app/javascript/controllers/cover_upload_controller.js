import { Controller } from "@hotwired/stimulus"

// Previews the chosen cover image and catches the wrong type or size before
// uploading. The server checks again, from the file's actual bytes. When
// editing, the current cover shows until a new file is chosen.
export default class extends Controller {
  static targets = ["input", "drop", "preview", "prompt", "error"]

  connect() {
    this.currentCover = this.previewTarget.getAttribute("src")
  }

  disconnect() {
    this.#revoke()
  }

  preview() {
    const file = this.inputTarget.files[0]
    this.#revoke()
    this.#setError(null)

    if (!file) return this.#showPreview(null)

    const types = this.inputTarget.dataset.types.split(",")
    const maxSize = Number(this.inputTarget.dataset.maxSize)
    if (!types.includes(file.type)) return this.#reject("That file isn't a PNG, JPEG or WEBP image.")
    if (file.size > maxSize) return this.#reject(`That image is ${(file.size / 1048576).toFixed(1)} MB. The limit is ${Math.round(maxSize / 1048576)} MB.`)

    this.url = URL.createObjectURL(file)
    this.#showPreview(this.url)
  }

  #reject(message) {
    this.inputTarget.value = ""
    this.#showPreview(null)
    this.#setError(message)
  }

  #showPreview(url) {
    url ||= this.currentCover
    this.previewTarget.hidden = !url
    this.promptTarget.hidden = !!url
    this.dropTarget.classList.toggle("cover-drop--filled", !!url)
    if (url) this.previewTarget.src = url
    else this.previewTarget.removeAttribute("src")
  }

  #setError(message) {
    this.errorTarget.hidden = !message
    this.errorTarget.textContent = message || ""
    this.inputTarget.toggleAttribute("aria-invalid", !!message)
  }

  #revoke() {
    if (this.url) URL.revokeObjectURL(this.url)
    this.url = null
  }
}

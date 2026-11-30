import { Controller } from "@hotwired/stimulus"

// An older refresh must not cover a ladder the board already shows.
export default class extends Controller {
  connect() {
    this.keepNewer = this.keepNewer.bind(this)
    document.addEventListener("turbo:before-stream-render", this.keepNewer)
  }

  disconnect() {
    document.removeEventListener("turbo:before-stream-render", this.keepNewer)
  }

  keepNewer(event) {
    const stream = event.target
    if (!stream || stream.getAttribute("action") !== "replace") return

    const current = document.getElementById(stream.getAttribute("target"))
    const template = stream.querySelector("template")
    if (!current || !template || !template.content) return

    const incoming = template.content.querySelector("[data-board-version]")
    if (!incoming) return

    const shown = current.getAttribute("data-board-version")
    const next = incoming.getAttribute("data-board-version")
    if (shown && next && next < shown) event.preventDefault()
  }
}

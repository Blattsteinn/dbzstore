import { Controller } from "@hotwired/stimulus"

// Editors: shows "Unsaved changes" in the save bar once the form differs from
// how it loaded, and asks before leaving the page with unsaved edits.
export default class extends Controller {
  static targets = ["form", "state"]

  connect() {
    this.initial = this.snapshot()
    this.submitting = false
    this.onBeforeVisit = (event) => {
      if (this.dirty && !this.submitting && !window.confirm("Leave without saving? Your changes will be lost.")) {
        event.preventDefault()
      }
    }
    this.onBeforeUnload = (event) => {
      if (this.dirty && !this.submitting) event.preventDefault()
    }
    document.addEventListener("turbo:before-visit", this.onBeforeVisit)
    window.addEventListener("beforeunload", this.onBeforeUnload)
    this.update()
  }

  disconnect() {
    document.removeEventListener("turbo:before-visit", this.onBeforeVisit)
    window.removeEventListener("beforeunload", this.onBeforeUnload)
  }

  update() {
    this.dirty = this.snapshot() !== this.initial
    this.stateTargets.forEach((el) => { el.hidden = !this.dirty })
  }

  submitted() {
    this.submitting = true
  }

  snapshot() {
    const data = new FormData(this.formTarget)
    const pairs = []
    for (const [key, value] of data.entries()) {
      if (key === "authenticity_token") continue
      pairs.push([key, value instanceof File ? value.name : value])
    }
    return JSON.stringify(pairs)
  }
}

import { Controller } from "@hotwired/stimulus"

// Filters that apply on change (no Apply/Reset): selects and dates submit
// right away, search fields after a short pause. The form is a GET, so the
// filter state lives in the URL (back button and shared links work).
export default class extends Controller {
  connect() {
    // After a search re-render, Turbo focuses [autofocus]; put the caret at the end.
    const field = this.element.querySelector("input[autofocus]")
    if (field && document.activeElement === field) {
      field.setSelectionRange(field.value.length, field.value.length)
    }
  }

  disconnect() {
    clearTimeout(this.timeout)
  }

  submit() {
    clearTimeout(this.timeout)
    this.element.requestSubmit()
  }

  debounced() {
    clearTimeout(this.timeout)
    this.timeout = setTimeout(() => this.element.requestSubmit(), 350)
  }
}

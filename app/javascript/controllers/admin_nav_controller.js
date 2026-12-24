import { Controller } from "@hotwired/stimulus"

// Admin sidebar below 900px: the "Menu" button opens it over the content;
// outside click or Escape closes it.
export default class extends Controller {
  static targets = ["button", "sidebar"]

  connect() {
    this.onClick = (event) => {
      if (!this.isOpen) return
      if (this.sidebarTarget.contains(event.target) || this.buttonTarget.contains(event.target)) return
      event.preventDefault()
      event.stopPropagation()
      this.close()
    }
    this.onKey = (event) => { if (event.key === "Escape") this.close() }
    document.addEventListener("click", this.onClick, true)
    document.addEventListener("keydown", this.onKey)
  }

  disconnect() {
    document.removeEventListener("click", this.onClick, true)
    document.removeEventListener("keydown", this.onKey)
  }

  toggle() {
    this.isOpen ? this.close() : this.open()
  }

  open() {
    this.element.classList.add("is-nav-open")
    this.buttonTarget.setAttribute("aria-expanded", "true")
  }

  close() {
    this.element.classList.remove("is-nav-open")
    this.buttonTarget.setAttribute("aria-expanded", "false")
  }

  get isOpen() {
    return this.element.classList.contains("is-nav-open")
  }
}

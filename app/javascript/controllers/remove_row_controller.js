import { Controller } from "@hotwired/stimulus"

// Trash button for nested records (variants, codes, images, descriptions):
// ticks the hidden _destroy checkbox and strikes the row through until Save.
// Clicking again (Undo) keeps the row.
export default class extends Controller {
  static targets = ["flag", "button"]

  connect() {
    this.label = this.buttonTarget.getAttribute("aria-label")
    this.icon = this.buttonTarget.innerHTML
    this.render()
  }

  toggle(event) {
    event.preventDefault()
    event.stopPropagation()
    this.flagTarget.checked = !this.flagTarget.checked
    this.flagTarget.dispatchEvent(new Event("change", { bubbles: true }))
    this.render()
  }

  render() {
    const removed = this.flagTarget.checked
    this.element.classList.toggle("is-removed", removed)

    if (removed) {
      this.buttonTarget.textContent = "Undo"
      this.buttonTarget.classList.remove("ar-btn--icon")
      this.buttonTarget.setAttribute("aria-label", `Undo: ${this.label}`)
      this.buttonTarget.title = "Removed on save — click to keep"
    } else {
      this.buttonTarget.innerHTML = this.icon
      this.buttonTarget.classList.add("ar-btn--icon")
      this.buttonTarget.setAttribute("aria-label", this.label)
      this.buttonTarget.title = this.label
    }
  }
}

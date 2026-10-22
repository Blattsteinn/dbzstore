import { Controller } from "@hotwired/stimulus"

// Row "⋯" menus (<details class="ar-menu-wrap">): one open at a time, closed by
// an outside click or Escape.
export default class extends Controller {
  connect() {
    this.onClick = (event) => { if (!this.element.contains(event.target)) this.close() }
    this.onKey = (event) => {
      if (event.key !== "Escape" || !this.element.open) return
      this.close()
      this.element.querySelector("summary")?.focus()
    }
  }

  disconnect() {
    this.stopListening()
  }

  toggled() {
    if (this.element.open) {
      document.querySelectorAll("details.ar-menu-wrap[open]").forEach((menu) => {
        if (menu !== this.element) menu.open = false
      })
      document.addEventListener("click", this.onClick)
      document.addEventListener("keydown", this.onKey)
    } else {
      this.stopListening()
    }
  }

  close() {
    this.element.open = false
  }

  stopListening() {
    document.removeEventListener("click", this.onClick)
    document.removeEventListener("keydown", this.onKey)
  }
}

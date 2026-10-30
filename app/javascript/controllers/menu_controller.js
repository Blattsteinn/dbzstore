import { Controller } from "@hotwired/stimulus"

// Row "⋯" menus (<details class="ar-menu-wrap">): one open at a time, closed by
// an outside click, Escape, scroll or resize.
// The open menu is position: fixed next to its button, so the table wrapper's
// overflow (horizontal scroll) doesn't clip it.
export default class extends Controller {
  connect() {
    this.onClick = (event) => { if (!this.element.contains(event.target)) this.close() }
    this.onKey = (event) => {
      if (event.key !== "Escape" || !this.element.open) return
      this.close()
      this.element.querySelector("summary")?.focus()
    }
    this.onMove = () => this.close()
  }

  disconnect() {
    this.stopListening()
  }

  toggled() {
    if (this.element.open) {
      document.querySelectorAll("details.ar-menu-wrap[open]").forEach((menu) => {
        if (menu !== this.element) menu.open = false
      })
      this.place()
      document.addEventListener("click", this.onClick)
      document.addEventListener("keydown", this.onKey)
      window.addEventListener("scroll", this.onMove, true) // capture: also scrolling containers
      window.addEventListener("resize", this.onMove)
    } else {
      this.stopListening()
    }
  }

  close() {
    this.element.open = false
  }

  // Right-aligned under the button; flips above it when there's no room below.
  place() {
    const button = this.element.querySelector("summary")
    const menu = this.element.querySelector(".ar-menu")
    if (!button || !menu) return

    const gap = 4
    const margin = 8
    const anchor = button.getBoundingClientRect()
    const { offsetWidth: width, offsetHeight: height } = menu

    let top = anchor.bottom + gap
    if (top + height > window.innerHeight - margin && anchor.top - gap - height >= margin) {
      top = anchor.top - gap - height
    }
    const left = Math.min(Math.max(margin, anchor.right - width), window.innerWidth - width - margin)

    menu.classList.add("ar-menu--floating")
    menu.style.top = `${top}px`
    menu.style.left = `${left}px`
  }

  stopListening() {
    document.removeEventListener("click", this.onClick)
    document.removeEventListener("keydown", this.onKey)
    window.removeEventListener("scroll", this.onMove, true)
    window.removeEventListener("resize", this.onMove)
  }
}

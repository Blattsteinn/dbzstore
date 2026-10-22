import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// Tables: the whole row opens its record (tr[data-href]). Controls inside the
// row (links, the ⋯ menu, copy buttons) keep their own behaviour, and each row
// also has a real link for keyboard and middle-click users.
export default class extends Controller {
  open(event) {
    const row = event.target.closest("tr[data-href]")
    if (!row || !this.element.contains(row)) return
    if (event.target.closest("a, button, input, select, textarea, label, summary, details, form")) return
    if (window.getSelection()?.toString()) return

    if (event.metaKey || event.ctrlKey) {
      window.open(row.dataset.href, "_blank")
    } else {
      Turbo.visit(row.dataset.href)
    }
  }
}

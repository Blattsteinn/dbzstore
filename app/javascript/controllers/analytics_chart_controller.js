import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["tooltip"]

  show(event) {
    const point = event.target.closest("[data-chart-tooltip]")
    if (!point || !this.element.contains(point)) {
      this.hide()
      return
    }

    this.tooltipTarget.textContent = point.dataset.chartTooltip
    this.tooltipTarget.hidden = false
  }

  hide() {
    this.tooltipTarget.hidden = true
  }
}

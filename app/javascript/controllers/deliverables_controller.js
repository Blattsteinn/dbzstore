import { Controller } from "@hotwired/stimulus"

// Product editor: shows the per-variant serial fields and locks the stock inputs
// (stock = number of serials) while the deliverable type is "serial".
export default class extends Controller {
  static targets = ["select", "serialOnly", "stock"]

  toggle() {
    this.serialOnlyTargets.forEach((el) => this.applyTo(el))
    this.stockTargets.forEach((el) => this.applyTo(el))
  }

  // Variants added from the <template> after the type was switched.
  serialOnlyTargetConnected(el) { this.applyTo(el) }
  stockTargetConnected(el) { this.applyTo(el) }

  applyTo(el) {
    const serial = this.hasSelectTarget && this.selectTarget.value === "serial"
    if (el.dataset.deliverablesTarget === "stock") {
      el.readOnly = serial
    } else {
      el.hidden = !serial
    }
  }
}

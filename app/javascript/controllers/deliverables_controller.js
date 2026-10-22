import { Controller } from "@hotwired/stimulus"

// Product editor: while the deliverable type is "serial", each variant shows its
// codes (stock = number of codes, shown as text) and hides the stock input;
// static products get the stock input back.
export default class extends Controller {
  static targets = ["select", "serialOnly", "staticOnly"]

  toggle() {
    this.serialOnlyTargets.forEach((el) => this.applyTo(el))
    this.staticOnlyTargets.forEach((el) => this.applyTo(el))
  }

  // Variants added from the <template> after the type was switched.
  serialOnlyTargetConnected(el) { this.applyTo(el) }
  staticOnlyTargetConnected(el) { this.applyTo(el) }

  applyTo(el) {
    const serial = this.hasSelectTarget && this.selectTarget.value === "serial"
    el.hidden = el.dataset.deliverablesTarget === "serialOnly" ? !serial : serial
  }
}

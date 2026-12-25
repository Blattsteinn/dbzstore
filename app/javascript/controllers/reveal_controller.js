import { Controller } from "@hotwired/stimulus"

// Shows a notice only once a field moves away from its saved value (game slug
// rename, product game change), instead of a permanent warning. With a match value,
// shows it only while the field has that value (expense category).
export default class extends Controller {
  static targets = ["source", "notice"]
  static values = { original: String, match: String }

  connect() {
    this.check()
  }

  check() {
    const value = this.hasSourceTarget ? this.sourceTarget.value : this.originalValue
    const shown = this.hasMatchValue ? value === this.matchValue : value !== this.originalValue
    this.noticeTargets.forEach((el) => { el.hidden = !shown })
  }
}

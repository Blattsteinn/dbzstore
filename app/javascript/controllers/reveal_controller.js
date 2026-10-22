import { Controller } from "@hotwired/stimulus"

// Shows a notice only once a field moves away from its saved value (game slug
// rename, product game change), instead of a permanent warning.
export default class extends Controller {
  static targets = ["source", "notice"]
  static values = { original: String }

  connect() {
    this.check()
  }

  check() {
    const changed = this.hasSourceTarget && this.sourceTarget.value !== this.originalValue
    this.noticeTargets.forEach((el) => { el.hidden = !changed })
  }
}

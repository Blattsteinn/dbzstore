import { Controller } from "@hotwired/stimulus"

// Game page festival countdown: ticks the server-rendered days/hours/min/sec
// every second until `endsAt`, then hides the whole timer.
export default class extends Controller {
  static targets = ["days", "hours", "minutes", "seconds"]
  static values = { endsAt: String }

  connect() {
    this.end = Date.parse(this.endsAtValue)
    this.tick()
    this.timer = setInterval(() => this.tick(), 1000)
  }

  disconnect() {
    clearInterval(this.timer)
  }

  tick() {
    const left = Math.max(0, Math.floor((this.end - Date.now()) / 1000))
    if (Number.isNaN(left) || left === 0) {
      this.element.hidden = true
      clearInterval(this.timer)
      return
    }

    const pad = (value) => String(value).padStart(2, "0")
    this.daysTarget.textContent = pad(Math.floor(left / 86400))
    this.hoursTarget.textContent = pad(Math.floor(left / 3600) % 24)
    this.minutesTarget.textContent = pad(Math.floor(left / 60) % 60)
    this.secondsTarget.textContent = pad(left % 60)
  }
}

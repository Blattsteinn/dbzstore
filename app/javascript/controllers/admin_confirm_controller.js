import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// Admin shell: replaces Turbo's window.confirm with the ConfirmDialog. The
// data-turbo-confirm text is the title ("Delete “Perfect”?"); the submitter's
// data-confirm-body / data-confirm-button fill the body and the danger button.
export default class extends Controller {
  static targets = ["dialog", "title", "body", "confirm"]

  connect() {
    const ask = (message, element, submitter) => this.ask(message, submitter || element)

    if (Turbo.config?.forms) {
      this.previous = Turbo.config.forms.confirm
      Turbo.config.forms.confirm = ask
    } else {
      Turbo.setConfirmMethod(ask)
    }
  }

  disconnect() {
    if (Turbo.config?.forms) Turbo.config.forms.confirm = this.previous
  }

  ask(message, source) {
    const data = source?.dataset || {}

    this.titleTarget.textContent = message
    this.bodyTarget.textContent = data.confirmBody || ""
    this.bodyTarget.hidden = !data.confirmBody
    this.confirmTarget.textContent = data.confirmButton || "Delete"
    this.dialogTarget.returnValue = ""
    this.dialogTarget.showModal()

    return new Promise((resolve) => {
      this.dialogTarget.addEventListener("close", () => {
        resolve(this.dialogTarget.returnValue === "confirm")
      }, { once: true })
    })
  }
}

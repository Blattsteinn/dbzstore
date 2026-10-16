import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["title", "price"]

  connect() {
    this.updateSelected()
  }

  select(event) {
    if (!event.target.matches(".hero-variant-radio")) return

    this.updateSelected()
    this.element.open = false
    this.element.querySelector("summary").focus()
  }

  updateSelected() {
    const selected = this.element.querySelector(".hero-variant-radio:checked")
    if (!selected) {
      this.titleTarget.textContent = "Select variant"
      this.priceTarget.textContent = ""
      this.element.removeAttribute("data-selected")
      return
    }

    const option = selected.closest(".hero-variant-option")
    this.titleTarget.textContent = option.querySelector(".v-name").textContent.trim()
    // Copy the option's split euros/cents markup (rendered by split_euro / discount_controller).
    const source = option.querySelector(".hero-variant-price-discounted:not([hidden])") ||
      option.querySelector(".hero-variant-price")
    this.priceTarget.replaceChildren(...Array.from(source.childNodes, (node) => node.cloneNode(true)))
    this.element.dataset.selected = "true"
  }
}

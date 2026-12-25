import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["input", "status", "button"]

  async apply(event) {
    event.preventDefault() // stop the browser from navigating

    const code = this.inputTarget.value.trim()
    if (!code) return

    // Show feedback while we wait for the server to respond
    this.setStatus("Checking code…", "loading")
    this.setBusy(true)

    // Tell the server which game we're on so it can reject codes locked to
    // another game.
    const params = new URLSearchParams({ code })
    const game = this.element.dataset.discountGame
    if (game) params.set("game", game)
    const product = this.element.dataset.discountProduct
    if (product) params.set("product", product)

    let response
    try {
      // Ask the server in the background (same URL your form would have used)
      response = await fetch(`${this.element.action}?${params}`, {
        headers: { "Accept": "application/json" }
      })
    } catch {
      this.setStatus("Couldn't reach the server. Please try again.", "error")
      this.setBusy(false)
      return
    }

    if (!response.ok) {            // 429/403 -> throttled
      this.setStatus("Too many attempts. Try again later.", "error")
      this.setBusy(false)
      return
    }

    const data = await response.json()

    if (data.valid) {
      this.setStatus(`Code activated. ${data.percentage}% off applied.`, "success")
      // (a) write the code into the ORDER form's hidden field
      document.querySelector('.hero-purchase-form [name="code"]').value = code
      // (b) update the displayed prices
      this.applyPercentage(data.percentage)
      // (c) lock the code in
      this.setBusy(true)
    } else {
      this.setStatus(data.on_sale ? "Discount codes can't be used on products on sale." : "Invalid code", "error")
      this.setBusy(false)
    }
  }

  setStatus(message, kind) {
    this.statusTarget.textContent = message
    this.statusTarget.classList.remove('success', 'error', 'loading')
    this.statusTarget.classList.add(kind)
  }

  setBusy(busy) {
    this.inputTarget.disabled = busy
    this.buttonTarget.disabled = busy
  }

  applyPercentage(percentage) {
    document.querySelectorAll('.hero-variant-option[data-price]').forEach((option) => {
      const base = parseFloat(option.dataset.price)
      const discounted = base * (100 - percentage) / 100

      option.classList.add('is-discounted')
      const priceEl = option.querySelector('.hero-variant-price-discounted')
      priceEl.hidden = false
      priceEl.replaceChildren(...this.splitEuro(discounted))
    })
    document.querySelector('.hero-variant-picker')?.dispatchEvent(new Event('variant-prices-updated'))
  }

  // Same markup as ProductsHelper#split_euro: big euros, small raised € and cents.
  splitEuro(amount) {
    const [euros, cents] = amount.toFixed(2).split('.')
    const part = (text, className) => Object.assign(document.createElement('span'), { className, textContent: text })
    return [part('€', 'ev-cur'), Number(euros).toLocaleString('en-US'), part('.' + cents, 'ev-ct')]
  }
}

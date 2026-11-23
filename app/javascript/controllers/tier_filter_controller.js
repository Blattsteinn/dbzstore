import { Controller } from "@hotwired/stimulus"

// Game page tier filter: the hero's tier bar and the chips above the cards
// (All / Epic / Rare / Common) are both `chip` targets. Every card is rendered
// server-side inside its tier group; this just toggles `hidden` on cards and
// groups instead of reloading the page. The chips stay real links so ?tier=
// still works without JS.
export default class extends Controller {
  static targets = ["chip", "card", "group", "heading", "count", "empty"]

  select(event) {
    // Let modified clicks (new tab, etc.) behave like normal links
    if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey || event.button > 0) return
    event.preventDefault()

    const tier = event.params.tier || ""
    let shown = 0

    this.cardTargets.forEach((card) => {
      const match = !tier || card.dataset.tier === tier
      card.hidden = !match
      if (match) shown++
    })

    this.groupTargets.forEach((group) => {
      group.hidden = Boolean(tier) && group.dataset.tier !== tier
    })

    this.chipTargets.forEach((chip) => {
      const active = (chip.dataset.tierFilterTierParam || "") === tier
      chip.classList.toggle("is-active", active)
      if (active) chip.setAttribute("aria-current", "page")
      else chip.removeAttribute("aria-current")
    })

    if (this.hasHeadingTarget) {
      this.headingTarget.textContent = tier ? `${tier[0].toUpperCase()}${tier.slice(1)} accounts` : "All accounts"
    }
    if (this.hasCountTarget) this.countTarget.textContent = `${shown} ${shown === 1 ? "account" : "accounts"}`
    if (this.hasEmptyTarget) this.emptyTarget.hidden = shown > 0

    // Keep the URL shareable without adding history entries; pass Turbo's
    // state through so back/forward restoration still works.
    const url = new URL(window.location.href)
    if (tier) url.searchParams.set("tier", tier)
    else url.searchParams.delete("tier")
    url.hash = ""
    history.replaceState(history.state, "", url)
  }
}

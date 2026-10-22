import { Controller } from "@hotwired/stimulus"

// Products "Reorder" mode: drag rows by their grip (or focus the grip and use
// the arrow keys); each row's hidden priorities[id] input is renumbered 1…n.
export default class extends Controller {
  static targets = ["item", "position", "input", "save"]

  connect() {
    this.renumber()
    this.saveTarget.disabled = true
  }

  start(event) {
    this.dragged = event.currentTarget
    this.dragged.classList.add("is-dragging")
    event.dataTransfer.effectAllowed = "move"
    event.dataTransfer.setData("text/plain", "")
  }

  over(event) {
    event.preventDefault()
    const item = event.currentTarget
    if (item === this.dragged) return
    this.itemTargets.forEach((el) => el.classList.toggle("is-over", el === item))
  }

  drop(event) {
    event.preventDefault()
    const item = event.currentTarget
    if (!this.dragged || item === this.dragged) return
    const items = this.itemTargets
    const before = items.indexOf(this.dragged) > items.indexOf(item)
    item.parentNode.insertBefore(this.dragged, before ? item : item.nextSibling)
    this.changed()
  }

  end() {
    this.dragged?.classList.remove("is-dragging")
    this.itemTargets.forEach((el) => el.classList.remove("is-over"))
    this.dragged = null
  }

  key(event) {
    if (event.key !== "ArrowUp" && event.key !== "ArrowDown") return
    event.preventDefault()
    const item = event.currentTarget.closest("[data-sortable-target='item']")
    const sibling = event.key === "ArrowUp" ? item.previousElementSibling : item.nextElementSibling
    if (!sibling) return
    item.parentNode.insertBefore(item, event.key === "ArrowUp" ? sibling : sibling.nextSibling)
    event.currentTarget.focus()
    this.changed()
  }

  changed() {
    this.renumber()
    this.saveTarget.disabled = false
  }

  renumber() {
    this.itemTargets.forEach((item, index) => {
      item.querySelector("[data-sortable-target='position']").textContent = index + 1
      item.querySelector("[data-sortable-target='input']").value = index + 1
    })
  }
}

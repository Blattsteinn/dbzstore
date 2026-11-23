import { Controller } from "@hotwired/stimulus"

// Game editor › Hero roster: pick the part of a (larger) image a slot shows.
// The viewport is a fixed 3:4 frame; drag the image (or use the arrow keys) to
// pan and the slider to zoom. What's inside the frame is written to the hidden
// crop fields as fractions (0–1) of the original image, so the server keeps
// the original and can cut any crop from it (RosterSlot#portrait).
//
// Positioning goes through element.style (CSSOM), which the CSP allows —
// unlike style="" attributes in the markup.
export default class extends Controller {
  static targets = ["viewport", "image", "zoom", "file", "x", "y", "w", "h", "empty"]

  static MAX_ZOOM = 4
  static KEY_STEP = 10

  connect() {
    this.zoom = 1
    this.offset = { x: 0, y: 0 }
    if (this.imageTarget.getAttribute("src")) this.whenLoaded(() => this.restore())
  }

  // A new file: show it in the frame and start from the centred, widest crop.
  pick() {
    const file = this.fileTarget.files[0]
    if (!file || !file.type.startsWith("image/")) return

    // data: URL (img-src allows data:, not blob:)
    const reader = new FileReader()
    reader.onload = () => {
      this.imageTarget.src = reader.result
      this.whenLoaded(() => {
        this.zoom = 1
        this.offset = null // centre
        this.show()
        this.layout()
        this.write()
      })
    }
    reader.readAsDataURL(file)
  }

  zoomed() {
    if (!this.ready) return
    const center = this.centerPoint()
    this.zoom = Number(this.zoomTarget.value)
    this.layout(center)
    this.write()
  }

  // ---- Dragging ----

  grab(event) {
    if (!this.ready || event.button > 0) return
    event.preventDefault()
    this.viewportTarget.setPointerCapture(event.pointerId)
    this.drag = { x: event.clientX, y: event.clientY, offset: { ...this.offset } }
    this.viewportTarget.classList.add("is-dragging")
  }

  move(event) {
    if (!this.drag) return
    this.offset = {
      x: this.drag.offset.x + event.clientX - this.drag.x,
      y: this.drag.offset.y + event.clientY - this.drag.y
    }
    this.layout()
  }

  release(event) {
    if (!this.drag) return
    this.drag = null
    this.viewportTarget.classList.remove("is-dragging")
    if (this.viewportTarget.hasPointerCapture(event.pointerId)) this.viewportTarget.releasePointerCapture(event.pointerId)
    this.write()
  }

  nudge(event) {
    const moves = { ArrowLeft: [1, 0], ArrowRight: [-1, 0], ArrowUp: [0, 1], ArrowDown: [0, -1] }
    const step = moves[event.key]
    if (!this.ready || !step) return
    event.preventDefault()
    const size = this.constructor.KEY_STEP
    this.offset = { x: this.offset.x + step[0] * size, y: this.offset.y + step[1] * size }
    this.layout()
    this.write()
  }

  // ---- Geometry ----

  get ready() {
    return this.imageTarget.naturalWidth > 0 && !this.imageTarget.hidden
  }

  frame() {
    return { width: this.viewportTarget.clientWidth, height: this.viewportTarget.clientHeight }
  }

  // Smallest scale at which the image still covers the whole frame.
  baseScale() {
    const { width, height } = this.frame()
    return Math.max(width / this.imageTarget.naturalWidth, height / this.imageTarget.naturalHeight)
  }

  scale() {
    return this.baseScale() * this.zoom
  }

  // Image point (in natural pixels) under the frame's centre, to zoom around it.
  centerPoint() {
    const { width, height } = this.frame()
    const scale = this.scale()
    return { x: (width / 2 - this.offset.x) / scale, y: (height / 2 - this.offset.y) / scale }
  }

  layout(center = null) {
    const { width, height } = this.frame()
    const scale = this.scale()
    const shown = { width: this.imageTarget.naturalWidth * scale, height: this.imageTarget.naturalHeight * scale }

    if (center) this.offset = { x: width / 2 - center.x * scale, y: height / 2 - center.y * scale }
    if (!this.offset) this.offset = { x: (width - shown.width) / 2, y: (height - shown.height) / 2 }

    // Keep the frame covered: no empty edges.
    this.offset = {
      x: Math.min(0, Math.max(width - shown.width, this.offset.x)),
      y: Math.min(0, Math.max(height - shown.height, this.offset.y))
    }

    const style = this.imageTarget.style
    style.width = `${shown.width}px`
    style.height = `${shown.height}px`
    style.transform = `translate(${this.offset.x}px, ${this.offset.y}px)`
    this.zoomTarget.value = this.zoom
  }

  write() {
    const { width, height } = this.frame()
    const shownWidth = this.imageTarget.naturalWidth * this.scale()
    const shownHeight = this.imageTarget.naturalHeight * this.scale()
    const round = (value) => Math.min(1, Math.max(0, value)).toFixed(5)

    this.xTarget.value = round(-this.offset.x / shownWidth)
    this.yTarget.value = round(-this.offset.y / shownHeight)
    this.wTarget.value = round(width / shownWidth)
    this.hTarget.value = round(height / shownHeight)
    this.element.dispatchEvent(new Event("input", { bubbles: true })) // dirty-form style listeners
  }

  // Saved art: rebuild zoom + offset from the stored fractions (or centre it).
  restore() {
    this.show()
    const w = parseFloat(this.wTarget.value)
    if (w > 0) {
      const { width } = this.frame()
      this.zoom = Math.min(this.constructor.MAX_ZOOM, Math.max(1, width / (w * this.imageTarget.naturalWidth) / this.baseScale()))
      const scale = this.scale()
      this.offset = {
        x: -parseFloat(this.xTarget.value) * this.imageTarget.naturalWidth * scale,
        y: -parseFloat(this.yTarget.value) * this.imageTarget.naturalHeight * scale
      }
    } else {
      this.offset = null
    }
    this.layout()
  }

  show() {
    this.imageTarget.hidden = false
    this.zoomTarget.disabled = false
    this.viewportTarget.tabIndex = 0
    if (this.hasEmptyTarget) this.emptyTarget.hidden = true
  }

  whenLoaded(callback) {
    if (this.imageTarget.complete && this.imageTarget.naturalWidth > 0) callback()
    else this.imageTarget.addEventListener("load", callback, { once: true })
  }
}

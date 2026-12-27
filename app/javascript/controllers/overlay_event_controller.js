import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    const ageMs = Math.max(0, parseFloat(this.element.dataset.overlayEventAgeMs || "0"))
    const durationMs = Math.max(1, parseFloat(this.element.dataset.overlayEventDurationMs || "2800"))
    const remaining = durationMs - ageMs

    if (remaining <= 0) {
      this.element.classList.add("hidden")
      return
    }

    const pill = this.element.querySelector("[data-overlay-event-pill]") || this.element
    pill.style.animationName = "overlay-event-pop"
    pill.style.animationDuration = `${durationMs}ms`
    pill.style.animationTimingFunction = "linear"
    pill.style.animationFillMode = "both"
    pill.style.animationDelay = `-${ageMs}ms`

    this.hideTimer = setTimeout(() => {
      this.element.classList.add("hidden")
    }, remaining)
  }

  disconnect() {
    clearTimeout(this.hideTimer)
  }
}

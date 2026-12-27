import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    const ageMs = Math.max(0, parseFloat(this.element.dataset.overlayAnimationAgeMs || "0"))
    const durationMs = Math.max(1, parseFloat(this.element.dataset.overlayAnimationDurationMs || "2800"))
    const animationName = this.element.dataset.overlayAnimationName || "overlay-event-pop"
    const remaining = durationMs - ageMs

    if (remaining <= 0) {
      this.element.classList.add("hidden")
      return
    }

    const target = this.element.querySelector("[data-overlay-animation-target]") || this.element
    target.style.animationName = animationName
    target.style.animationDuration = `${durationMs}ms`
    target.style.animationTimingFunction = "linear"
    target.style.animationFillMode = "both"
    target.style.animationDelay = `-${ageMs}ms`

    this.hideTimer = setTimeout(() => {
      this.element.classList.add("hidden")
    }, remaining)
  }

  disconnect() {
    clearTimeout(this.hideTimer)
  }
}

import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = [
    "video", "overlay", "playButton", "playIcon", "pauseIcon",
    "seek", "time", "volumeIcon", "mutedIcon"
  ]
  static values = { duration: Number }

  connect() {
    this.duration = this.durationValue > 0 ? this.durationValue : 0
    this.updateTime()
    this.updateVolumeIcons()
    this.paused()
  }

  disconnect() {
    this.videoTarget.pause()
  }

  get video() {
    return this.videoTarget
  }

  toggle() {
    if (this.video.paused) {
      this.video.play().catch(() => {})
    } else {
      this.video.pause()
    }
  }

  playing() {
    this.overlayTarget.classList.add("hidden")
    this.playIconTarget.classList.add("hidden")
    this.pauseIconTarget.classList.remove("hidden")
    this.playButtonTarget.setAttribute("aria-label", "Pause")
  }

  paused() {
    this.overlayTarget.classList.remove("hidden")
    this.playIconTarget.classList.remove("hidden")
    this.pauseIconTarget.classList.add("hidden")
    this.playButtonTarget.setAttribute("aria-label", "Play")
    this.updateTime()
  }

  ended() {
    this.paused()
  }

  metadata() {
    if (Number.isFinite(this.video.duration) && this.video.duration > 0) {
      this.duration = this.video.duration
      this.seekTarget.max = this.duration
    }
    this.updateTime()
  }

  progress() {
    if (this.duration > 0 && document.activeElement !== this.seekTarget) {
      this.seekTarget.value = this.video.currentTime
    }
    this.updateTime()
  }

  seek() {
    const seconds = parseFloat(this.seekTarget.value)
    if (Number.isFinite(seconds)) {
      this.video.currentTime = seconds
      this.updateTime()
    }
  }

  toggleMute() {
    this.video.muted = !this.video.muted
    this.updateVolumeIcons()
  }

  volumeChanged() {
    this.updateVolumeIcons()
  }

  updateVolumeIcons() {
    const muted = this.video.muted || this.video.volume === 0
    this.volumeIconTarget.classList.toggle("hidden", muted)
    this.mutedIconTarget.classList.toggle("hidden", !muted)
  }

  fullscreen() {
    if (document.fullscreenElement) {
      document.exitFullscreen()
    } else if (this.element.requestFullscreen) {
      this.element.requestFullscreen().catch(() => {})
    } else if (this.video.webkitEnterFullscreen) {
      this.video.webkitEnterFullscreen()
    }
  }

  updateTime() {
    const current = Number.isFinite(this.video.currentTime) ? this.video.currentTime : 0
    const duration = this.duration > 0 ? this.duration : 0
    this.timeTarget.textContent = `${this.formatTime(current)} / ${this.formatTime(duration)}`
  }

  formatTime(seconds) {
    const total = Math.max(0, Math.floor(seconds || 0))
    const hours = Math.floor(total / 3600)
    const minutes = Math.floor((total % 3600) / 60)
    const secs = total % 60
    if (hours > 0) {
      return `${hours}:${String(minutes).padStart(2, "0")}:${String(secs).padStart(2, "0")}`
    }
    return `${minutes}:${String(secs).padStart(2, "0")}`
  }
}

import QtQuick
import "kit"

Canvas {
  required property string part
  required property string kind
  readonly property color ink: FoamyPalette.text
  onInkChanged: requestPaint()
  onPartChanged: requestPaint()
  onKindChanged: requestPaint()
  onVisibleChanged: if (visible)
    requestPaint()

  function bud(ctx, flip) {
    ctx.save()
    if (flip) {
      ctx.translate(40, 0)
      ctx.scale(-1, 1)
    }
    ctx.beginPath()
    ctx.moveTo(12, 22)
    ctx.bezierCurveTo(4, 18, 6, 5, 16, 4)
    ctx.bezierCurveTo(24, 3, 29, 8, 28, 15)
    ctx.quadraticCurveTo(27, 22, 20, 23)
    ctx.lineTo(18, kind === "pro" ? 32 : 36)
    ctx.bezierCurveTo(17, 37, 10, 36, 11, 31)
    ctx.closePath()
    ctx.fill()
    ctx.stroke()
    if (kind === "pro") {
      ctx.beginPath()
      ctx.moveTo(28, 12)
      ctx.bezierCurveTo(36, 12, 35, 25, 31, 25)
      ctx.lineTo(24, 22)
      ctx.stroke()
    }
    ctx.beginPath()
    ctx.moveTo(13, 13)
    ctx.quadraticCurveTo(14, 10, 18, 10)
    ctx.lineWidth = 3
    ctx.stroke()
    ctx.lineWidth = 1.5
    ctx.beginPath()
    ctx.moveTo(12, 30)
    ctx.lineTo(18, 31)
    ctx.stroke()
    ctx.restore()
  }
  function headphones(ctx) {
    ctx.beginPath()
    ctx.moveTo(5, 21)
    ctx.bezierCurveTo(2, -2, 38, -2, 35, 21)
    ctx.stroke()
    for (const left of [4, 26]) {
      ctx.beginPath()
      ctx.roundedRect(left, 18, 10, 17, 4, 4)
      ctx.fill()
      ctx.stroke()
    }
  }
  function chargingCase(ctx) {
    ctx.beginPath()
    ctx.roundedRect(2, 7, 36, 27, 8, 8)
    ctx.fill()
    ctx.stroke()
    ctx.beginPath()
    ctx.moveTo(3, 16)
    ctx.lineTo(37, 16)
    ctx.stroke()
    ctx.beginPath()
    ctx.arc(20, 22, 1.5, 0, Math.PI * 2)
    ctx.fillStyle = ink
    ctx.fill()
  }
  onPaint: {
    const ctx = getContext("2d")
    ctx.reset()
    ctx.scale(width / 40, height / 40)
    ctx.strokeStyle = ink
    ctx.fillStyle = Qt.alpha(ink, 0.09)
    ctx.lineWidth = 2
    ctx.lineCap = "round"
    ctx.lineJoin = "round"
    if (kind === "max") {
      headphones(ctx)
    } else if (part === "case") {
      chargingCase(ctx)
    } else {
      bud(ctx, part === "right")
    }
  }
}

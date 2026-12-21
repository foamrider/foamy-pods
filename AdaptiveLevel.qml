import QtQuick
import QtQuick.Layouts
import qs.Ui
import "kit"

Column {
  id: root

  required property int level
  required property bool hasCursor
  required property bool byKeys
  signal pointed(point at)
  signal changed(string key, string value)

  function stepBy(direction) {
    if (enabled && visible)
      changed("adaptive_level", String(Math.max(0, Math.min(100, level + direction * 5))))
  }

  RowLayout {
    width: parent.width
    Text {
      id: caption
      Layout.fillWidth: true
      text: FoamyI18n.t("Adaptive noise level")
      horizontalAlignment: Text.AlignLeft
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      font.family: FoamyStyle.fontFamily
      font.pixelSize: FoamyStyle.font.body
      color: FoamyPalette.secondaryText
    }
    Text {
      text: FoamyI18n.t("%1%", track.dragging ? track.liveValue : root.level)
      textFormat: Text.PlainText
      font.family: FoamyStyle.monoFamily
      font.pixelSize: FoamyStyle.font.body
      color: FoamyPalette.text
    }
  }
  PanelSlider {
    id: track
    objectName: "adaptive_level"
    width: parent.width
    value: root.level
    maximum: 100
    integer: true
    step: 5
    fillColor: root.hasCursor ? FoamyPalette.accent : FoamyPalette.secondaryText
    trackColor: FoamyPalette.divider
    knobColor: root.hasCursor ? FoamyPalette.accent : FoamyPalette.text
    knobSize: FoamyStyle.iconSize
    Rectangle {
      visible: root.hasCursor
      width: track.knobSize + FoamyStyle.gap
      height: width
      radius: width / 2
      x: track.trackX(track.progress) - width / 2
      anchors.verticalCenter: parent.verticalCenter
      color: "transparent"
      border.color: FoamyPalette.accent
      border.width: FoamyStyle.gapTiny
    }
    onReleased: next => {
      liveValue = value
      if (root.enabled && root.visible)
        root.changed("adaptive_level", String(next))
    }
    Accessible.role: Accessible.Slider
    Accessible.name: caption.text
    Accessible.onIncreaseAction: root.stepBy(1)
    Accessible.onDecreaseAction: root.stepBy(-1)
    HoverHandler {
      onHoveredChanged: if (hovered)
        root.pointed(point.scenePosition)
      onPointChanged: if (hovered && (!root.hasCursor || root.byKeys))
        root.pointed(point.scenePosition)
    }
  }
}

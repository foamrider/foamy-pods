pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import "kit"

Row {
  id: root

  required property var device
  spacing: FoamyStyle.gap
  Repeater {
    id: cells
    model: root.device ? root.device.batteries.length : 0
    Column {
      id: cell
      required property int index
      readonly property var modelData: root.device.batteries[index]
      readonly property color tone: modelData.low ? FoamyPalette.warning : modelData.charging ? FoamyPalette.success : FoamyPalette.accent
      readonly property string status: {
        if (modelData.part === "case" && root.device.lid)
          return root.device.lid
        if (modelData.charging)
          return "Charging"
        if (modelData.worn && root.device.connected)
          return "In ear"
        return ""
      }
      width: (root.width - root.spacing * (cells.count - 1)) / Math.max(1, cells.count)
      spacing: FoamyStyle.gapSmall

      PodDrawing {
        anchors.horizontalCenter: parent.horizontalCenter
        width: Style.space(38)
        height: width
        part: cell.modelData.part
        kind: root.device.kind
      }
      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: FoamyStyle.gapSmall
        FoamyIcon {
          anchors.verticalCenter: parent.verticalCenter
          visible: cell.modelData.charging
          name: "zap"
          color: FoamyPalette.onSurface(cell.tone, FoamyPalette.bandFill)
        }
        Text {
          text: cell.modelData.level === null ? "—" : FoamyI18n.t("%1%", cell.modelData.level)
          textFormat: Text.PlainText
          font.family: FoamyStyle.fontFamily
          font.pixelSize: FoamyStyle.font.heading
          font.weight: Font.DemiBold
          color: cell.modelData.low ? FoamyPalette.onSurface(cell.tone, FoamyPalette.bandFill) : FoamyPalette.text
        }
      }
      Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(Style.space(72), parent.width * 0.8)
        height: FoamyStyle.gapSmall
        color: FoamyPalette.divider
        radius: FoamyStyle.pillRadius(height)
        Rectangle {
          anchors.left: parent.left
          height: parent.height
          width: parent.width * (cell.modelData.level || 0) / 100
          radius: parent.radius
          color: cell.tone
        }
      }
      Text {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        text: {
          const part = FoamyI18n.t(cell.modelData.label)
          if (!cell.status)
            return part
          const status = FoamyI18n.t(cell.status)
          return root.width < FoamyStyle.controlHeight * 9 ? part + "\n" + status : FoamyI18n.t("%1 · %2", [part, status])
        }
        wrapMode: Text.Wrap
        font.family: FoamyStyle.fontFamily
        font.pixelSize: FoamyStyle.font.bodySmall
        color: FoamyPalette.secondaryText
      }
    }
  }
}

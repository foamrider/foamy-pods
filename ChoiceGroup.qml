pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "kit"

Column {
  id: group

  required property string title
  required property string setting
  required property string selection
  required property var choices
  required property string cursorKey
  required property bool byKeys
  property bool withIcons: false
  readonly property var stops: choices.map(option => setting + "/" + option.value)
  signal pointed(string key)
  signal chosen(string key, string value)

  visible: choices.length > 0
  spacing: FoamyStyle.gap
  function itemFor(key) {
    return tiles.itemAt(stops.indexOf(key))
  }
  function activate(key) {
    const index = stops.indexOf(key)
    if (index >= 0 && enabled)
      chosen(setting, choices[index].value)
  }

  Text {
    width: parent.width
    text: group.title
    horizontalAlignment: Text.AlignLeft
    wrapMode: Text.Wrap
    textFormat: Text.PlainText
    font.family: FoamyStyle.fontFamily
    font.pixelSize: FoamyStyle.font.body
    font.weight: Font.DemiBold
    color: FoamyPalette.secondaryText
  }
  GridLayout {
    id: layout
    width: parent.width
    columns: width < FoamyStyle.controlHeight * 9 ? 1 : group.withIcons ? 2 : Math.max(1, group.choices.length)
    columnSpacing: FoamyStyle.gapSmall
    rowSpacing: columnSpacing
    uniformCellWidths: true
    uniformCellHeights: true

    Repeater {
      id: tiles
      model: group.choices.length
      FoamyCursorSurface {
        id: tile
        required property int index
        readonly property var option: group.choices[index]
        readonly property string key: group.stops[index] || ""
        objectName: key
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1
        implicitHeight: Math.max(FoamyStyle.rowHeight, contents.implicitHeight + FoamyStyle.gapLarge)
        current: !!option && option.value === group.selection
        hasCursor: group.cursorKey === key
        byKeys: group.byKeys
        onHovered: group.pointed(key)
        onClicked: group.activate(key)

        Accessible.role: Accessible.RadioButton
        Accessible.name: group.title + " " + caption.text
        Accessible.checkable: true
        Accessible.checked: current
        Accessible.onPressAction: group.activate(key)

        RowLayout {
          id: contents
          anchors.centerIn: parent
          width: Math.max(0, tile.width - FoamyStyle.rowPadding * 2)
          spacing: FoamyStyle.gap
          FoamyIcon {
            visible: group.withIcons
            name: tile.option && tile.option.icon || "check"
            color: FoamyPalette.secondaryText
            Layout.preferredWidth: FoamyStyle.iconSize
            Layout.preferredHeight: FoamyStyle.iconSize
          }
          Text {
            id: caption
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            horizontalAlignment: group.withIcons ? Text.AlignLeft : Text.AlignHCenter
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            text: tile.option ? FoamyI18n.t(tile.option.label) : ""
            color: FoamyPalette.text
            font.family: FoamyStyle.fontFamily
            font.pixelSize: FoamyStyle.font.subtitle
            font.weight: tile.current ? Font.DemiBold : Font.Normal
          }
          FoamyIcon {
            visible: tile.current
            name: "check"
            color: FoamyPalette.onSurface(FoamyPalette.accent, Qt.tint(FoamyPalette.background, FoamyPalette.selectedFill))
            Layout.preferredWidth: FoamyStyle.iconSize
            Layout.preferredHeight: FoamyStyle.iconSize
          }
        }
      }
    }
  }
}

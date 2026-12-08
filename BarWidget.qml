import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "netspeed"

  readonly property bool showUpload: boolSetting("showUpload", true)
  readonly property bool bits: boolSetting("bits", false)

  // shell.json and `omarchy bar set` may hand booleans over as strings.
  function boolSetting(name, fallback) {
    var value = setting(name, fallback)
    if (typeof value === "string") return value.toLowerCase() === "true"
    return value === true
  }

  // Counters from /proc/net/dev, and the rates worked out between samples.
  property var prevRx: -1
  property var prevTx: -1
  property var prevAt: 0
  property real rxRate: 0
  property real txRate: 0
  property var interfaces: []

  readonly property string ifaceLabel: interfaces.length > 0
    ? interfaces.join(", ")
    : strings.t("popup.allInterfaces")

  property bool popupOpen: false
  function close() { popupOpen = false }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // The default route's interfaces are the path to the internet. Falling back
  // to every non-loopback interface covers IPv6-only and routed networks.
  function defaultInterfaces(raw) {
    var names = []
    var lines = String(raw || "").split("\n")
    for (var i = 1; i < lines.length; i++) {
      var line = lines[i].trim()
      if (!line) continue
      var fields = line.split(/\s+/)
      if (fields.length < 8) continue
      if (fields[1] !== "00000000") continue
      var flags = parseInt(fields[3], 16)
      if (isNaN(flags) || !(flags & 0x0001)) continue
      if (names.indexOf(fields[0]) === -1) names.push(fields[0])
    }
    return names
  }

  function sample() {
    var text = devFile.text()
    if (!text) return

    var routes = defaultInterfaces(routeFile.text())
    var seen = []
    var rx = 0
    var tx = 0
    var lines = String(text).split("\n")

    for (var i = 2; i < lines.length; i++) {
      var line = lines[i].trim()
      if (!line) continue
      var colon = line.indexOf(":")
      if (colon <= 0) continue
      var name = line.substring(0, colon).trim()
      if (!name || name === "lo") continue
      if (routes.length > 0 && routes.indexOf(name) === -1) continue

      var fields = line.substring(colon + 1).trim().split(/\s+/)
      if (fields.length < 9) continue
      var down = Number(fields[0])
      var up = Number(fields[8])
      if (!isFinite(down) || !isFinite(up)) continue

      rx += down
      tx += up
      if (seen.indexOf(name) === -1) seen.push(name)
    }

    var now = Date.now()
    var elapsed = (now - prevAt) / 1000

    // A dropped counter (an interface that reconnected) reads as a negative
    // delta; skip that tick rather than draw a negative or huge rate.
    if (prevAt > 0 && elapsed >= 0.2) {
      var deltaDown = rx - prevRx
      var deltaUp = tx - prevTx
      if (deltaDown >= 0) root.rxRate = deltaDown / elapsed
      if (deltaUp >= 0) root.txRate = deltaUp / elapsed
    }

    root.prevRx = rx
    root.prevTx = tx
    root.prevAt = now
    root.interfaces = routes.length > 0 ? routes : seen
  }

  function formatRate(bytesPerSecond, compact) {
    var value = Math.max(0, Number(bytesPerSecond) || 0)
    if (root.bits) value *= 8

    var units = root.bits
      ? (compact ? ["b", "kb", "Mb", "Gb", "Tb"] : ["bit/s", "kbit/s", "Mbit/s", "Gbit/s", "Tbit/s"])
      : (compact ? ["B", "kB", "MB", "GB", "TB"] : ["B/s", "kB/s", "MB/s", "GB/s", "TB/s"])

    var unit = 0
    while (value >= 1000 && unit < units.length - 1) {
      value /= 1000
      unit++
    }

    var decimals = 0
    if (unit > 0) decimals = compact
      ? (value < 10 ? 1 : 0)
      : (value < 10 ? 2 : (value < 100 ? 1 : 0))

    return Commons.I18n.formatNumber(value, decimals) + (compact ? "" : " ") + units[unit]
  }

  readonly property string barLabel: {
    if (root.vertical) return ""
    var label = root.formatRate(root.rxRate, true)
    if (root.showUpload) label += "  󰕒 " + root.formatRate(root.txRate, true)
    return label
  }

  readonly property string tooltipLabel: {
    var label = strings.t("tooltip.download").arg(root.formatRate(root.rxRate, false))
    if (root.showUpload) label += "  ·  " + strings.t("tooltip.upload").arg(root.formatRate(root.txRate, false))
    return label
  }

  FileView {
    id: devFile
    path: "/proc/net/dev"
    preload: true
    blockLoading: true
    printErrors: false
    onLoaded: root.sample()
  }

  FileView {
    id: routeFile
    path: "/proc/net/route"
    preload: true
    blockLoading: true
    printErrors: false
  }

  Timer {
    interval: 1000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: {
      // The route changes far less often, so it is refreshed before the
      // counters that sample() reads on the same tick.
      routeFile.reload()
      devFile.reload()
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.vertical ? "󰓅" : "󰇚"
    labelText: root.barLabel
    tooltipText: root.tooltipLabel
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton) root.popupOpen = !root.popupOpen
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(280))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      anchors.fill: parent
      spacing: Style.space(8)

      Text {
        textFormat: Text.PlainText
        text: strings.t("popup.title")
        color: Commons.Color.popups.text
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.subtitle
        font.bold: true
      }

      Rectangle {
        width: parent.width
        height: Math.max(1, Style.space(1))
        color: Commons.Color.popups.border
        opacity: 0.25
      }

      Item {
        width: parent.width
        height: Math.max(downloadValue.implicitHeight, downloadLabel.implicitHeight) + Style.space(2)

        Text {
          id: downloadIcon
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: "󰇚"
          color: Commons.Color.accent
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.title
        }

        Text {
          id: downloadLabel
          anchors.left: downloadIcon.right
          anchors.leftMargin: Style.space(8)
          anchors.bottom: parent.bottom
          textFormat: Text.PlainText
          text: strings.t("popup.download")
          color: Commons.Color.popups.text
          opacity: 0.7
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.bodySmall
        }

        Text {
          id: downloadValue
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: root.formatRate(root.rxRate, false)
          color: Commons.Color.popups.text
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.title
          font.bold: true
        }
      }

      Item {
        width: parent.width
        height: Math.max(uploadValue.implicitHeight, uploadLabel.implicitHeight) + Style.space(2)
        visible: root.showUpload

        Text {
          id: uploadIcon
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: "󰕒"
          color: Commons.Color.accent
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.title
        }

        Text {
          id: uploadLabel
          anchors.left: uploadIcon.right
          anchors.leftMargin: Style.space(8)
          anchors.bottom: parent.bottom
          textFormat: Text.PlainText
          text: strings.t("popup.upload")
          color: Commons.Color.popups.text
          opacity: 0.7
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.bodySmall
        }

        Text {
          id: uploadValue
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: root.formatRate(root.txRate, false)
          color: Commons.Color.popups.text
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.title
          font.bold: true
        }
      }

      Rectangle {
        width: parent.width
        height: Math.max(1, Style.space(1))
        color: Commons.Color.popups.border
        opacity: 0.25
      }

      Item {
        width: parent.width
        height: Math.max(interfaceValue.implicitHeight, interfaceLabel.implicitHeight)

        Text {
          id: interfaceLabel
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: strings.t("popup.interface")
          color: Commons.Color.popups.text
          opacity: 0.7
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.bodySmall
        }

        Text {
          id: interfaceValue
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          width: Math.max(0, parent.width - interfaceLabel.implicitWidth - Style.space(12))
          textFormat: Text.PlainText
          text: root.ifaceLabel
          color: Commons.Color.popups.text
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Style.font.body
          horizontalAlignment: Text.AlignRight
          elide: Text.ElideLeft
        }
      }
    }
  }
}

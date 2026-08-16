import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

Panel {
  id: root
  moduleName: "marketplace.plugins"
  ipcTarget: "marketplace.plugins"

  readonly property color foreground: bar ? bar.foreground : Color.foreground
  readonly property color background: Color.background
  readonly property color accent: Color.accent
  readonly property color urgent: bar ? bar.urgent : Color.urgent
  readonly property color surface: Color.popups.background
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property color subtle: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.06)
  readonly property color subtleHover: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.1)
  readonly property color subtleActive: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.15)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  // ── state ──────────────────────────────────────────────────────────
  property var registry: null
  property var installed: []
  property string searchQuery: ""
  property string selectedCategory: "All"
  property string installingId: ""
  property string lastInstallResult: ""
  property double lastInstallTime: 0

  readonly property var categories: {
    var cats = {}
    var plugins = registry ? registry.plugins : []
    for (var i = 0; i < plugins.length; i++) {
      var cat = plugins[i].category || "Other"
      cats[cat] = (cats[cat] || 0) + 1
    }
    var sorted = Object.keys(cats).sort(function(a, b) { return cats[b] - cats[a] })
    sorted.unshift("All")
    return sorted
  }

  readonly property var filteredPlugins: {
    var plugins = registry ? registry.plugins : []
    var result = []
    var query = searchQuery.toLowerCase().trim()
    for (var i = 0; i < plugins.length; i++) {
      var p = plugins[i]
      if (selectedCategory !== "All" && p.category !== selectedCategory) continue
      if (query !== "") {
        var haystack = (p.name + " " + p.description + " " + p.author + " " + (p.tags || []).join(" ")).toLowerCase()
        if (haystack.indexOf(query) < 0) continue
      }
      result.push(p)
    }
    return result
  }

  function isInstalled(pluginId) {
    for (var i = 0; i < installed.length; i++) {
      if (installed[i].id === pluginId) return true
    }
    return false
  }

  readonly property string home: Quickshell.env("HOME") || ""
  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || home + "/.local/state") + "/omarchy/marketplace"

  // ── data files ─────────────────────────────────────────────────────
  FileView {
    path: root.stateDir + "/registry.json"
    watchChanges: true
    printErrors: true
    onFileChanged: reload()
    onLoaded: {
      try { root.registry = JSON.parse(String(text() || "{}")) } catch (e) { root.registry = null }
    }
    onLoadFailed: root.registry = null
  }

  FileView {
    path: root.stateDir + "/installed.json"
    watchChanges: true
    printErrors: true
    onFileChanged: reload()
    onLoaded: {
      try { root.installed = JSON.parse(String(text() || "[]")) } catch (e) { root.installed = [] }
    }
    onLoadFailed: root.installed = []
  }

  // ── refresh ────────────────────────────────────────────────────────
  Process {
    id: fetchProcess
    running: false
    command: ["python3", root.home + "/.config/omarchy/plugins/marketplace/fetch-registry.py"]
    onExited: (code) => { if (code === 0) console.log("marketplace", "registry refreshed") }
  }

  Timer {
    interval: 3600000; running: true; repeat: true; triggeredOnStart: true
    onTriggered: { if (!fetchProcess.running) fetchProcess.running = true }
  }

  onOpenedChanged: { if (opened && !fetchProcess.running) fetchProcess.running = true }

  // ── install ────────────────────────────────────────────────────────
  property string pendingInstallId: ""

  Process {
    id: installProcess
    running: false
    onExited: (code) => {
      root.installingId = ""
      root.pendingInstallId = ""
      root.lastInstallResult = code === 0 ? "Installed!" : "Failed (exit " + code + ")"
      root.lastInstallTime = Date.now()
      if (code === 0) installedRefresh.running = true
    }
  }

  Process {
    id: installedRefresh
    running: false
    command: ["omarchy", "plugin", "list", "--json"]
    onExited: (code, stdout) => {
      if (code === 0) { try { root.installed = JSON.parse(String(stdout || "[]")) } catch(e) {} }
    }
  }

  function doInstall(plugin) {
    if (installProcess.running) return
    root.installingId = plugin.id
    root.pendingInstallId = plugin.id
    var repo = plugin.repo || ""
    var branch = plugin.branch || "main"
    if (branch !== "main") repo += "#" + branch
    installProcess.command = ["omarchy", "plugin", "add", repo, "--yes"]
    installProcess.running = true
  }

  // ── accent colors (theme-aware) ────────────────────────────────────
  function pluginAccent(name) {
    // Map plugin accent names to theme-aware colors
    var map = {
      "violet": Qt.rgba(0.65, 0.55, 0.98, 1),
      "lime": Qt.rgba(0.64, 0.90, 0.21, 1),
      "amber": Qt.rgba(0.98, 0.75, 0.14, 1),
      "coral": Qt.rgba(0.98, 0.44, 0.52, 1),
      "blue": root.accent,
      "cyan": Qt.rgba(0.13, 0.83, 0.93, 1),
      "emerald": Qt.rgba(0.20, 0.83, 0.60, 1),
      "rose": Qt.rgba(0.96, 0.45, 0.71, 1),
      "orange": Qt.rgba(0.98, 0.57, 0.24, 1),
      "indigo": Qt.rgba(0.51, 0.55, 0.97, 1),
      "teal": Qt.rgba(0.18, 0.83, 0.80, 1)
    }
    return map[name] || root.accent
  }

  function statusColor(ok) {
    return ok ? Qt.rgba(0.20, 0.83, 0.60, 1) : root.urgent
  }

  // ── bar icon ───────────────────────────────────────────────────────
  visible: true
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\ue900"
    fontFamily: "omarchy"
    onPressed: root.toggle()
  }

  // ── panel ──────────────────────────────────────────────────────────
  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(420))
    contentHeight: panel.fittedContentHeight(column.implicitHeight, Style.space(620))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onTextKey: function(t) { panelFlick.forceActiveFocus() }
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onMoveRequested: function(dx, dy) {
        if (dy !== 0)
          panelFlick.contentY = Math.max(0, Math.min(panelFlick.contentHeight - panelFlick.height,
                                                     panelFlick.contentY + dy * Style.space(56)))
      }

      Flickable {
        id: panelFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: column
          width: panelFlick.width
          spacing: Style.space(12)

          // ── header ─────────────────────────────────────
          RowLayout {
            width: parent.width
            spacing: Style.space(8)
            Text {
              text: "Marketplace"
              font.family: root.fontFamily
              font.pixelSize: Style.font.title
              font.weight: Font.Bold
              color: root.foreground
            }
            Item { Layout.fillWidth: true }
            Text {
              text: registry ? registry.totalPlugins + " plugins" : "Loading..."
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              color: root.dim
            }
            Rectangle {
              width: Style.space(6); height: Style.space(6); radius: Style.space(3)
              color: fetchProcess.running ? Qt.rgba(0.98, 0.75, 0.14, 1) : Qt.rgba(0.20, 0.83, 0.60, 1)
              visible: registry !== null
            }
          }

          // ── search ─────────────────────────────────────
          TextField {
            id: searchField
            width: parent.width
            placeholderText: "Search plugins, tags, authors..."
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            color: root.foreground
            background: Rectangle {
              radius: Style.cornerRadius
              color: root.subtle
              border.color: searchField.activeFocus ? Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.2) : "transparent"
              border.width: 1
            }
            leftPadding: Style.space(32); rightPadding: Style.space(12)
            topPadding: Style.space(10); bottomPadding: Style.space(10)
            onTextChanged: root.searchQuery = text
            Text {
              anchors.left: parent.left; anchors.leftMargin: Style.space(10)
              anchors.verticalCenter: parent.verticalCenter
              text: "\ue905"; font.family: "omarchy"; font.pixelSize: Style.font.body; color: root.dim
            }
          }

          // ── category chips ─────────────────────────────
          Flow {
            width: parent.width
            spacing: Style.space(6)
            Repeater {
              model: root.categories
              Rectangle {
                required property string modelData
                width: catLabel.implicitWidth + Style.space(14)
                height: Style.space(26)
                radius: Style.space(13)
                color: modelData === root.selectedCategory ? root.subtleActive : root.subtle
                border.color: modelData === root.selectedCategory ? Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.3) : "transparent"
                border.width: 1
                Text {
                  id: catLabel; anchors.centerIn: parent; text: modelData
                  font.family: root.fontFamily; font.pixelSize: Style.font.bodySmall
                  font.weight: modelData === root.selectedCategory ? Font.DemiBold : Font.Normal
                  color: modelData === root.selectedCategory ? root.foreground : root.dim
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.selectedCategory = modelData }
              }
            }
          }

          // ── install toast ──────────────────────────────
          Rectangle {
            width: parent.width
            height: lastInstallResult !== "" ? Style.space(32) : 0
            visible: lastInstallResult !== ""
            radius: Style.cornerRadius
            color: lastInstallResult.indexOf("Failed") >= 0
              ? Qt.rgba(root.urgent.r, root.urgent.g, root.urgent.b, 0.12)
              : Qt.rgba(statusColor(true).r, statusColor(true).g, statusColor(true).b, 0.12)
            Row { anchors.centerIn: parent; spacing: Style.space(6)
              Text {
                text: lastInstallResult.indexOf("Failed") >= 0 ? "\u2717" : "\u2713"
                font.pixelSize: Style.font.body
                color: lastInstallResult.indexOf("Failed") >= 0 ? root.urgent : statusColor(true)
              }
              Text {
                text: lastInstallResult
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                font.weight: Font.DemiBold
                color: lastInstallResult.indexOf("Failed") >= 0 ? root.urgent : statusColor(true)
              }
            }
            Timer { interval: 4000; running: lastInstallTime > 0; onTriggered: lastInstallResult = "" }
          }

          // ── separator ──────────────────────────────────
          Rectangle { width: parent.width; height: 1; color: root.subtle }

          // ── plugins ────────────────────────────────────
          Repeater {
            model: root.filteredPlugins

            Rectangle {
              required property var modelData
              required property int index
              width: column.width
              height: Style.space(72)
              radius: Style.cornerRadius
              color: cardMouse.containsMouse ? root.subtleHover : root.subtle
              border.color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.06)
              border.width: 1

              // color accent bar
              Rectangle {
                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                width: Style.space(3); radius: Style.space(1.5)
                color: pluginAccent(modelData.accent)
              }

              // avatar
              Rectangle {
                anchors.left: parent.left; anchors.leftMargin: Style.space(12)
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(42); height: Style.space(42); radius: Style.space(11)
                color: pluginAccent(modelData.accent)
                Text {
                  anchors.centerIn: parent; text: modelData.initials || "??"
                  font.family: root.fontFamily; font.pixelSize: Style.font.body
                  font.weight: Font.Bold; color: background
                }
              }

              // info
              Column {
                anchors.left: parent.left; anchors.leftMargin: Style.space(62)
                anchors.right: installBtn.left; anchors.rightMargin: Style.space(8)
                anchors.verticalCenter: parent.verticalCenter; spacing: Style.space(2)

                Row {
                  spacing: Style.space(6)
                  Text {
                    text: modelData.name || modelData.id
                    font.family: root.fontFamily; font.pixelSize: Style.font.body
                    font.weight: Font.DemiBold; color: root.foreground
                    elide: Text.ElideRight; width: Math.min(implicitWidth, parent.width)
                  }
                  Rectangle {
                    visible: modelData.kind === "Suite"
                    width: suiteLbl.implicitWidth + Style.space(6); height: Style.space(14); radius: Style.space(3)
                    color: root.subtle
                    Text { id: suiteLbl; anchors.centerIn: parent; text: "SUITE"; font.family: root.fontFamily; font.pixelSize: Style.font.caption; font.weight: Font.Bold; color: root.dim }
                  }
                }

                Text {
                  text: modelData.description || "No description"
                  font.family: root.fontFamily; font.pixelSize: Style.font.bodySmall
                  color: root.dim; elide: Text.ElideRight
                  width: parent.width; maximumLineCount: 1
                }

                Row {
                  spacing: Style.space(4)
                  Text { text: modelData.category || ""; font.family: root.fontFamily; font.pixelSize: Style.font.caption; color: root.dim }
                  Text { text: modelData.author ? "\u00b7 " + modelData.author : ""; font.family: root.fontFamily; font.pixelSize: Style.font.caption; color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.35); visible: modelData.author !== "" }
                  Repeater {
                    model: Math.min(modelData.tags ? modelData.tags.length : 0, 2)
                    Rectangle {
                      required property int index
                      width: tagLbl.implicitWidth + Style.space(6); height: Style.space(14); radius: Style.space(3)
                      color: root.subtle
                      Text { id: tagLbl; anchors.centerIn: parent; text: modelData.tags[index]; font.family: root.fontFamily; font.pixelSize: Style.font.caption; color: root.dim }
                    }
                  }
                }
              }

              // install btn
              Rectangle {
                id: installBtn
                anchors.right: parent.right; anchors.rightMargin: Style.space(10)
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(58); height: Style.space(28); radius: Style.space(6)
                color: root.installingId === modelData.id
                  ? Qt.rgba(0.98, 0.75, 0.14, 0.2)
                  : isInstalled(modelData.id)
                    ? Qt.rgba(statusColor(true).r, statusColor(true).g, statusColor(true).b, 0.12)
                    : pluginAccent(modelData.accent)
                border.color: "transparent"
                Text {
                  anchors.centerIn: parent
                  text: root.installingId === modelData.id ? "..." : isInstalled(modelData.id) ? "\u2713" : "Get"
                  font.family: root.fontFamily; font.pixelSize: Style.font.bodySmall; font.weight: Font.Bold
                  color: root.installingId === modelData.id
                    ? Qt.rgba(0.98, 0.75, 0.14, 1)
                    : isInstalled(modelData.id)
                      ? statusColor(true)
                      : background
                }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: isInstalled(modelData.id) ? Qt.ArrowCursor : Qt.PointingHandCursor
                  enabled: !isInstalled(modelData.id) && root.installingId === ""
                  onClicked: root.doInstall(modelData)
                }
              }

              MouseArea { id: cardMouse; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }
            }
          }

          // ── empty state ────────────────────────────────
          Column {
            width: parent.width; spacing: Style.space(8)
            visible: root.filteredPlugins.length === 0 && registry !== null
            Item { width: 1; height: Style.space(20) }
            Text { text: "No plugins found"; font.family: root.fontFamily; font.pixelSize: Style.font.body; color: root.dim; anchors.horizontalCenter: parent.horizontalCenter }
            Text { text: "Try a different search or category"; font.family: root.fontFamily; font.pixelSize: Style.font.bodySmall; color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.3); anchors.horizontalCenter: parent.horizontalCenter }
          }

          // ── footer ─────────────────────────────────────
          Text {
            width: parent.width
            text: registry ? registry.totalPlugins + " community plugins \u00b7 " + installed.length + " installed" : "Fetching..."
            font.family: root.fontFamily; font.pixelSize: Style.font.caption
            color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.3)
            horizontalAlignment: Text.AlignHCenter
          }
        }
      }
    }
  }
}

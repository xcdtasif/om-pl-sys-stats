import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "xcdtasif.sys-stats"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property var allItems: ["cpu", "gpu", "mem", "net"]
  readonly property var items: {
    var chosen = setting("items", [])
    var list = []
    for (var i = 0; i < (chosen ? chosen.length : 0); i++)
      if (allItems.indexOf(chosen[i]) >= 0 && list.indexOf(chosen[i]) < 0) list.push(chosen[i])
    return list.length > 0 ? list : allItems
  }
  function shows(item) { return items.indexOf(item) >= 0 }

  property int cpuPercent: 0
  property int gpuPercent: 0
  // Intel GPU: time spent in its RC6 idle state. Busy % = 100 - idle share of
  // wall time. Only i915 exposes this file, so the first card with it is Intel.
  property string rc6Path: ""
  property real prevRc6: -1
  property real prevRc6Time: 0
  property int memPercent: 0
  property real netMbps: 0

  // Previous samples, for deltas.
  property real prevIdle: -1
  property real prevTotal: -1
  property real prevBytes: -1
  property real prevTime: 0

  // Interfaces backed by hardware (/sys/class/net/<if>/device exists). Tunnels
  // (tailscale, wireguard), bridges, veth and lo carry traffic that also
  // crosses a physical interface, so counting them would count it twice.
  property var physicalIfaces: []
  property string seenIfaces: ""

  function pad3(n) {
    var v = Math.max(0, Math.min(999, Math.round(n)))
    return ("00" + v).slice(-3)
  }

  readonly property string label: {
    var parts = []
    for (var i = 0; i < items.length; i++) {
      var it = items[i]
      if (it === "cpu") parts.push("CU " + pad3(cpuPercent))
      else if (it === "gpu") parts.push("GU " + pad3(gpuPercent))
      else if (it === "mem") parts.push("MU " + pad3(memPercent))
      else if (it === "net") parts.push("TS " + pad3(netMbps))
    }
    return parts.join(" ")
  }

  function parseCpu(content) {
    var line = String(content || "").split("\n")[0]
    if (line.indexOf("cpu ") !== 0) return
    var f = line.trim().split(/\s+/).slice(1).map(Number)
    var idle = f[3] + (f[4] || 0)          // idle + iowait
    var total = 0
    for (var i = 0; i < Math.min(f.length, 8); i++) total += f[i]  // guest is already in user
    if (prevTotal >= 0 && total > prevTotal)
      cpuPercent = Math.round(100 * (1 - (idle - prevIdle) / (total - prevTotal)))
    prevIdle = idle
    prevTotal = total
  }

  function parseMem(content) {
    var total = -1, avail = -1
    var rows = String(content || "").split("\n")
    for (var i = 0; i < rows.length; i++) {
      var m = rows[i].match(/^(MemTotal|MemAvailable):\s+(\d+)/)
      if (!m) continue
      if (m[1] === "MemTotal") total = Number(m[2]); else avail = Number(m[2])
    }
    if (total > 0 && avail >= 0) memPercent = Math.round(100 * (total - avail) / total)
  }

  function parseNet(content) {
    var rows = String(content || "").split("\n")
    var names = [], bytes = 0
    for (var i = 2; i < rows.length; i++) {
      var parts = rows[i].split(":")
      if (parts.length < 2) continue
      var name = parts[0].trim()
      names.push(name)
      if (physicalIfaces.indexOf(name) < 0) continue
      var f = parts[1].trim().split(/\s+/)
      bytes += Number(f[0]) + Number(f[8])   // rx + tx
    }
    // An interface came or went (USB tethering, a dock): list hardware again.
    var key = names.join(",")
    if (key !== seenIfaces) {
      seenIfaces = key
      prevBytes = -1
      ifaceProc.running = true
      return
    }
    var now = Date.now()
    if (prevBytes >= 0 && now > prevTime && bytes >= prevBytes)
      netMbps = (bytes - prevBytes) * 8 / 1e6 / ((now - prevTime) / 1000)
    prevBytes = bytes
    prevTime = now
  }

  FileView { id: statFile; path: "/proc/stat"; printErrors: false; onLoaded: root.parseCpu(text()) }
  FileView { id: memFile; path: "/proc/meminfo"; printErrors: false; onLoaded: root.parseMem(text()) }
  function parseGpu(content) {
    var rc6 = Number(String(content || "").trim())
    var now = Date.now()
    if (isNaN(rc6)) return
    if (prevRc6 >= 0 && now > prevRc6Time && rc6 >= prevRc6)
      gpuPercent = Math.max(0, Math.min(100, Math.round(100 - 100 * (rc6 - prevRc6) / (now - prevRc6Time))))
    prevRc6 = rc6
    prevRc6Time = now
  }

  FileView { id: gpuFile; path: root.rc6Path; printErrors: false; onLoaded: root.parseGpu(text()) }
  FileView { id: netFile; path: "/proc/net/dev"; printErrors: false; onLoaded: root.parseNet(text()) }

  Process {
    id: gpuFindProc
    running: root.shows("gpu")
    command: ["sh", "-c", "for f in /sys/class/drm/card[0-9]*/power/rc6_residency_ms; do [ -r \"$f\" ] && echo \"$f\" && break; done"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.rc6Path = text.trim()
    }
  }

  Process {
    id: ifaceProc
    command: ["sh", "-c", "for i in /sys/class/net/*; do [ -e \"$i/device\" ] && echo \"${i##*/}\"; done"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.physicalIfaces = text.split("\n").filter(function(s) { return s.length > 0 })
        root.prevBytes = -1   // a baseline taken before the list arrived would spike the next reading
      }
    }
  }

  Timer {
    interval: 2000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: {
      if (root.shows("cpu")) statFile.reload()
      if (root.shows("mem")) memFile.reload()
      if (root.shows("net")) netFile.reload()
      if (root.shows("gpu") && root.rc6Path) gpuFile.reload()
    }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.label
  }
}

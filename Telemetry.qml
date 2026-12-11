import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons

// Núcleo Bar's live telemetry: CPU, RAM and network from /proc, the CPU
// temperature from hwmon, the GPU from nvidia-smi (only while the deck is open,
// the GPU runs hot, or now and then for the alert), and the sustained
// temperature alert. It writes its numbers into the bar (`bar`), where the
// island and the deck read them. One sample every 2.5 s while the bar shows.
Scope {
  id: telemetry
  required property var bar
  required property var strings

  property double _hotSince: 0
  property double _tempSnoozeUntil: 0
  property int _slowGpuTick: 0
  function resetHot() { _hotSince = 0 }

  function _appendRing(arr, val) {
    var next = (arr || []).slice(-19)
    next.push(val)
    return next
  }
  function _pushSparkSamples() {
    bar.cpuHistory = _appendRing(bar.cpuHistory, bar.cpuPct)
    if (bar.gpuPct >= 0) bar.gpuHistory = _appendRing(bar.gpuHistory, bar.gpuPct)
    bar.ramHistory = _appendRing(bar.ramHistory, bar.ramPct)
    bar.netHistory = _appendRing(bar.netHistory, Math.round(bar.netActivityFrac * 100))
  }
  property real _prevBusy: -1
  property real _prevTotal: -1
  property real _prevRxBytes: -1
  property real _prevNetMs: 0
  property string _cpuTempPath: ""

  FileView { id: statFile; path: "/proc/stat"; preload: false; blockAllReads: true; printErrors: false }
  FileView { id: memFile; path: "/proc/meminfo"; preload: false; blockAllReads: true; printErrors: false }
  FileView { id: netFile; path: "/proc/net/dev"; preload: false; blockAllReads: true; printErrors: false }
  FileView { id: cpuTempFile; path: telemetry._cpuTempPath; preload: false; blockAllReads: true; printErrors: false }

  Process {
    id: findTempProc
    running: true
    command: ["bash", "-c", "for d in /sys/class/hwmon/hwmon*; do n=$(cat \"$d/name\" 2>/dev/null); if [[ \"$n\" == k10temp || \"$n\" == coretemp || \"$n\" == zenpower ]]; then [ -r \"$d/temp1_input\" ] && echo \"$d/temp1_input\" && exit 0; fi; done"]
    stdout: StdioCollector {
      onStreamFinished: {
        var p = text.trim()
        if (p) telemetry._cpuTempPath = p
      }
    }
  }

  property bool _gpuAvailable: true
  Process {
    id: gpuProbe
    command: ["nvidia-smi", "--query-gpu=utilization.gpu,temperature.gpu", "--format=csv,noheader,nounits"]
    stdout: StdioCollector {
      onStreamFinished: {
        var parts = text.trim().split(",")
        if (parts.length >= 2) {
          var u = parseInt(parts[0], 10)
          var t = parseInt(parts[1], 10)
          if (!isNaN(u)) bar.gpuPct = Math.max(0, Math.min(100, u))
          if (!isNaN(t)) bar.gpuTempC = Math.max(0, t)
        }
      }
    }
    onExited: function(code) { if (code !== 0) { telemetry._gpuAvailable = false; bar.gpuPct = -1 } }
  }

  function sample() {
    statFile.reload()
    var st = statFile.text()
    if (st) {
      var first = st.split("\n")[0] || ""
      if (first.indexOf("cpu ") === 0) {
        var parts = first.trim().split(/\s+/)
        var nums = []
        for (var i = 1; i < parts.length && i <= 8; i++) nums.push(Number(parts[i]) || 0)
        if (nums.length >= 4) {
          var idle = nums[3] + (nums.length > 4 ? nums[4] : 0)
          var total = 0
          for (var j = 0; j < nums.length; j++) total += nums[j]
          var busy = total - idle
          if (_prevTotal >= 0 && total > _prevTotal) {
            bar.cpuPct = Math.max(0, Math.min(100, Math.round(100 * (busy - _prevBusy) / (total - _prevTotal))))
          }
          _prevBusy = busy
          _prevTotal = total
        }
      }
    }

    memFile.reload()
    var mt = memFile.text()
    if (mt) {
      var lines = mt.split("\n")
      var totalKb = 0, availKb = 0
      for (var k = 0; k < lines.length; k++) {
        if (lines[k].indexOf("MemTotal:") === 0) totalKb = Number(lines[k].split(/\s+/)[1]) || 0
        else if (lines[k].indexOf("MemAvailable:") === 0) availKb = Number(lines[k].split(/\s+/)[1]) || 0
      }
      if (totalKb > 0) {
        var usedKb = Math.max(0, totalKb - availKb)
        bar.ramPct = Math.max(0, Math.min(100, Math.round(100 * usedKb / totalKb)))
        bar.ramUsedText = (usedKb / (1024 * 1024)).toFixed(1) + "G"
      }
    }

    if (_cpuTempPath) {
      cpuTempFile.reload()
      var rawT = parseInt(cpuTempFile.text().trim(), 10)
      if (!isNaN(rawT) && rawT > 0) bar.cpuTempC = Math.round(rawT / 1000)
    }

    netFile.reload()
    var nt = netFile.text()
    if (nt) {
      var nlines = nt.split("\n")
      var rxSum = 0
      for (var r = 2; r < nlines.length; r++) {
        var ln = nlines[r].trim()
        if (!ln || ln.indexOf("lo:") === 0) continue
        var colon = ln.indexOf(":")
        if (colon < 0) continue
        var cols = ln.slice(colon + 1).trim().split(/\s+/)
        if (cols.length >= 9) rxSum += (Number(cols[0]) || 0) + (Number(cols[8]) || 0)
      }
      var nowMs = Date.now()
      if (_prevRxBytes >= 0 && nowMs > _prevNetMs) {
        var bps = Math.max(0, (rxSum - _prevRxBytes) / ((nowMs - _prevNetMs) / 1000))
        if (bps >= 1024 * 1024) bar.netSpeedText = (bps / (1024 * 1024)).toFixed(1) + " MB/s"
        else bar.netSpeedText = Math.round(bps / 1024) + " KB/s"
        bar.netActivityFrac = bps < 1024 ? 0.04 : Math.max(0.06, Math.min(1.0, Math.log(1 + bps / 1024) / Math.log(32000)))
      }
      _prevRxBytes = rxSum
      _prevNetMs = nowMs
    }

    // Keep polling GPU while expanded OR while GPU alert pill is active (prevents stuck red GPU pill!)
    telemetry._slowGpuTick = (telemetry._slowGpuTick + 1) % 12      // ~30 s while collapsed, for the temperature alert
    var wantGpu = bar.expandedScreen !== "" || bar.gpuPct >= 85 || (bar.tempAlertC > 0 && telemetry._slowGpuTick === 0)
    if (_gpuAvailable && wantGpu && !gpuProbe.running) gpuProbe.running = true
    _pushSparkSamples()
    _checkTemps()
  }

  Timer {
    interval: 2500
    running: !telemetry.bar.userHidden
    repeat: true
    triggeredOnStart: true
    onTriggered: telemetry.sample()
  }

  function _checkTemps() {
    if (bar.tempAlertC <= 0) { _hotSince = 0; return }
    var gpuHot = bar.gpuPct >= 0 && bar.gpuTempC >= bar.tempAlertC
    var cpuHot = bar.cpuTempC >= bar.tempAlertC + 10
    var now = Date.now() / 1000
    if (!gpuHot && !cpuHot) { _hotSince = 0; return }
    if (_hotSince === 0) { _hotSince = now; return }
    if (now - _hotSince < 180 || now < _tempSnoozeUntil) return
    _tempSnoozeUntil = now + 3600
    var which = gpuHot ? "GPU" : "CPU"
    var temp = gpuHot ? bar.gpuTempC : bar.cpuTempC
    var head = telemetry.strings.t("temp.alert").arg(which).arg(Commons.I18n.formatNumber(temp, 0))
    bar.triggerFlash("󰔐", head, true, 3500)
    var args = ["omarchy-notification-send", "--app-name", "Núcleo Bar", "-g", "󰔐", "-u", "critical", head, telemetry.strings.t("temp.alertBody")]
    if (bar.powerProfile === "performance") args = args.concat(["--action", telemetry.strings.t("temp.toBalanced"), "powerprofilesctl", "set", "balanced"])
    Quickshell.execDetached(args)
  }
}

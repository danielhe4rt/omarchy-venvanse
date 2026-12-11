import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Doses.js" as Doses
import "Theme.js" as Theme

BarWidget {
  id: root
  moduleName: "he4rt.venvanse"

  readonly property real durationHours: Util.clamp(Number(setting("durationHours", 10)) || 10, 1, 16)
  readonly property int dayStartHour: Util.clamp(Math.round(Number(setting("dayStartHour", 4)) || 0), 0, 12)
  readonly property int windowStart: Doses.clockMinutes(setting("windowStart", "08:00"), 8 * 60)
  readonly property int windowEnd: {
    var end = Doses.clockMinutes(setting("windowEnd", "13:00"), 13 * 60)
    var endsAfterStart = Doses.dayMinutes(end, dayStartHour) > Doses.dayMinutes(windowStart, dayStartHour)
    return endsAfterStart ? end : 13 * 60
  }
  readonly property bool remind: setting("remind", true) === true
  readonly property bool notifyEffectEnd: setting("notifyEffectEnd", true) === true
  readonly property bool celebrationEnabled: setting("celebration", true) === true
  readonly property bool soundEnabled: setting("sound", true) === true
  readonly property bool showCountdown: setting("showCountdown", true) === true
  readonly property bool checkinReminder: setting("checkinReminder", false) === true

  readonly property string pillGlyph: String.fromCodePoint(0xF0402)
  readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/he4rt-venvanse"
  readonly property string statePath: stateDir + "/doses.json"
  readonly property string soundPath: "/usr/share/sounds/freedesktop/stereo/complete.oga"

  property var store: Doses.emptyStore()
  property bool loaded: false
  property double now: Date.now()

  property var themeColors: ({})
  readonly property string popColor: Theme.pop(themeColors, String(Commons.Color.accent), String(Commons.Color.foreground))
  readonly property var confettiColors: Theme.confetti(themeColors, popColor, String(Commons.Color.foreground))

  FileView {
    path: Commons.Color.currentThemePath + "/colors.toml"
    watchChanges: true
    printErrors: false
    onLoaded: root.themeColors = Theme.parse(text())
    onLoadFailed: root.themeColors = ({})
    onFileChanged: reload()
  }

  readonly property var todayDose: Doses.todayDose(store.doses, now, dayStartHour)
  readonly property bool takenToday: todayDose !== null
  readonly property bool takenInWindow: takenToday && Doses.inWindow(Doses.minutesOfDay(todayDose.at), windowStart, windowEnd, dayStartHour)
  readonly property var effect: takenToday ? Doses.effect(todayDose.at, now, durationHours) : null
  readonly property bool effectActive: effect !== null && effect.phase !== "over"
  readonly property string todayKey: Doses.dayKey(now, dayStartHour)
  readonly property string todayExcuse: !takenToday && store.excused[todayKey] !== undefined ? store.excused[todayKey] : ""
  readonly property bool excusedToday: todayExcuse !== ""
  readonly property var stats: Doses.stats(store.doses, now, dayStartHour, windowStart, windowEnd, store.excused)
  readonly property var todayCheckin: store.checkins && store.checkins[todayKey] !== undefined ? store.checkins[todayKey] : null
  readonly property var weekly: Doses.weeklySummary(store, now, dayStartHour)
  readonly property string windowPhase: Doses.windowPhase(now, windowStart, windowEnd, dayStartHour)
  readonly property int minutesToWindowEnd: Doses.minutesUntil(now, windowEnd, dayStartHour)
  readonly property string windowLabel: Doses.minutesLabel(windowStart) + "–" + Doses.minutesLabel(windowEnd)
  readonly property bool pending: loaded && !takenToday && !excusedToday
  readonly property bool overdue: pending && (windowPhase === "closing" || windowPhase === "late")

  readonly property string barText: {
    var showRemaining = effectActive && showCountdown && !vertical
    return showRemaining ? pillGlyph + " " + Doses.durationLabel(effect.remaining) : pillGlyph
  }

  readonly property string tooltip: {
    if (!store.valid) return "Venvanse · arquivo de doses ilegível"
    if (excusedToday) return "Venvanse · hoje justificado (" + Doses.reasonLabel(todayExcuse) + ")"
    if (!takenToday) {
      if (windowPhase === "early") return "Venvanse · a janela abre às " + Doses.minutesLabel(windowStart)
      if (windowPhase === "open") return "Venvanse · hora de tomar (janela até " + Doses.minutesLabel(windowEnd) + ")"
      if (windowPhase === "closing") return "Venvanse · a janela fecha em " + Doses.durationLabel(minutesToWindowEnd * Doses.MINUTE)
      return "Venvanse · passou da janela " + windowLabel
    }
    var outside = takenInWindow ? "" : " (fora da janela)"
    if (!effectActive) return "Venvanse · o efeito acabou às " + Doses.clockLabel(effect.endsAt)
    return "Venvanse · " + Doses.phaseLabel(effect.phase)
      + "\nTomado às " + Doses.clockLabel(todayDose.at) + outside
      + " · acaba às " + Doses.clockLabel(effect.endsAt)
      + " (faltam " + Doses.durationLabel(effect.remaining) + ")"
  }

  // ---- Store.

  function applyText(raw) {
    root.store = Doses.parse(raw)
    root.loaded = true
    root.now = Date.now()
  }

  function save(next) {
    if (!root.loaded || !root.store.valid || next === root.store) return
    root.store = next
    root.now = Date.now()
    storeFile.setText(Doses.serialize(next))
  }

  FileView {
    id: storeFile
    path: root.statePath
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: root.applyText(text())
    onLoadFailed: root.applyText("")
    onFileChanged: reload()
  }

  // ---- Actions.

  function take(minutesAgo) {
    var at = Date.now() - Math.max(0, Number(minutesAgo) || 0) * Doses.MINUTE
    recordDose(at)
  }

  function takeAt(clock) {
    var at = Doses.clockToday(clock, Date.now(), root.dayStartHour)
    if (at < 0) return false
    recordDose(at)
    return true
  }

  function recordDose(at) {
    if (!root.loaded || !root.store.valid) return
    var firstDoseToday = !root.takenToday
    save(Doses.withDose(root.store, at, root.dayStartHour))
    if (firstDoseToday) celebrate()
  }

  function undo() {
    save(Doses.withoutDay(root.store, Date.now(), root.dayStartHour))
  }

  function shift(deltaMinutes) {
    save(Doses.shiftToday(root.store, Date.now(), root.dayStartHour, deltaMinutes))
  }

  function excuse(day, reason) {
    var next = Doses.withExcuse(root.store, day, reason, Date.now(), root.dayStartHour)
    if (next === root.store) return false
    save(next)
    return true
  }

  function removeExcuse(day) {
    save(Doses.withoutExcuse(root.store, day))
  }

  function setDoseDetails(day, details) {
    var next = Doses.withDoseDetails(root.store, day, details, root.dayStartHour)
    if (next === root.store) return false
    save(next)
    return true
  }

  function checkin(day, patch) {
    var next = Doses.withCheckin(root.store, day, patch, Date.now())
    if (next === root.store) return false
    save(next)
    return true
  }

  function checkinScore(day, group, id, score) {
    var patch = {}
    patch[group] = {}
    patch[group][id] = score
    return checkin(day, patch)
  }

  function celebrate() {
    var celebrationAllowed = root.celebrationEnabled && Style.duration(100) > 0
    if (!celebrationAllowed) {
      notify("normal", "Venvanse tomado", "Foco até " + Doses.clockLabel(root.effect ? root.effect.endsAt : Date.now()) + ".", false)
      return
    }
    celebrationLoader.active = true
    if (celebrationLoader.item) startCelebration()
  }

  function startCelebration() {
    var item = celebrationLoader.item
    if (!item) return
    item.endsLabel = root.effect ? Doses.clockLabel(root.effect.endsAt) : ""
    item.durationHours = root.durationHours
    item.streak = root.stats.streak
    item.fontFamily = root.bar ? root.bar.fontFamily : Style.font.family
    item.pop = root.popColor
    item.confetti = root.confettiColors
    item.play()
    if (root.soundEnabled) soundTimer.restart()
  }

  Timer {
    id: soundTimer
    interval: 780
    onTriggered: Util.execArgv(["pw-play", root.soundPath])
  }

  Loader {
    id: celebrationLoader
    active: false
    source: Qt.resolvedUrl("Celebration.qml")
    onLoaded: root.startCelebration()
  }

  Connections {
    target: celebrationLoader.item
    ignoreUnknownSignals: true
    function onFinished() { celebrationLoader.active = false }
  }

  // ---- Reminders. Every monitor has its own bar widget; only the first one
  // sends notifications, so each fires once.

  function isLeader() {
    var items = root.bar && typeof root.bar.moduleWidgets === "function" ? root.bar.moduleWidgets(root.moduleName) : [root]
    return items.length === 0 || items[0] === root
  }

  // Clicking the notification card runs its first action, so the first action
  // only opens the panel. Dismissing the reminder must never record a dose.
  function notify(urgency, headline, description, withTakeAction) {
    var argv = ["omarchy-notification-send", "--app-name", "Venvanse", "-g", root.pillGlyph, "-u", urgency, headline, description]
    if (withTakeAction) {
      argv = argv.concat([
        "--action", "Abrir", "omarchy-shell", root.moduleName, "open",
        "--action", "Tomei agora", "omarchy-shell", root.moduleName, "take"
      ])
    }
    Util.execArgv(argv)
  }

  function checkNotifications() {
    if (!root.loaded || !root.store.valid || !isLeader()) return
    var today = Doses.dayKey(root.now, root.dayStartHour)

    var lastCallDue = root.remind && root.pending && root.windowPhase === "closing" && root.store.lastCallOn !== today
    var openReminderDue = root.remind && root.pending && root.windowPhase === "open" && root.store.remindedOn !== today
    if (lastCallDue) {
      save(Doses.withStoreFields(root.store, { remindedOn: today, lastCallOn: today }))
      notify("critical", "Venvanse · última chamada",
        "A janela fecha às " + Doses.minutesLabel(root.windowEnd) + ". Depois disso o efeito invade a noite.", true)
    } else if (openReminderDue) {
      save(Doses.withStoreFields(root.store, { remindedOn: today }))
      notify("normal", "Hora do Venvanse", "Janela aberta até " + Doses.minutesLabel(root.windowEnd) + ".", true)
    }

    var effectJustEnded = root.notifyEffectEnd && root.effect !== null && root.effect.phase === "over"
      && root.now - root.effect.endsAt < 2 * Doses.HOUR && root.store.endNotifiedOn !== today
    if (effectJustEnded) {
      var inviteCheckin = root.checkinReminder && root.todayCheckin === null
      save(Doses.withStoreFields(root.store, {
        endNotifiedOn: today,
        checkinNotifiedOn: inviteCheckin ? today : root.store.checkinNotifiedOn
      }))
      notify("low", "Efeito do Venvanse acabou",
        "Tomado às " + Doses.clockLabel(root.todayDose.at) + ". Hora de desacelerar."
        + (inviteCheckin ? " Como foi hoje? Abra o painel para o check-in rápido." : ""), false)
    }
  }

  Timer {
    interval: 20000
    running: true
    repeat: true
    onTriggered: {
      root.now = Date.now()
      root.checkNotifications()
    }
  }

  Component.onCompleted: Quickshell.execDetached(["mkdir", "-p", root.stateDir])
  onLoadedChanged: if (loaded) Qt.callLater(checkNotifications)

  // ---- Panel.

  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
  readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing === true : false

  function open() {
    root.now = Date.now()
    if (panelLoader.item) panelLoader.item.open()
  }

  function close() {
    if (panelLoader.item) panelLoader.item.close()
  }

  function togglePanel() {
    opened ? close() : open()
  }

  function closeForPopoutSwitch() {
    if (panelLoader.item) panelLoader.item.closeForPopoutSwitch()
  }

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    if ("bar" in target) target.bar = root.bar
    if ("settings" in target) target.settings = root.settings
    if ("anchorItem" in target) target.anchorItem = button
    if ("hostWidget" in target) target.hostWidget = root
  }

  onBarChanged: injectPanel()
  onSettingsChanged: injectPanel()

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  IpcHandler {
    target: "he4rt.venvanse"

    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.togglePanel() }
    function take(): void { root.take(0) }
    function takeAt(clock: string): string { return root.takeAt(clock) ? "ok" : "horário inválido ou no futuro" }
    function undo(): void { root.undo() }
    function excuse(reason: string): string { return root.excuse(root.todayKey, reason) ? "ok" : "hoje já tem dose ou o motivo está vazio" }
    function excuseDay(day: string, reason: string): string { return root.excuse(day, reason) ? "ok" : "dia inválido, no futuro ou com dose, ou motivo vazio" }
    function unexcuse(day: string): void { root.removeExcuse(day) }
    function setLab(lab: string): string { return root.setDoseDetails(root.todayKey, { lab: lab }) ? "ok" : "sem dose hoje" }
    function setDoseMg(mg: string): string { return root.setDoseDetails(root.todayKey, { doseMg: Number(mg) }) ? "ok" : "sem dose hoje" }
    function setBatch(batch: string): string { return root.setDoseDetails(root.todayKey, { batch: batch }) ? "ok" : "sem dose hoje" }
    function checkin(effect: string, score: string): string {
      return root.checkinScore(root.todayKey, "effects", effect, Number(score)) ? "ok" : "efeito ou nota inválidos"
    }
    function benefit(name: string, score: string): string {
      return root.checkinScore(root.todayKey, "benefits", name, Number(score)) ? "ok" : "benefício ou nota inválidos"
    }
    function weekly(): string { return Doses.exportText(root.store, Date.now(), root.dayStartHour) }
    function exportCsv(): string { return Doses.exportCsv(root.store, root.dayStartHour) }
    function celebrate(): void { root.celebrate() }
    function status(): string { return root.tooltip }
  }

  // ---- Bar button.

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.barText
    fontSize: Style.bar.iconFont
    active: root.overdue
    dimmed: root.excusedToday || (root.pending && root.windowPhase === "early")
    horizontalMargin: 8
    tooltipText: root.tooltip

    onPressed: function (b) {
      if (b === Qt.RightButton && root.pending) root.take(0)
      else root.togglePanel()
    }
  }

  Item {
    id: effectTrack
    visible: root.effectActive && !root.vertical
    anchors.bottom: parent.bottom
    anchors.bottomMargin: Style.space(3)
    anchors.horizontalCenter: parent.horizontalCenter
    width: Math.max(0, button.width - Style.space(14))
    height: Math.max(2, Style.space(2))

    Rectangle {
      anchors.fill: parent
      radius: height / 2
      color: Util.alpha(button.foreground, 0.15)
    }

    Rectangle {
      anchors.left: parent.left
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      width: parent.width * (root.effect ? 1 - root.effect.fraction : 0)
      radius: height / 2
      color: root.popColor

      Behavior on width {
        NumberAnimation { duration: Style.duration(240); easing.type: Easing.OutCubic }
      }
    }
  }
}

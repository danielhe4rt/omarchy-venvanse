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

  // Optional manual overrides. When absent, the selected medication profile
  // supplies the duration and the dose window.
  readonly property real durationOverride: {
    var value = setting("durationHours", null)
    if (value === null || value === undefined || value === "") return 0
    var hours = Number(value)
    return isFinite(hours) && hours > 0 ? Util.clamp(hours, 1, 16) : 0
  }
  readonly property int dayStartHour: Util.clamp(Math.round(Number(setting("dayStartHour", 4)) || 0), 0, 12)
  readonly property var medicationProfile: Doses.medication(store.medication)
  readonly property string medicationId: medicationProfile.id
  readonly property var resolvedWindow: Doses.windowPair(
    setting("windowStart", null), setting("windowEnd", null), medicationProfile)
  readonly property int windowStart: resolvedWindow.start
  readonly property int windowEnd: resolvedWindow.end
  readonly property real activeMedDurationHours: durationOverride > 0 ? durationOverride : medicationProfile.durationHours

  readonly property bool remind: setting("remind", true) === true
  readonly property bool notifyEffectEnd: setting("notifyEffectEnd", true) === true
  readonly property bool celebrationEnabled: setting("celebration", true) === true
  readonly property bool soundEnabled: setting("sound", true) === true
  readonly property bool showCountdown: setting("showCountdown", true) === true

  readonly property string pillGlyph: String.fromCodePoint(0xF0402)
  readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/he4rt-venvanse"
  readonly property string statePath: stateDir + "/doses.json"
  readonly property string soundPath: "/usr/share/sounds/freedesktop/stereo/complete.oga"

  property var store: Doses.emptyStore()
  property bool loaded: false
  property double now: Date.now()
  property var celebrationDose: null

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

  readonly property var todayDoses: Doses.dosesForDay(store.doses, now, dayStartHour)
  readonly property var todayDosesForMed: {
    var list = []
    for (var i = 0; i < todayDoses.length; i++) {
      if (todayDoses[i].med === medicationId) list.push(todayDoses[i])
    }
    return list
  }
  readonly property var todayDose: todayDosesForMed.length > 0 ? todayDosesForMed[todayDosesForMed.length - 1] : null
  readonly property var latestDose: todayDoses.length > 0 ? todayDoses[todayDoses.length - 1] : null
  readonly property bool takenToday: todayDoses.length > 0
  readonly property bool takenSelectedMed: todayDose !== null
  readonly property int todayDoseCount: todayDoses.length
  readonly property int todayDoseCountForMed: todayDosesForMed.length
  readonly property bool takenInWindow: takenSelectedMed && Doses.inWindow(Doses.minutesOfDay(todayDose.at), windowStart, windowEnd, dayStartHour)
  readonly property real durationHours: takenSelectedMed ? Doses.doseDurationHours(todayDose, durationOverride) : activeMedDurationHours
  readonly property var effect: takenSelectedMed ? Doses.doseEffect(todayDose, now, durationOverride) : null
  readonly property var latestEffect: latestDose ? Doses.doseEffect(latestDose, now, durationOverride) : null
  readonly property bool effectActive: effect !== null && effect.phase !== "over"
  readonly property string todayKey: Doses.dayKey(now, dayStartHour)
  readonly property string todayExcuse: !takenToday && store.excused[todayKey] !== undefined ? store.excused[todayKey] : ""
  readonly property bool excusedToday: todayExcuse !== ""
  readonly property var stats: Doses.stats(store.doses, now, dayStartHour, windowStart, windowEnd, store.excused, medicationId)
  readonly property string windowPhase: Doses.windowPhase(now, windowStart, windowEnd, dayStartHour)
  readonly property int minutesToWindowEnd: Doses.minutesUntil(now, windowEnd, dayStartHour)
  readonly property string windowLabel: Doses.minutesLabel(windowStart) + "–" + Doses.minutesLabel(windowEnd)
  readonly property bool pending: loaded && !takenSelectedMed && !excusedToday
  readonly property bool overdue: pending && (windowPhase === "closing" || windowPhase === "late")

  readonly property string barText: {
    var showRemaining = effectActive && showCountdown && !vertical
    return showRemaining ? pillGlyph + " " + Doses.durationLabel(effect.remaining) : pillGlyph
  }

  readonly property string tooltip: {
    if (!store.valid) return "Doses TDAH · arquivo de doses ilegível"
    var label = medicationProfile.label
    if (excusedToday) return label + " · hoje justificado (" + Doses.reasonLabel(todayExcuse) + ")"
    if (!takenSelectedMed) {
      if (takenToday) {
        var last = latestDose
        var lastState = Doses.doseEffect(last, now, durationOverride)
        return label + " · ainda sem dose hoje\nÚltima: " + Doses.medication(last.med).label + " às "
          + Doses.clockLabel(last.at) + " · até " + Doses.clockLabel(lastState.endsAt)
      }
      if (windowPhase === "early") return label + " · a janela abre às " + Doses.minutesLabel(windowStart)
      if (windowPhase === "open") return label + " · hora de tomar (janela até " + Doses.minutesLabel(windowEnd) + ")"
      if (windowPhase === "closing") return label + " · a janela fecha em " + Doses.durationLabel(minutesToWindowEnd * Doses.MINUTE)
      return label + " · passou da janela " + windowLabel
    }

    var lines = [label + " · " + Doses.phaseLabel(effect.phase) + (takenInWindow ? "" : " (fora da janela)")]
    for (var i = 0; i < todayDoses.length; i++) {
      var dose = todayDoses[i]
      var doseState = Doses.doseEffect(dose, now, durationOverride)
      lines.push(Doses.clockLabel(dose.at) + " " + Doses.medication(dose.med).label
        + (doseState.phase === "over" ? " · acabou às " + Doses.clockLabel(doseState.endsAt)
          : " · até " + Doses.clockLabel(doseState.endsAt)))
    }
    if (effectActive) lines.push("faltam " + Doses.durationLabel(effect.remaining) + " da última dose")
    return lines.join("\n")
  }

  // ---- Store.

  function applyText(raw) {
    root.store = Doses.parse(raw)
    root.loaded = true
    root.now = Date.now()
  }

  function save(next) {
    if (!root.loaded || !root.store.valid || next === root.store) return false
    var persisted = persistedStore()
    if (!persisted.valid) return false
    var latest = persisted.store || root.store
    var result = Doses.mergeStoreResult(root.store, next, latest)
    root.store = result.store
    root.now = Date.now()
    if (result.rejected) return false
    storeFile.setText(Doses.serialize(result.store))
    return true
  }

  // Reads the file synchronously before every write. The file is tiny and this
  // only runs on a user action or a once-a-day notification flag, so it is
  // cheaper than losing a dose recorded by another monitor.
  function persistedStore() {
    saveFile.reload()
    saveFile.waitForJob()
    if (!saveFile.loaded) return { valid: true, store: null }
    var raw = String(saveFile.text() || "")
    if (raw.trim() === "") return { valid: true, store: null }
    var parsed = Doses.parse(raw)
    return { valid: parsed.valid, store: parsed.valid ? parsed : null }
  }

  FileView {
    id: storeFile
    path: root.statePath
    watchChanges: true
    atomicWrites: true
    blockWrites: true
    printErrors: false
    onLoaded: root.applyText(text())
    onLoadFailed: root.applyText("")
    onFileChanged: reload()
  }

  FileView {
    id: saveFile
    path: root.statePath
    preload: false
    watchChanges: false
    printErrors: false
  }

  // ---- Actions.

  function take(minutesAgo) {
    var at = Date.now() - Math.max(0, Number(minutesAgo) || 0) * Doses.MINUTE
    return recordDose(at)
  }

  function takeAt(clock) {
    var at = Doses.clockToday(clock, Date.now(), root.dayStartHour)
    if (at < 0) return false
    return recordDose(at)
  }

  function recordDose(at) {
    if (!root.loaded || !root.store.valid) return false
    var firstDoseToday = !root.takenToday
    var medId = root.medicationId
    var when = Math.round(Number(at))
    var next = Doses.addDose(root.store, at, root.dayStartHour, medId)
    if (next === root.store) return false
    if (!save(next)) return false
    if (firstDoseToday) celebrate({ at: when, med: medId })
    return true
  }

  function undo() {
    if (!root.todayDose) return
    save(Doses.removeDoseAt(root.store, root.todayDose.at))
  }

  function removeDose(at) {
    save(Doses.removeDoseAt(root.store, at))
  }

  function shift(deltaMinutes) {
    if (!root.todayDose) return
    save(Doses.shiftDose(root.store, root.todayDose.at, Date.now(), root.dayStartHour, deltaMinutes))
  }

  function chooseMedication(id) {
    if (!Doses.isMedication(id)) return false
    if (id === root.medicationId) return true
    if (!root.loaded || !root.store.valid) return false
    return save(Doses.withMedication(root.store, id))
  }

  function excuse(day, reason) {
    var next = Doses.withExcuse(root.store, day, reason, Date.now(), root.dayStartHour)
    if (next === root.store) return false
    return save(next)
  }

  function removeExcuse(day) {
    save(Doses.withoutExcuse(root.store, day))
  }

  function celebrate(dose) {
    var recorded = dose || root.todayDose
    var recordedEffect = recorded ? Doses.doseEffect(recorded, Date.now(), root.durationOverride) : root.effect
    var label = recorded ? Doses.medication(recorded.med).label : root.medicationProfile.label
    root.celebrationDose = recorded
    var celebrationAllowed = root.celebrationEnabled && Style.duration(100) > 0
    if (!celebrationAllowed) {
      notify("normal", label + " tomado", "Foco até " + Doses.clockLabel(recordedEffect ? recordedEffect.endsAt : Date.now()) + ".", false)
      return
    }
    celebrationLoader.active = true
    if (celebrationLoader.item) startCelebration()
  }

  function startCelebration() {
    var item = celebrationLoader.item
    if (!item) return
    var recorded = root.celebrationDose
    var recordedEffect = recorded ? Doses.doseEffect(recorded, Date.now(), root.durationOverride) : root.effect
    item.endsLabel = recordedEffect ? Doses.clockLabel(recordedEffect.endsAt) : ""
    item.durationHours = recorded ? Doses.doseDurationHours(recorded, root.durationOverride) : root.durationHours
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
    var argv = ["omarchy-notification-send", "--app-name", "Doses TDAH", "-g", root.pillGlyph, "-u", urgency, headline, description]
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
    var label = root.medicationProfile.label

    var lastCallDue = root.remind && root.pending && root.windowPhase === "closing" && root.store.lastCallOn !== today
    var openReminderDue = root.remind && root.pending && root.windowPhase === "open" && root.store.remindedOn !== today
    if (lastCallDue) {
      if (!save(Doses.withStoreFields(root.store, { remindedOn: today, lastCallOn: today }))) return
      notify("critical", "Última chamada · " + label,
        "A janela fecha às " + Doses.minutesLabel(root.windowEnd) + ". Depois disso o efeito invade a noite.", true)
    } else if (openReminderDue) {
      if (!save(Doses.withStoreFields(root.store, { remindedOn: today }))) return
      notify("normal", "Hora da dose · " + label, "Janela aberta até " + Doses.minutesLabel(root.windowEnd) + ".", true)
    }

    var endedDose = root.latestDose
    var endedEffect = root.latestEffect
    var effectJustEnded = root.notifyEffectEnd && endedEffect !== null && endedEffect.phase === "over"
      && root.now - endedEffect.endsAt < 2 * Doses.HOUR && root.store.endNotifiedAt !== endedDose.at
    if (effectJustEnded) {
      if (!save(Doses.withStoreFields(root.store, { endNotifiedAt: endedDose.at }))) return
      notify("low", "Efeito do " + Doses.medication(endedDose.med).label + " acabou",
        "Última dose às " + Doses.clockLabel(endedDose.at) + ". Hora de desacelerar.", false)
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
    function takeAt(clock: string): string { return root.takeAt(clock) ? "ok" : "horário inválido, no futuro ou repetido" }
    function undo(): void { root.undo() }
    function medication(): string { return root.medicationId }
    function setMedication(id: string): string { return root.chooseMedication(id) ? "ok" : "medicação desconhecida ou arquivo de doses inválido" }
    function excuse(reason: string): string { return root.excuse(root.todayKey, reason) ? "ok" : "hoje já tem dose ou o motivo está vazio" }
    function excuseDay(day: string, reason: string): string { return root.excuse(day, reason) ? "ok" : "dia inválido, no futuro ou com dose, ou motivo vazio" }
    function unexcuse(day: string): void { root.removeExcuse(day) }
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

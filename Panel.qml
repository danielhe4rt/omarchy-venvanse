import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Doses.js" as Doses

Panel {
  id: root
  moduleName: "he4rt.venvanse"
  ipcTarget: "he4rt.venvanse"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  readonly property var host: hostWidget
  readonly property bool storeValid: host ? host.store.valid : true
  readonly property var todayDose: host ? host.todayDose : null
  readonly property bool takenToday: todayDose !== null
  readonly property bool overdue: host ? host.overdue : false
  readonly property string todayKey: host ? host.todayKey : ""
  readonly property string todayExcuse: host ? host.todayExcuse : ""
  readonly property bool excusedToday: todayExcuse !== ""
  readonly property bool canTake: !takenToday && !excusedToday
  readonly property var effect: host ? host.effect : null
  readonly property var stats: host ? host.stats : Doses.stats([], Date.now(), 4)
  readonly property var todayCheckin: host ? host.todayCheckin : null
  readonly property var weekly: host ? host.weekly : Doses.weeklySummary(Doses.emptyStore(), Date.now(), 4)
  readonly property real durationHours: host ? host.durationHours : 10
  readonly property int dayStartHour: host ? host.dayStartHour : 4
  readonly property int windowStart: host ? host.windowStart : 8 * 60
  readonly property int windowEnd: host ? host.windowEnd : 13 * 60
  readonly property string windowPhase: host ? host.windowPhase : "open"
  readonly property string windowLabel: host ? host.windowLabel : "08:00–13:00"
  readonly property int minutesToWindowEnd: host ? host.minutesToWindowEnd : 0
  readonly property bool takenInWindow: host ? host.takenInWindow : true
  readonly property double now: host ? host.now : Date.now()
  readonly property string pillGlyph: String.fromCodePoint(0xF0402)
  readonly property string fireGlyph: String.fromCodePoint(0xF0238)

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color accent: host ? host.popColor : Commons.Color.accent
  readonly property color urgent: Commons.Color.urgent
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  property string selectedKey: ""
  readonly property var selectedDay: {
    var days = stats.days
    for (var i = 0; i < days.length; i++) {
      if (days[i].key === selectedKey) return days[i]
    }
    return null
  }

  readonly property string selectedDayLine: {
    if (!selectedDay) return ""
    var label = Doses.dayLabel(selectedDay.key)
    if (selectedDay.taken) return label + " · tomado às " + Doses.minutesLabel(selectedDay.minutes)
    if (selectedDay.excused !== "") return label + " · justificado: " + Doses.reasonLabel(selectedDay.excused)
    return label + " · sem dose"
  }

  readonly property string excuseHint: {
    var count = stats.excusedRecent
    var prompt = "Clique em um dia para ver ou justificar."
    if (count === 0) return prompt
    return (count === 1 ? "1 dia justificado. " : count + " dias justificados. ") + prompt
  }

  readonly property string metaLine: {
    if (!storeValid) return "arquivo de doses ilegível"
    if (takenToday) return "tomado às " + Doses.clockLabel(todayDose.at) + (takenInWindow ? " · dentro da janela" : " · fora da janela")
    if (excusedToday) return "dia justificado · " + Doses.reasonLabel(todayExcuse)
    if (windowPhase === "early") return "a janela abre às " + Doses.minutesLabel(windowStart)
    if (windowPhase === "open") return "hora de tomar · janela até " + Doses.minutesLabel(windowEnd)
    if (windowPhase === "closing") return "última chamada · fecha em " + Doses.durationLabel(minutesToWindowEnd * Doses.MINUTE)
    return "passou da janela " + windowLabel
  }

  readonly property string takeNowLine: {
    var peak = Doses.clockLabel(now + Doses.peakHours(durationHours) * Doses.HOUR)
    var end = Doses.clockLabel(now + durationHours * Doses.HOUR)
    if (windowPhase === "late")
      return "Passou da janela. Se tomar agora, o efeito vai até " + end + " e pode atrapalhar o sono."
    if (windowPhase === "early")
      return "Ainda é cedo: a janela abre às " + Doses.minutesLabel(windowStart) + ". Se tomar agora, o efeito vai até " + end + "."
    return "Se tomar agora, o pico vem às " + peak + " e o efeito vai até " + end + "."
  }

  readonly property string phaseBadge: effect ? Doses.phaseLabel(effect.phase) : ""

  function open() {
    if (host) host.now = Date.now()
    root.selectedKey = ""
    root.controller.show()
  }

  function take(minutesAgo) { if (host) host.take(minutesAgo) }
  function shift(deltaMinutes) { if (host) host.shift(deltaMinutes) }
  function undo() { if (host) host.undo() }
  function excuse(day, reason) { if (host) host.excuse(day, reason) }
  function removeExcuse(day) { if (host) host.removeExcuse(day) }
  function setLab(lab) { if (host) host.setDoseDetails(root.todayKey, { lab: lab }) }
  function setDoseMg(mg) { if (host) host.setDoseDetails(root.todayKey, { doseMg: mg }) }
  function checkinScore(group, id, score) { if (host) host.checkinScore(root.todayKey, group, id, score) }
  function checkinPatch(patch) { if (host) host.checkin(root.todayKey, patch) }
  function scoreOf(group, id) {
    return root.todayCheckin && root.todayCheckin[group] && root.todayCheckin[group][id] !== undefined
      ? root.todayCheckin[group][id] : -1
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    centerOnBar: false
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: PanelKeyCatcher {
      id: keyCatcher
      implicitHeight: column.implicitHeight
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function (direction) { root.switchPanel(direction) }
      onReturnRequested: if (root.canTake) root.take(0)
      onTextKey: function (t) {
        if (t === " " && root.canTake) root.take(0)
        if (t === "-") root.shift(-15)
        if (t === "+" || t === "=") root.shift(15)
      }

      Flickable {
        id: scroll
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        Column {
          id: column
          width: scroll.width
          spacing: Style.space(14)

          PanelHero {
            title: "Venvanse"
            meta: root.metaLine
            detail: root.phaseBadge
            foreground: root.foreground
            fontFamily: root.fontFamily
            iconComponent: Component {
              Capsule {
                width: Style.space(40)
                height: Style.space(17)
                rotation: -35
                filled: root.takenToday
                capColor: root.overdue ? root.urgent : root.accent
                bodyColor: root.foreground
                opacity: root.takenToday || root.overdue ? 1 : 0.55
              }
            }
          }

          // ---- Today, taken.

          Column {
            width: parent.width
            spacing: Style.space(10)
            visible: root.takenToday

            Row {
              spacing: Style.space(10)
              visible: root.effect !== null && root.effect.phase !== "over"

              Text {
                textFormat: Text.PlainText
                text: root.effect ? Doses.durationLabel(root.effect.remaining) : ""
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.displayLarge
                font.bold: true
              }

              Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(2)

                Text {
                  textFormat: Text.PlainText
                  text: "de foco restantes"
                  color: Util.alpha(root.foreground, 0.75)
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                }

                Text {
                  textFormat: Text.PlainText
                  text: root.effect ? "acaba às " + Doses.clockLabel(root.effect.endsAt) : ""
                  color: root.accent
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
                }
              }
            }

            Text {
              textFormat: Text.PlainText
              visible: root.effect !== null && root.effect.phase === "over"
              text: root.effect ? "O efeito acabou às " + Doses.clockLabel(root.effect.endsAt) + "." : ""
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.heading
              font.bold: true
            }

            EffectCurve {
              width: parent.width
              height: Style.space(110)
              doseAt: root.todayDose ? root.todayDose.at : Date.now()
              now: root.now
              durationHours: root.durationHours
              accent: root.accent
              foreground: root.foreground
              fontFamily: root.fontFamily
              fontSize: Style.font.caption
            }

            Text {
              textFormat: Text.PlainText
              width: parent.width
              text: root.effect ? Doses.phaseHint(root.effect.phase) : ""
              color: Util.alpha(root.foreground, 0.7)
              wrapMode: Text.WordWrap
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            Item {
              width: parent.width
              height: undoButton.implicitHeight

              Row {
                spacing: Style.space(6)

                Button {
                  text: "−15 min"
                  bordered: true
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                  tooltipText: "Tomei 15 minutos antes"
                  onClicked: root.shift(-15)
                }

                Button {
                  text: "+15 min"
                  bordered: true
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                  tooltipText: "Tomei 15 minutos depois"
                  onClicked: root.shift(15)
                }
              }

              Button {
                id: undoButton
                anchors.right: parent.right
                text: "Desfazer"
                iconText: String.fromCodePoint(0xF054C)
                foreground: Util.alpha(root.foreground, 0.75)
                fontFamily: root.fontFamily
                onClicked: root.undo()
              }
            }
          }

          // ---- Today, excused.

          Column {
            width: parent.width
            spacing: Style.space(8)
            visible: root.excusedToday

            Text {
              textFormat: Text.PlainText
              width: parent.width
              text: "Justificado: " + Doses.reasonLabel(root.todayExcuse)
              color: root.foreground
              wrapMode: Text.WordWrap
              font.family: root.fontFamily
              font.pixelSize: Style.font.heading
              font.bold: true
            }

            Text {
              textFormat: Text.PlainText
              width: parent.width
              text: "Sem lembretes hoje. A sequência não quebra e o dia não conta na adesão."
              color: Util.alpha(root.foreground, 0.7)
              wrapMode: Text.WordWrap
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            Button {
              text: "Desfazer"
              iconText: String.fromCodePoint(0xF054C)
              foreground: Util.alpha(root.foreground, 0.75)
              fontFamily: root.fontFamily
              onClicked: root.removeExcuse(root.todayKey)
            }
          }

          // ---- Today, not taken yet.

          Column {
            width: parent.width
            spacing: Style.space(10)
            visible: root.canTake && root.storeValid

            Button {
              width: parent.width
              text: "Tomei agora"
              iconText: root.pillGlyph
              bordered: true
              foreground: root.overdue ? root.urgent : root.foreground
              accent: root.overdue ? root.urgent : root.accent
              background: Util.alpha(root.overdue ? root.urgent : root.accent, 0.16)
              fontFamily: root.fontFamily
              fontSize: Style.font.heading
              iconSize: Style.font.heading
              verticalPadding: Style.space(10)
              onClicked: root.take(0)
            }

            Row {
              spacing: Style.space(6)

              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "Esqueci de marcar:"
                color: Util.alpha(root.foreground, 0.6)
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
              }

              Repeater {
                model: [15, 30, 60]

                Button {
                  required property int modelData
                  text: "há " + Doses.deltaLabel(modelData)
                  bordered: true
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                  fontSize: Style.font.bodySmall
                  onClicked: root.take(modelData)
                }
              }
            }

            EffectCurve {
              width: parent.width
              height: Style.space(96)
              preview: true
              doseAt: root.now
              now: root.now
              durationHours: root.durationHours
              accent: root.overdue ? root.urgent : root.accent
              foreground: root.foreground
              fontFamily: root.fontFamily
              fontSize: Style.font.caption
            }

            Text {
              textFormat: Text.PlainText
              width: parent.width
              text: root.takeNowLine
              color: root.windowPhase === "late" ? root.urgent : Util.alpha(root.foreground, 0.7)
              wrapMode: Text.WordWrap
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            ExcuseChooser {
              width: parent.width
              label: "Hoje não vou tomar:"
              foreground: root.foreground
              fontFamily: root.fontFamily
              onChosen: function (reason) { root.excuse(root.todayKey, reason) }
            }
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            visible: !root.storeValid
            text: "Não consegui ler ~/.local/state/he4rt-venvanse/doses.json. Corrija ou apague o arquivo; nada será gravado até lá."
            color: root.urgent
            wrapMode: Text.WordWrap
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }

          // ---- Daily check-in: side effects, benefits, lab.

          Column {
            width: parent.width
            spacing: Style.space(8)
            visible: root.takenToday && root.storeValid

            PanelSeparator { foreground: root.foreground }

            PanelSectionHeader {
              text: "COMO FOI HOJE?"
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Text {
              textFormat: Text.PlainText
              width: parent.width
              wrapMode: Text.WordWrap
              text: "Laboratório de hoje: " + (root.todayDose && root.todayDose.lab ? root.todayDose.lab : "não registrado")
                + (root.todayDose && root.todayDose.doseMg ? " · " + root.todayDose.doseMg + " mg" : "")
                + ". Troque só quando abrir caixa nova; o próximo dia herda."
              color: Util.alpha(root.foreground, 0.7)
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            Flow {
              width: parent.width
              spacing: Style.space(6)

              Repeater {
                model: Doses.COMMON_LABS

                Button {
                  required property var modelData
                  text: modelData
                  bordered: true
                  foreground: root.todayDose && root.todayDose.lab === modelData ? root.accent : root.foreground
                  fontFamily: root.fontFamily
                  fontSize: Style.font.bodySmall
                  onClicked: root.setLab(modelData)
                }
              }

              Repeater {
                model: [30, 50, 70]

                Button {
                  required property int modelData
                  text: modelData + " mg"
                  bordered: true
                  foreground: root.todayDose && root.todayDose.doseMg === modelData ? root.accent : root.foreground
                  fontFamily: root.fontFamily
                  fontSize: Style.font.bodySmall
                  onClicked: root.setDoseMg(modelData)
                }
              }
            }

            Text {
              textFormat: Text.PlainText
              width: parent.width
              wrapMode: Text.WordWrap
              text: "Efeitos de hoje, de 0 (nenhum) a 3 (forte). Sem marcar fica sem dado, não vira zero."
              color: Util.alpha(root.foreground, 0.6)
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            Repeater {
              model: Doses.SIDE_EFFECTS

              Row {
                required property var modelData
                width: parent.width
                spacing: Style.space(6)

                Text {
                  textFormat: Text.PlainText
                  width: parent.width - Style.space(150)
                  anchors.verticalCenter: parent.verticalCenter
                  text: modelData.label
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }

                Repeater {
                  model: [0, 1, 2, 3]

                  Button {
                    required property int modelData
                    text: String(modelData)
                    bordered: true
                    foreground: root.scoreOf("effects", parent.modelData.id) === modelData ? root.accent : root.foreground
                    fontFamily: root.fontFamily
                    fontSize: Style.font.bodySmall
                    onClicked: root.checkinScore("effects", parent.modelData.id, modelData)
                  }
                }
              }
            }

            Repeater {
              model: Doses.BENEFITS

              Row {
                required property var modelData
                width: parent.width
                spacing: Style.space(6)

                Text {
                  textFormat: Text.PlainText
                  width: parent.width - Style.space(150)
                  anchors.verticalCenter: parent.verticalCenter
                  text: modelData.label
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }

                Repeater {
                  model: [0, 1, 2, 3]

                  Button {
                    required property int modelData
                    text: String(modelData)
                    bordered: true
                    foreground: root.scoreOf("benefits", parent.modelData.id) === modelData ? root.accent : root.foreground
                    fontFamily: root.fontFamily
                    fontSize: Style.font.bodySmall
                    onClicked: root.checkinScore("benefits", parent.modelData.id, modelData)
                  }
                }
              }
            }

            Flow {
              width: parent.width
              spacing: Style.space(6)

              Button {
                text: "Cafeína: " + (!root.todayCheckin || !root.todayCheckin.caffeine ? "–"
                  : root.todayCheckin.caffeine === "none" ? "nenhuma"
                  : root.todayCheckin.caffeine === "some" ? "pouca" : "muita")
                bordered: true
                foreground: root.foreground
                fontFamily: root.fontFamily
                fontSize: Style.font.bodySmall
                onClicked: {
                  var current = root.todayCheckin ? root.todayCheckin.caffeine : ""
                  root.checkinPatch({ caffeine: current === "none" ? "some" : current === "some" ? "much" : "none" })
                }
              }

              Button {
                text: "Comeu antes: " + (!root.todayCheckin || root.todayCheckin.ateBefore === undefined ? "–" : root.todayCheckin.ateBefore ? "sim" : "não")
                bordered: true
                foreground: root.foreground
                fontFamily: root.fontFamily
                fontSize: Style.font.bodySmall
                onClicked: root.checkinPatch({ ateBefore: !(root.todayCheckin && root.todayCheckin.ateBefore === true) })
              }

              Button {
                text: "Exercício: " + (!root.todayCheckin || root.todayCheckin.exercised === undefined ? "–" : root.todayCheckin.exercised ? "sim" : "não")
                bordered: true
                foreground: root.foreground
                fontFamily: root.fontFamily
                fontSize: Style.font.bodySmall
                onClicked: root.checkinPatch({ exercised: !(root.todayCheckin && root.todayCheckin.exercised === true) })
              }

              Button {
                text: "Folga: " + (!root.todayCheckin || root.todayCheckin.dayOff === undefined ? "–" : root.todayCheckin.dayOff ? "sim" : "não")
                bordered: true
                foreground: root.foreground
                fontFamily: root.fontFamily
                fontSize: Style.font.bodySmall
                onClicked: root.checkinPatch({ dayOff: !(root.todayCheckin && root.todayCheckin.dayOff === true) })
              }
            }
          }

          // ---- Weekly dashboard.

          Column {
            width: parent.width
            spacing: Style.space(8)
            visible: root.storeValid

            PanelSeparator { foreground: root.foreground }

            PanelSectionHeader {
              text: "SEMANA E LABORATÓRIO"
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Repeater {
              model: Doses.weeklyLines(root.weekly)

              Text {
                required property var modelData
                textFormat: Text.PlainText
                width: parent.width
                wrapMode: Text.WordWrap
                text: modelData
                color: Util.alpha(root.foreground, 0.75)
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
              }
            }
          }

          // ---- Most likely time.

          PanelSeparator { foreground: root.foreground }

          PanelSectionHeader {
            text: "HORÁRIO MAIS PROVÁVEL"
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            visible: root.stats.total === 0
            text: "Sem dados ainda. As métricas aparecem depois da primeira dose."
            color: Util.alpha(root.foreground, 0.6)
            wrapMode: Text.WordWrap
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }

          Column {
            width: parent.width
            spacing: Style.space(10)
            visible: root.stats.total > 0

            Row {
              spacing: Style.space(14)

              Text {
                textFormat: Text.PlainText
                text: Doses.minutesLabel(root.stats.likelyMinutes)
                color: root.accent
                font.family: root.fontFamily
                font.pixelSize: Style.font.displayLarge
                font.bold: true
              }

              Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(2)

                Text {
                  textFormat: Text.PlainText
                  text: {
                    var mean = "média " + Doses.minutesLabel(root.stats.meanMinutes)
                    var enoughForSpread = root.stats.total >= 3
                    return enoughForSpread ? mean + " · varia ±" + Doses.deltaLabel(root.stats.spreadMinutes) : mean
                  }
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                }

                Text {
                  textFormat: Text.PlainText
                  text: "efeito costuma ir até " + Doses.minutesLabel(root.stats.likelyMinutes + root.durationHours * 60)
                  color: Util.alpha(root.foreground, 0.6)
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }
              }
            }

            HourBars {
              width: parent.width
              hourCounts: root.stats.hourCounts
              peakHour: root.stats.peakHour
              likelyMinutes: root.stats.likelyMinutes
              dayStartHour: root.dayStartHour
              windowStart: root.windowStart
              windowEnd: root.windowEnd
              accent: root.accent
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Text {
              textFormat: Text.PlainText
              width: parent.width
              wrapMode: Text.WordWrap
              text: {
                var peak = root.stats.peakHour
                var share = Math.round(root.stats.peakShare * 100)
                var line = Math.round(root.stats.inWindowShare * 100) + "% das doses dentro da janela " + root.windowLabel + ". "
                  + share + "% entre " + Doses.minutesLabel(peak * 60) + " e " + Doses.minutesLabel(peak * 60 + 59) + "."
                var hasBothKinds = root.stats.weekdayMinutes >= 0 && root.stats.weekendMinutes >= 0
                var weekendShift = Math.abs(root.stats.weekendDelta) >= 20
                if (hasBothKinds && weekendShift) {
                  line += " No fim de semana você toma " + Doses.deltaLabel(root.stats.weekendDelta)
                    + (root.stats.weekendDelta > 0 ? " mais tarde" : " mais cedo") + "."
                }
                return line
              }
              color: Util.alpha(root.foreground, 0.7)
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
          }

          // ---- Last 30 days.

          PanelSeparator { foreground: root.foreground }

          PanelSectionHeader {
            text: "ÚLTIMOS 30 DIAS"
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          DayStrip {
            width: parent.width
            days: root.stats.days
            likelyMinutes: root.stats.likelyMinutes
            selectedKey: root.selectedKey
            onDayClicked: function (key) { root.selectedKey = root.selectedKey === key ? "" : key }
            accent: root.accent
            outsideColor: root.urgent
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            visible: root.selectedDay === null
            text: root.excuseHint
            color: Util.alpha(root.foreground, 0.6)
            wrapMode: Text.WordWrap
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }

          Column {
            width: parent.width
            spacing: Style.space(6)
            visible: root.selectedDay !== null

            Text {
              textFormat: Text.PlainText
              width: parent.width
              text: root.selectedDayLine
              color: root.foreground
              wrapMode: Text.WordWrap
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
              font.bold: true
            }

            ExcuseChooser {
              width: parent.width
              visible: root.selectedDay !== null && !root.selectedDay.taken && root.selectedDay.excused === ""
              label: "Justificar este dia:"
              foreground: root.foreground
              fontFamily: root.fontFamily
              onChosen: function (reason) { root.excuse(root.selectedKey, reason) }
            }

            Button {
              visible: root.selectedDay !== null && root.selectedDay.excused !== ""
              text: "Remover justificativa"
              bordered: true
              foreground: root.foreground
              fontFamily: root.fontFamily
              fontSize: Style.font.bodySmall
              onClicked: root.removeExcuse(root.selectedKey)
            }
          }

          Row {
            width: parent.width

            Repeater {
              model: [
                { value: root.fireGlyph + " " + root.stats.streak, label: root.stats.streak === 1 ? "dia seguido" : "dias seguidos", detail: "recorde " + root.stats.bestStreak },
                { value: root.stats.expectedDays > 0 ? Math.round(root.stats.adherence * 100) + "%" : "–", label: "adesão", detail: root.stats.takenInWindow + " de " + root.stats.expectedDays + " dias" },
                { value: Math.round(root.stats.inWindowShare * 100) + "%", label: "na janela", detail: root.windowLabel },
                { value: String(root.stats.total), label: root.stats.total === 1 ? "dose" : "doses", detail: "no total" }
              ]

              Column {
                required property var modelData
                width: parent.width / 4
                spacing: Style.space(1)

                Text {
                  textFormat: Text.PlainText
                  text: modelData.value
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.display
                  font.bold: true
                }

                Text {
                  textFormat: Text.PlainText
                  text: modelData.label
                  color: Util.alpha(root.foreground, 0.75)
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }

                Text {
                  textFormat: Text.PlainText
                  text: modelData.detail
                  color: Util.alpha(root.foreground, 0.45)
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
              }
            }
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            text: root.takenToday ? "−/+ ajusta o horário · Esc fecha"
              : root.excusedToday ? "Esc fecha"
              : "Enter ou Espaço marca a dose · Esc fecha"
            color: Util.alpha(root.foreground, 0.4)
            horizontalAlignment: Text.AlignRight
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }
        }
      }
    }
  }
}

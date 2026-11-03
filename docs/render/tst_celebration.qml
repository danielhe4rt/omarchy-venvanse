import QtQuick
import QtTest
import ".."

Rectangle {
  id: top
  width: 720
  height: 450
  color: "#1f1f28"

  Celebration {
    id: celebration
    anchors.fill: parent
    endsLabel: "19:12"
    durationHours: 10
    streak: 12
    fontFamily: "JetBrainsMono Nerd Font"
    pop: "#7e9cd8"
    confetti: ["#7e9cd8", "#c34043", "#98bb6c", "#e6c384", "#957fb8", "#7aa89f"]
  }

  TestCase {
    name: "render"
    when: top.width > 0

    function test_frames() {
      celebration.play()
      for (var frame = 0; frame * 66 <= 3800; frame++) {
        celebration.elapsed = frame * 66
        wait(25)
        var number = (frame < 10 ? "00" : frame < 100 ? "0" : "") + frame
        grabImage(top).save(Qt.resolvedUrl("../frames/" + number + ".png").toString().replace("file://", ""))
      }
    }
  }
}

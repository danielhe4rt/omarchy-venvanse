#!/bin/bash
set -euo pipefail

tests_dir=$(cd "$(dirname "$0")" && pwd)

node "$tests_dir/doses.test.mjs"
QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner \
  -import "$tests_dir/qml/stubs" -input "$tests_dir/qml/tst_panel.qml"

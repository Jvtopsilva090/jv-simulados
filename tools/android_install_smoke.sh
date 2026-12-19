#!/usr/bin/env bash
set -euo pipefail
apk=${1:?Informe o caminho do APK}
package=br.com.jvsimulados.jv_simulados_flutter
test -f "$apk"
adb wait-for-device
adb install "$apk"
adb shell am start -W -n "$package/.MainActivity" | tee /tmp/jv-launch.txt
grep -q 'Status: ok' /tmp/jv-launch.txt
sleep 8
adb shell pidof "$package" >/dev/null
echo 'APK instalado e processo do aplicativo em execução.'

#!/bin/bash
# Bulutta: uydurma sayfa sunucusu + sanal iPhone'da arayüz denemeleri + ekran görüntüleri
set -uo pipefail
YALNIZ=${YALNIZ:-}
mkdir -p deneme
CIHAZ=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
d = json.load(sys.stdin)["devices"]
for k in sorted((k for k in d if ".iOS-" in k), key=lambda k: [int(x) for x in k.split(".iOS-")[1].split("-")], reverse=True):
    tel = [x for x in d[k] if x["name"].startswith("iPhone")]
    if tel: print(tel[0]["udid"]); break')
xcrun simctl boot "$CIHAZ"; xcrun simctl bootstatus "$CIHAZ" -b
python3 "${SUNUCU_BETIGI:-araclar/deneme_sunucu.py}" > deneme/sunucu.txt 2>&1 &
SUNUCU=$!
for KAC in 1 2; do # sınayıcı bazen hiç açılmıyor (bulut aksaklığı)
  xcrun simctl keychain "$CIHAZ" reset; xcrun simctl uninstall "$CIHAZ" com.pckumanda.app # ikinci tur da baştan başlasın
  xcodebuild test -project PCKumanda.xcodeproj -scheme PCKumanda -destination "id=$CIHAZ" -derivedDataPath build/sim $(for t in $YALNIZ; do echo "-only-testing:$t"; done) \
    -resultBundlePath deneme/testler$KAC.xcresult -test-timeouts-enabled YES -default-test-execution-time-allowance 600 \
    2>&1 | tee deneme/testler$KAC.txt | grep --line-buffered -E "${SESSIZ:+DEGIL}error:|Test Case|Executed"
  SONUC=${PIPESTATUS[0]}
  xcrun xcresulttool export attachments --path deneme/testler$KAC.xcresult --output-path deneme/ekran$KAC || true
  [ $SONUC = 0 ] || grep -q "Test Case .* failed" deneme/testler$KAC.txt && break # gerçek hata: baştan koşmak yalnız süre yer
done
# bildirim eki: çalıştı mı, düştü mü
xcrun simctl spawn "$CIHAZ" log show --last 90m --style compact --info --predicate 'process == "Bildirim" OR eventMessage CONTAINS "com.pckumanda.app.bildirim" OR (process == "SpringBoard" AND category CONTAINS "ervice")' 2>/dev/null | cut -c1-600 | tail -400 > deneme/ek.txt
cp ~/Library/Logs/DiagnosticReports/*Bildirim* ~/Library/Logs/DiagnosticReports/*PCKumanda* deneme/ 2>/dev/null
kill $SUNUCU
exit $SONUC

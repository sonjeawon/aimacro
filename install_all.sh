#!/bin/bash
# DindenTiktok 버전2 - PC에 연결된 모든 폰에 업데이트 + 권한 + 홈으로 가기
# 사용법 (Git Bash, 한 줄):
#   curl -sL https://raw.githubusercontent.com/sonjeawon/aimacro/main/install_all.sh | bash
#   -> GitHub에서 최신 APK를 받아서 연결된 모든 폰에 설치
#   또는 install_all.bat 더블클릭 (같은 폴더의 aimacro*.apk 자동 사용)
#   adb가 PATH에 없으면 앞에 ADB=/c/platform-tools/adb.exe 를 붙이기

ADB="${ADB:-adb}"
APK="${1:-}"
PKG=com.aismart.macro
SVC=com.aismart.macro/com.aismart.macro.MacroService2
OLD=com.aismart.macro/com.aismart.macro.MacroService

# 파일로 실행했으면 같은 폴더의 aimacro*.apk 중 가장 최신 파일을 자동으로 사용 (이름에 (1) 붙어도 됨)
if [ -z "$APK" ] && [ -f "${BASH_SOURCE[0]:-}" ]; then
  DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  APK="$(ls -t "$DIR"/aimacro*.apk 2>/dev/null | head -n 1)"
  [ -n "$APK" ] && echo "APK 파일 사용: $APK"
fi
if [ -z "$APK" ]; then
  APK="${TEMP:-/tmp}/aimacro_latest.apk"
  echo "최신 APK 받는 중..."
  if ! curl -sL -o "$APK" https://raw.githubusercontent.com/sonjeawon/aimacro/main/aimacro.apk; then
    echo "APK 다운로드 실패"
    exit 1
  fi
fi
if [ ! -s "$APK" ]; then
  echo "APK 파일이 없어요: $APK"
  exit 1
fi

DEVICES=$("$ADB" devices | awk 'NR>1 && $2=="device"{print $1}')
if [ -z "$DEVICES" ]; then
  echo "연결된 폰이 없어요 (adb devices 확인)"
  exit 1
fi

echo "대상 폰: $(echo "$DEVICES" | wc -l)대"

for d in $DEVICES; do
  (
    echo "[$d] 설치 중..."
    ok=""
    for try in 1 2 3; do
      out=$("$ADB" -s "$d" install -r "$APK" 2>&1)
      if echo "$out" | grep -q "Success"; then ok=1; break; fi
      sleep 3
    done
    if [ -n "$ok" ]; then
      echo "[$d] 설치 완료"
    else
      echo "[$d] 설치 실패: $(echo "$out" | tail -n 1)"
      exit 0
    fi

    # 권한: 다른 앱 위에 표시, 앱 설치 허용(자동 업데이트용), 배터리 최적화 제외
    "$ADB" -s "$d" shell appops set $PKG SYSTEM_ALERT_WINDOW allow >/dev/null 2>&1
    "$ADB" -s "$d" shell appops set $PKG REQUEST_INSTALL_PACKAGES allow >/dev/null 2>&1
    "$ADB" -s "$d" shell dumpsys deviceidle whitelist +$PKG >/dev/null 2>&1
    # 화면 캡처 승인 창 안 뜨게 (업데이트해도 유지)
    "$ADB" -s "$d" shell appops set $PKG PROJECT_MEDIA allow >/dev/null 2>&1

    # 접근성 다시 붙이기: 껐다가 다시 켬 (설정엔 켜져 있는데 실제로 안 붙는 상태 풀기, 다른 앱 접근성은 유지)
    acc_on() {
      cur=$("$ADB" -s "$d" shell settings get secure enabled_accessibility_services | tr -d '\r')
      others=$(echo "$cur" | tr ':' '\n' | grep -v "^$SVC$" | grep -v "^$OLD$" | grep -v '^null$' | grep -v '^$' | paste -sd: -)
      "$ADB" -s "$d" shell settings put secure enabled_accessibility_services "${others:-null}"
      sleep 1
      "$ADB" -s "$d" shell settings put secure enabled_accessibility_services "${others:+$others:}$SVC"
      "$ADB" -s "$d" shell settings put secure accessibility_enabled 1
    }
    bound() { sleep 4; "$ADB" -s "$d" shell dumpsys accessibility | tr -d '\r' | sed -n '/bound services/,/}/p' | grep -q "aismart"; }
    acc_on
    if ! bound; then
      # 폰이 '문제 있는 서비스'로 묶어둔 상태 → 앱을 잠깐 비활성화했다가 다시 켜서 풀고 접근성 다시 붙임 (데이터·설정 유지)
      "$ADB" -s "$d" shell pm disable-user --user 0 $PKG >/dev/null 2>&1
      sleep 1
      "$ADB" -s "$d" shell pm enable $PKG >/dev/null 2>&1
      "$ADB" -s "$d" shell appops set $PKG SYSTEM_ALERT_WINDOW allow >/dev/null 2>&1
      "$ADB" -s "$d" shell appops set $PKG PROJECT_MEDIA allow >/dev/null 2>&1
      acc_on
      if bound; then echo "[$d] 접근성 다시 붙음"; else echo "[$d] 접근성 연결 안 됨 ← 이 폰 확인 필요"; fi
    fi

    # 일련번호(adb serial)와 고유번호를 앱이 읽을 수 있게 저장
    sn=$("$ADB" -s "$d" shell getprop ril.serialnumber | tr -d '\r')
    [ -z "$sn" ] && sn="$d"
    "$ADB" -s "$d" shell settings put global aimacro_serial "$sn" >/dev/null 2>&1

    # 홈으로 가기
    "$ADB" -s "$d" shell input keyevent KEYCODE_HOME
    echo "[$d] 완료"
  ) &
  # 한꺼번에 너무 많이 설치하면 실패해서 6대씩 나눠서 설치
  while [ "$(jobs -rp | wc -l)" -ge 6 ]; do sleep 1; done
done
wait
echo "모든 폰 끝"

#!/bin/bash
# DindenTiktok 버전2 - PC에 연결된 모든 폰에 업데이트 + 권한 + 홈으로 가기
# 사용법 (Git Bash, 한 줄):
#   curl -sL https://raw.githubusercontent.com/sonjeawon/aimacro/main/install_all.sh | bash
#   -> GitHub에서 최신 APK를 받아서 연결된 모든 폰에 설치
#   adb가 PATH에 없으면 앞에 ADB=/c/platform-tools/adb.exe 를 붙이기
#   기기번호를 PC에서 한꺼번에 넣으려면 C:\apk\numbers.txt 에 "일련번호 기기번호" 를 한 줄씩
#   (예: R58N12ABCDE 3)  -> 앱 화면/디스코드 로그에 그 번호가 나와요

ADB="${ADB:-adb}"
APK="${1:-}"
PKG=com.aismart.macro
SVC=com.aismart.macro/com.aismart.macro.MacroService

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
    if "$ADB" -s "$d" install -r "$APK" >/dev/null 2>&1; then
      echo "[$d] 설치 완료"
    else
      echo "[$d] 설치 실패"
      exit 0
    fi

    # 권한: 다른 앱 위에 표시, 앱 설치 허용(자동 업데이트용), 배터리 최적화 제외
    "$ADB" -s "$d" shell appops set $PKG SYSTEM_ALERT_WINDOW allow >/dev/null 2>&1
    "$ADB" -s "$d" shell appops set $PKG REQUEST_INSTALL_PACKAGES allow >/dev/null 2>&1
    "$ADB" -s "$d" shell dumpsys deviceidle whitelist +$PKG >/dev/null 2>&1

    # 접근성 켜기 (다른 앱 접근성은 그대로 유지)
    cur=$("$ADB" -s "$d" shell settings get secure enabled_accessibility_services | tr -d '\r')
    case "$cur" in
      *"$SVC"*) new="" ;;
      ""|null) new="$SVC" ;;
      *) new="$cur:$SVC" ;;
    esac
    if [ -n "$new" ]; then
      "$ADB" -s "$d" shell settings put secure enabled_accessibility_services "$new"
    fi
    "$ADB" -s "$d" shell settings put secure accessibility_enabled 1

    # 일련번호(adb serial)와 기기번호를 앱이 읽을 수 있게 저장
    sn=$("$ADB" -s "$d" shell getprop ril.serialnumber | tr -d '\r')
    [ -z "$sn" ] && sn="$d"
    "$ADB" -s "$d" shell settings put global aimacro_serial "$sn" >/dev/null 2>&1
    if [ -f /c/apk/numbers.txt ]; then
      no=$(tr -d '\r' < /c/apk/numbers.txt | awk -v s="$d" '$1==s{print $2; exit}')
      if [ -n "$no" ]; then
        "$ADB" -s "$d" shell settings put global aimacro_no "$no" >/dev/null 2>&1
        echo "[$d] 기기번호 $no"
      fi
    fi

    # 홈으로 가기
    "$ADB" -s "$d" shell input keyevent KEYCODE_HOME
    echo "[$d] 완료"
  ) &
done
wait
echo "모든 폰 끝"

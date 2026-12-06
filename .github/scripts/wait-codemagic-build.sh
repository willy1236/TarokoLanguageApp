#!/usr/bin/env bash
# 輪詢 Codemagic 建置直到終態；只有 finished 回傳 0，其餘終態與逾時一律回傳 1。
# API 定義：https://codemagic.io/api/v3/schema/openapi.json（BuildStatus、BuildAction）
#   GET /api/v3/builds/{id}          → {"data": {"status": ...}}
#   GET /api/v3/builds/{id}/actions  → {"data": [{"name": ..., "status": ...}]}
# 用法：wait-codemagic-build.sh <build_id>
# 環境變數：TOKEN、APP_ID（必填）；CODEMAGIC_API、POLL_INTERVAL、MAX_ERRORS、DEADLINE_SECONDS（可覆寫）
set -u

build_id="${1:?缺少 build_id}"
: "${TOKEN:?}" "${APP_ID:?}"
api="${CODEMAGIC_API:-https://codemagic.io}"
interval="${POLL_INTERVAL:-30}"
max_errors="${MAX_ERRORS:-10}"
deadline=$((SECONDS + ${DEADLINE_SECONDS:-5400}))
build_url="https://codemagic.io/app/$APP_ID/build/$build_id"
summary="${GITHUB_STEP_SUMMARY:-/dev/null}"

# HTTP 狀態碼寫到 $code、回應本體寫到 $body
api_get() {
  local out
  out=$(curl -sS -m 30 -w '\n%{http_code}' -H "x-auth-token: $TOKEN" "$api$1" 2>/dev/null) || { code=000; body=""; return; }
  code="${out##*$'\n'}"
  body="${out%$'\n'*}"
}

fail() {
  echo "::error::Codemagic 建置 $1（$build_url）"
  {
    echo "## Codemagic 建置未成功：$1"
    echo
    echo "$build_url"
  } >> "$summary"
  [ "${2:-}" = steps ] && report_failed_steps
  exit 1
}

report_failed_steps() {
  api_get "/api/v3/builds/$build_id/actions?page_size=100"
  [ "$code" = 200 ] || return 0
  local steps
  steps=$(echo "$body" | jq -r '.data[]? | select(.status == "failed") | "- " + .name' 2>/dev/null)
  [ -n "$steps" ] || return 0
  {
    echo
    echo "失敗步驟："
    echo "$steps"
  } >> "$summary"
}

errors=0
last=""
while :; do
  if [ "$SECONDS" -ge "$deadline" ]; then
    fail "等待逾時（最後狀態：${last:-未知}）"
  fi

  api_get "/api/v3/builds/$build_id"
  case "$code" in
    200)
      status=$(echo "$body" | jq -r '.data.status // empty' 2>/dev/null)
      if [ -z "$status" ]; then
        errors=$((errors + 1))
        echo "回應缺少 data.status（$errors/$max_errors）"
      else
        errors=0
        [ "$status" != "$last" ] && echo "狀態：$status"
        last="$status"
        case "$status" in
          finished)
            {
              echo "## Codemagic 建置完成"
              echo
              echo "已上傳 TestFlight：$build_url"
            } >> "$summary"
            exit 0 ;;
          failed|canceled|timeout|skipped)
            fail "$status" steps ;;
          initializing|queued|waiting|preparing|fetching|testing|building|publishing|finishing) ;;
          *) fail "出現未知狀態 $status" ;;
        esac
      fi ;;
    401|403)
      fail "API 驗證失敗（HTTP $code），檢查 CODEMAGIC_API_TOKEN" ;;
    *)
      # 建置剛排入時 GET 可能短暫 404；網路錯誤（000）與 5xx 同樣重試
      errors=$((errors + 1))
      echo "查詢失敗 HTTP $code（$errors/$max_errors）" ;;
  esac

  [ "$errors" -lt "$max_errors" ] || fail "連續 $max_errors 次查詢失敗（最後 HTTP $code）"
  sleep "$interval"
done

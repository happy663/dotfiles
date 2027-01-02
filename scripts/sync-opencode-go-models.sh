#!/usr/bin/env bash
# OpenCode Go のモデル一覧 API から価格・モデル一覧を取得し、
# conf/.pi/agent/models.json を同期するスクリプト。
#
# 情報源:
#   - モデル一覧 / 価格 / メタデータ: https://opencode.ai/inference/go/v1/models
#     (認証不要。docs: https://opencode.ai/docs/console/go)
#
# 同期内容:
#   - cost (input/output/cacheRead/cacheWrite) を cost.text から更新
#   - 段階価格は cost.text.*.overrides (when.context.gt) を cost.tiers に変換
#   - ピーク時間帯の価格 (cost.multipliers) は最大倍率を掛けた価格で管理する
#   - cacheWrite が保持期間ごとのオブジェクト ({30m,12h} 等) の場合は最短のものを使う
#   - api は recommended_api から変換する (responses/chat-completions/messages のみ対応)
#   - contextWindow / maxTokens / reasoning / input も同 API の値で更新
#   - type が chat 以外 (decision / embedding) と、未対応 API のモデルは対象外
#   - 新モデルは API の値でそのまま追加する
#
# Usage:
#   sync-opencode-go-models.sh [--check|--apply]
#
# Options:
#   --check   差分検出のみ (デフォルト)。差分があれば exit 1
#   --apply   models.json を書き込む
#
# Exit codes (hammerspoon の auto-update パターンに合わせる):
#   0  : 差分なし / 適用成功
#   1  : --check で差分あり
#   3  : 取得失敗 (HTTP 4xx/5xx)
#   4  : パース失敗
#   10 : 対象ファイルが dirty (手動編集の上書き防止) でスキップ
#   11 : ネットワーク未接続でスキップ
#   その他: 想定外のエラー
#
# OPENCODE_SYNC_LIB=1 で source すると関数定義のみを読み込む (テスト用)。

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
MODELS_PATH="conf/.pi/agent/models.json"
MODELS_API_URL="https://opencode.ai/inference/go/v1/models"

# ---------------------------------------------------------------------------
# ユーティリティ
# ---------------------------------------------------------------------------

write_atomic() {
  local target="$1" content="$2"
  local tmp
  tmp="$(mktemp "${target}.XXXXXX")"
  printf '%s\n' "$content" >"$tmp"
  mv "$tmp" "$target"
}

# ---------------------------------------------------------------------------
# パース: モデル一覧 API
# ---------------------------------------------------------------------------

# API の応答 → モデルIDごとの同期データ
#   出力: {"gpt-6-luna": {"name":...,"api":...,"reasoning":...,"input":[...],
#                         "contextWindow":...,"maxTokens":...,"cost":{...}}, ...}
#
# Pi のスキーマは input が "text" / "image" のみ許可し、
# api も openai-completions / openai-responses / anthropic-messages のみ扱う。
# 対応できないモデル (interactions 等) は推測で埋めずに対象外とする。
build_model_map() {
  local api_json="$1"
  jq '
    def api_map: {
      "responses": "openai-responses",
      "chat-completions": "openai-completions",
      "messages": "anthropic-messages"
    };

    # "30m" / "12h" → 分。cacheWrite の保持期間を比較するためだけに使う
    def duration_minutes:
      if test("^[0-9]+h$") then (sub("h$"; "") | tonumber) * 60
      elif test("^[0-9]+m$") then (sub("m$"; "") | tonumber)
      else 0 end;

    # cache.write は数値か、保持期間ごとのオブジェクト。最短保持期間の値を採用する
    def write_price:
      if . == null then 0
      elif type == "object" then
        to_entries
        | map({ minutes: (.key | duration_minutes), value: .value })
        | sort_by(.minutes)
        | .[0].value
      else . end;

    def peak_factor:
      (.cost.multipliers // [])
      | if length > 0 then (map(.factor) | max) else 1 end;

    # 既存の models.json と同じ順序 (text → image) にそろえる
    def input_modalities:
      ((.modalities.input // [])
       | map(if . == "text" then "text" elif startswith("image") then "image" else empty end)
       | unique) as $m
      | if ($m | length) == 0 then ["text"]
        elif ($m | index("text")) then ["text"] + ($m | map(select(. != "text")))
        else $m end;

    .data
    | map(
        . as $m
        | api_map[$m.recommended_api // ""] as $api
        | select($m.type == "chat" and $api != null)
        | $m.cost.text.input as $in
        | $m.cost.text.output as $out
        | ($m | peak_factor) as $peak
        | ($in.cache.read // 0) as $cr
        | ($in.cache.write | write_price) as $cw
        | {
            key: $m.id,
            value: {
              name: $m.name,
              api: $api,
              reasoning: ($m.capabilities.reasoning.supported // false),
              input: ($m | input_modalities),
              contextWindow: $m.limit.context,
              maxTokens: $m.limit.output,
              cost: (
                {
                  input: (($in.price // 0) * $peak),
                  output: (($out.price // 0) * $peak),
                  cacheRead: ($cr * $peak),
                  cacheWrite: ($cw * $peak)
                }
                + (
                  if (($in.overrides // []) | length) > 0 then
                    {
                      tiers: [
                        $in.overrides[] as $iov
                        | (($out.overrides // [])
                           | map(select(.when.context.gt == $iov.when.context.gt))
                           | .[0]) as $oov
                        | {
                            inputTokensAbove: $iov.when.context.gt,
                            input: (($iov.price // $in.price) * $peak),
                            output: (($oov.price // $out.price) * $peak),
                            cacheRead: (($iov.cache.read // $cr) * $peak),
                            cacheWrite: (
                              (if $iov.cache.write != null then ($iov.cache.write | write_price) else $cw end)
                              * $peak
                            )
                          }
                      ]
                    }
                  else {} end
                )
              )
            }
          }
      )
    | from_entries
  ' "$api_json"
}

# ---------------------------------------------------------------------------
# テスト用ヘルパー
# ---------------------------------------------------------------------------

model_get() {
  local models="$1" id="$2" path="$3"
  printf '%s' "$models" | jq -r --arg id "$id" --arg path "$path" '
    # "cost.tiers[0].input" のような配列添字を含むパスを getpath 用の配列にする
    def path_of($p):
      $p
      | split(".")
      | map(
          if test("\\[[0-9]+\\]$") then
            capture("^(?<k>[^\\[]+)\\[(?<i>[0-9]+)\\]$") | [.k, (.i | tonumber)]
          else [.] end
        )
      | add;
    getpath([$id] + ($path | path_of(.))) as $v
    | if $v == null then "<missing>"
      elif ($v | type) == "string" then $v
      else ($v | tojson) end
  '
}

# ---------------------------------------------------------------------------
# マージ
# ---------------------------------------------------------------------------

# 既存 models.json にモデルマップをマージして更新後 JSON を stdout に出力
#   - 既存モデル: api / cost / contextWindow / maxTokens / reasoning / input を更新
#     (name / compat / thinkingLevelMap は維持)
#   - 新モデル: モデルマップの値で models 配列の末尾に追加
#   - API から消えた既存モデル: そのまま残す (削除は手動判断)
merge_models() {
  local models_path="$1" models="$2"
  jq --argjson models "$models" '
    .providers["opencode-go"].models as $current
    | ($current | map(.id)) as $existing
    | .providers["opencode-go"].models = (
        ($current | map(
          . as $m |
          ($models[$m.id] // null) as $s |
          if $s then
            {
              id: $m.id,
              name: $m.name,
              api: $s.api,
              reasoning: $s.reasoning,
              input: $s.input,
              contextWindow: $s.contextWindow,
              maxTokens: $s.maxTokens,
              cost: $s.cost
            }
            + (if ($m | has("compat")) then { compat: $m.compat } else {} end)
            + (if ($m | has("thinkingLevelMap")) then { thinkingLevelMap: $m.thinkingLevelMap } else {} end)
          else $m end
        ))
        + ($models
           | to_entries
           | map(select(.key as $id | ($existing | index($id)) | not))
           | map({
               id: .key,
               name: .value.name,
               api: .value.api,
               reasoning: .value.reasoning,
               input: .value.input,
               contextWindow: .value.contextWindow,
               maxTokens: .value.maxTokens,
               cost: .value.cost
             }))
      )
  ' "$models_path"
}

# ---------------------------------------------------------------------------
# 差分レポート
# ---------------------------------------------------------------------------

# 新モデル / 消えたモデル / 価格・API・メタデータの変化を報告
report_changes() {
  local current="$1" merged="$2" models="$3"
  local cur_ids new_ids id
  cur_ids="$(jq -r '.providers["opencode-go"].models[].id' "$current")"
  new_ids="$(jq -r '.providers["opencode-go"].models[].id' <<<"$merged")"

  for id in $new_ids; do
    if ! grep -qx "$id" <<<"$cur_ids"; then
      echo "   [NEW] ${id}"
    fi
  done
  # 上流から消えてもファイルには残すので、merged ではなく API のマップと比較する
  for id in $cur_ids; do
    if [[ "$(printf '%s' "$models" | jq -r --arg id "$id" 'has($id)')" != "true" ]]; then
      echo "   [GONE] ${id} 上流 API に存在しません (models.json には残しています)"
    fi
  done

  for id in $cur_ids; do
    if ! grep -qx "$id" <<<"$new_ids"; then
      continue
    fi
    local cur_cost new_cost cur_api new_api
    cur_cost="$(jq -c --arg id "$id" '.providers["opencode-go"].models[] | select(.id == $id) | .cost' "$current")"
    new_cost="$(jq -c --arg id "$id" '.providers["opencode-go"].models[] | select(.id == $id) | .cost' <<<"$merged")"
    if [[ -n "$cur_cost" && -n "$new_cost" ]] && ! jq -en --argjson a "$cur_cost" --argjson b "$new_cost" '$a == $b' >/dev/null 2>&1; then
      echo "   [COST] ${id}: ${cur_cost} -> ${new_cost}"
    fi
    cur_api="$(jq -r --arg id "$id" '.providers["opencode-go"].models[] | select(.id == $id) | .api // ""' "$current")"
    new_api="$(jq -r --arg id "$id" '.providers["opencode-go"].models[] | select(.id == $id) | .api // ""' <<<"$merged")"
    if [[ -n "$cur_api" && -n "$new_api" && "$cur_api" != "$new_api" ]]; then
      echo "   [API] ${id}: ${cur_api} -> ${new_api}"
    fi
  done

  for id in $cur_ids; do
    if ! grep -qx "$id" <<<"$new_ids"; then
      continue
    fi
    local cur_meta new_meta diff
    cur_meta="$(jq -c --arg id "$id" '.providers["opencode-go"].models[] | select(.id == $id) | {contextWindow, maxTokens, reasoning, input}' "$current")"
    new_meta="$(jq -c --arg id "$id" '.providers["opencode-go"].models[] | select(.id == $id) | {contextWindow, maxTokens, reasoning, input}' <<<"$merged")"
    if [[ -n "$cur_meta" && -n "$new_meta" && "$cur_meta" != "$new_meta" ]]; then
      diff="$(jq -nc --argjson a "$cur_meta" --argjson b "$new_meta" '
        [$a | to_entries[] | .key as $k | select($b[$k] != .value) | "\($k): \(.value) -> \($b[$k])"]
        | join(", ")
      ')"
      echo "   [META] ${id}: ${diff}"
    fi
  done
}

# ---------------------------------------------------------------------------
# メイン
# ---------------------------------------------------------------------------

usage() {
  echo "Usage: $(basename "$0") [--check|--apply]"
  echo "  --check    差分検出のみ (デフォルト)。差分ありで exit 1"
  echo "  --apply    models.json を書き込む"
}

main() {
  local mode="check"
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --check) mode="check" ;;
      --apply) mode="apply" ;;
      -h | --help) usage && return 0 ;;
      *)
        echo "Unknown option: $1" >&2
        usage >&2
        return 2
        ;;
    esac
    shift
  done

  cd "$REPO_ROOT"

  # 1. dirty チェック: 手動編集が未コミットなら上書きしない
  local dirty
  dirty="$(git diff --name-only HEAD -- "${MODELS_PATH}" 2>/dev/null || true)"
  if [[ -n "$dirty" ]]; then
    echo "Skipping: ${MODELS_PATH} has uncommitted changes (manual edit?):" >&2
    printf '%s\n' "$dirty" >&2
    return 10
  fi

  # 2. モデル一覧を取得
  #    接続不可 (exit 11) と上流の HTTP エラー (exit 3) を分ける。
  #    404 を「未接続」として握り潰すと、URL 切れで CI が無言スキップし続ける。
  local api_json http_code curl_status=0
  api_json="$(mktemp)"
  http_code="$(curl -sS --max-time 20 -o "$api_json" -w '%{http_code}' "${MODELS_API_URL}")" || curl_status=$?
  if [[ "$curl_status" != 0 ]]; then
    echo "Skipping: cannot reach ${MODELS_API_URL} (curl exit ${curl_status})" >&2
    rm -f "$api_json"
    return 11
  fi
  if [[ "$http_code" -ge 400 ]]; then
    echo "Error: ${MODELS_API_URL} returned HTTP ${http_code}" >&2
    rm -f "$api_json"
    return 3
  fi

  # 3. パース
  local models
  models="$(build_model_map "$api_json" 2>/dev/null)" || models=""
  rm -f "$api_json"
  if [[ -z "$models" || "$models" == "{}" || "$models" == "null" ]]; then
    echo "Error: failed to parse ${MODELS_API_URL} (empty model map). Response structure may have changed." >&2
    return 4
  fi

  # 4. マージ
  local merged
  merged="$(merge_models "${MODELS_PATH}" "$models")"

  # 5. 差分チェック (数値はセマンティクス比較: 2.0 と 2.00 は同一扱い)
  if jq -e -n --slurpfile a <(jq -S . "${MODELS_PATH}") --slurpfile b <(jq -S . <<<"$merged") '$a[0] == $b[0]' >/dev/null 2>&1; then
    echo "No changes to ${MODELS_PATH}"
    return 0
  fi

  echo "Changes detected in conf/.pi/agent/models.json (Peak 価格):"
  report_changes "${MODELS_PATH}" "$merged" "$models"

  if [[ "$mode" == "apply" ]]; then
    write_atomic "${MODELS_PATH}" "$(jq . <<<"$merged")"
    echo "Applied to ${MODELS_PATH}"
    return 0
  fi
  echo "(Run with --apply to write changes)"
  return 1
}

if [[ "${OPENCODE_SYNC_LIB:-}" != "1" ]]; then
  main "$@"
fi

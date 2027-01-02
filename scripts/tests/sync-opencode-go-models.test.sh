#!/usr/bin/env bash

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OPENCODE_SYNC_LIB=1 source "${REPO_ROOT}/scripts/sync-opencode-go-models.sh"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

assert_eq() {
  local expected="$1" actual="$2" message="$3"
  if [[ "$actual" != "$expected" ]]; then
    fail "${message}: expected '${expected}', got '${actual}'"
  fi
}

fixture="$(mktemp)"
trap 'rm -f "$fixture"' EXIT

# https://opencode.ai/inference/go/v1/models の応答を縮めたもの
cat >"$fixture" <<'EOF'
{
  "object": "list",
  "data": [
    {
      "id": "gpt-6-luna",
      "type": "chat",
      "name": "GPT-6 Luna",
      "recommended_api": "responses",
      "capabilities": { "reasoning": { "supported": true } },
      "modalities": { "input": ["text", "image/png", "application/pdf"] },
      "limit": { "context": 1050000, "input": 922000, "output": 128000 },
      "cost": {
        "text": {
          "input": {
            "price": 0.1,
            "cache": { "read": 0.01, "write": { "30m": 0.125, "12h": 0.25 } },
            "overrides": [
              {
                "when": { "context": { "gt": 272000 } },
                "price": 0.2,
                "cache": { "read": 0.02, "write": { "30m": 0.25, "12h": 0.5 } }
              }
            ]
          },
          "output": {
            "price": 0.5,
            "overrides": [{ "when": { "context": { "gt": 272000 } }, "price": 0.75 }]
          }
        }
      }
    },
    {
      "id": "deepseek-v4-pro",
      "type": "chat",
      "name": "DeepSeek V4 Pro",
      "recommended_api": "chat-completions",
      "capabilities": { "reasoning": { "supported": true } },
      "modalities": { "input": ["text"] },
      "limit": { "context": 1000000, "output": 384000 },
      "cost": {
        "text": {
          "input": { "price": 0.66, "cache": { "read": 0.022 } },
          "output": { "price": 1.98 }
        },
        "multipliers": [{ "when": { "utc_days": { "in": ["mon"] } }, "factor": 2 }]
      }
    },
    {
      "id": "kimi-k3",
      "type": "chat",
      "name": "Kimi K3",
      "recommended_api": "messages",
      "capabilities": { "reasoning": { "supported": true } },
      "modalities": { "input": ["text", "image/jpeg"] },
      "limit": { "context": 1048576, "output": 1048576 },
      "cost": {
        "text": {
          "input": { "price": 3, "cache": { "read": 0.3, "write": 3 } },
          "output": { "price": 15 }
        }
      }
    },
    {
      "id": "iceman-contributor-free",
      "type": "chat",
      "name": "Iceman Contributor Free",
      "recommended_api": "chat-completions",
      "capabilities": { "reasoning": { "supported": true } },
      "modalities": { "input": ["text"] },
      "limit": { "context": 1048576, "output": 131072 },
      "cost": { "text": { "input": { "price": 0, "cache": { "read": 0 } }, "output": { "price": 0 } } }
    },
    {
      "id": "gemini-4-argon",
      "type": "chat",
      "name": "Gemini 4 Argon",
      "recommended_api": "interactions",
      "capabilities": { "reasoning": { "supported": true } },
      "modalities": { "input": ["text", "image/png"] },
      "limit": { "context": 1048576, "output": 65536 },
      "cost": { "text": { "input": { "price": 4 }, "output": { "price": 20 } } }
    },
    {
      "id": "jev-1.16",
      "type": "decision",
      "name": "Jev 1.16",
      "recommended_api": "systemone",
      "capabilities": { "reasoning": { "supported": false } },
      "modalities": { "input": ["text"] },
      "limit": { "context": 64000, "output": null },
      "cost": { "text": { "input": { "price": 0.021 }, "output": { "price": 0 } } }
    },
    {
      "id": "text-embedding-3-small",
      "type": "embedding",
      "name": "text-embedding-3-small",
      "recommended_api": "embeddings",
      "capabilities": { "reasoning": { "supported": false } },
      "modalities": { "input": ["text"] },
      "limit": { "context": 8192, "output": 0 },
      "cost": { "text": { "input": { "price": 0.02 }, "output": { "price": 0 } } }
    }
  ]
}
EOF

models="$(build_model_map "$fixture")"

assert_eq "4" "$(printf '%s' "$models" | jq 'length')" \
  "only chat models with a supported API should be included"
assert_eq "<missing>" "$(model_get "$models" gemini-4-argon api)" \
  "unsupported recommended_api should be excluded"
assert_eq "openai-responses" "$(model_get "$models" gpt-6-luna api)" \
  "responses should map to openai-responses"
assert_eq "openai-completions" "$(model_get "$models" deepseek-v4-pro api)" \
  "chat-completions should map to openai-completions"
assert_eq "anthropic-messages" "$(model_get "$models" kimi-k3 api)" \
  "messages should map to anthropic-messages"

# ピーク時間帯は倍率を掛けた価格で管理する
assert_eq "1.32" "$(model_get "$models" deepseek-v4-pro cost.input)" \
  "peak multiplier should scale input price"
assert_eq "3.96" "$(model_get "$models" deepseek-v4-pro cost.output)" \
  "peak multiplier should scale output price"
assert_eq "0.044" "$(model_get "$models" deepseek-v4-pro cost.cacheRead)" \
  "peak multiplier should scale cacheRead price"
assert_eq "0" "$(model_get "$models" deepseek-v4-pro cost.cacheWrite)" \
  "missing cacheWrite should be zero"

# 段階価格は overrides (context.gt) から作る
assert_eq "272000" "$(model_get "$models" gpt-6-luna 'cost.tiers[0].inputTokensAbove')" \
  "context override threshold should become inputTokensAbove"
assert_eq "0.2" "$(model_get "$models" gpt-6-luna 'cost.tiers[0].input')" \
  "tier input price should come from the input override"
assert_eq "0.75" "$(model_get "$models" gpt-6-luna 'cost.tiers[0].output')" \
  "tier output price should come from the output override"
assert_eq "0.02" "$(model_get "$models" gpt-6-luna 'cost.tiers[0].cacheRead')" \
  "tier cacheRead price should come from the input override"
assert_eq "0.25" "$(model_get "$models" gpt-6-luna 'cost.tiers[0].cacheWrite')" \
  "cache write object should use the shortest retention tier"

# modalities は pi が受け付ける text / image のみ
assert_eq '["text","image"]' "$(model_get "$models" gpt-6-luna input)" \
  "image/* modalities should collapse to image and pdf should be dropped"
assert_eq "1050000" "$(model_get "$models" gpt-6-luna contextWindow)" \
  "contextWindow should come from limit.context"
assert_eq "128000" "$(model_get "$models" gpt-6-luna maxTokens)" \
  "maxTokens should come from limit.output"
assert_eq "true" "$(model_get "$models" gpt-6-luna reasoning)" \
  "reasoning should come from capabilities.reasoning.supported"
assert_eq "0" "$(model_get "$models" iceman-contributor-free cost.input)" \
  "free model price should be zero"
assert_eq "3" "$(model_get "$models" kimi-k3 cost.cacheWrite)" \
  "scalar cacheWrite should be used as-is"

echo "PASS: sync-opencode-go-models parser"

#!/usr/bin/env bash
# verify-all.sh
# 一键验证：对 docs/02-计划/仓库拓扑.yaml 里每个 repo 跑构建+测试

set -euo pipefail

if [ ! -f docs/02-计划/仓库拓扑.yaml ]; then
  echo "❌ 当前目录没有 docs/02-计划/仓库拓扑.yaml" >&2
  exit 1
fi

PASS=0
FAIL=0
FAILED_REPOS=()

REPOS=$(python3 -c "
import yaml
with open('docs/02-计划/仓库拓扑.yaml') as f:
    cfg = yaml.safe_load(f)
for r in cfg.get('repos', []):
    print(r['name'], r['path'], r.get('build', ''), r.get('test', ''))
")

while IFS=$' \t' read -r name path build test; do
  echo ""
  echo "═══════════════════════════════════════"
  echo "  验证: $name ($path)"
  echo "═══════════════════════════════════════"

  cd "$path"

  if [ -n "$build" ]; then
    echo "▶️  Build: $build"
    if eval "$build"; then
      echo "  ✅ build OK"
    else
      echo "  ❌ build FAIL"
      FAIL=$((FAIL+1))
      FAILED_REPOS+=("$name (build)")
      cd - > /dev/null
      continue
    fi
  fi

  if [ -n "$test" ]; then
    echo "▶️  Test: $test"
    if eval "$test"; then
      echo "  ✅ test OK"
      PASS=$((PASS+1))
    else
      echo "  ❌ test FAIL"
      FAIL=$((FAIL+1))
      FAILED_REPOS+=("$name (test)")
    fi
  fi

  cd - > /dev/null
done <<< "$REPOS"

echo ""
echo "═══════════════════════════════════════"
echo "  汇总"
echo "═══════════════════════════════════════"
echo "  通过: $PASS"
echo "  失败: $FAIL"
if [ $FAIL -gt 0 ]; then
  echo ""
  echo "失败列表："
  for r in "${FAILED_REPOS[@]}"; do
    echo "  - $r"
  done
  exit 1
fi

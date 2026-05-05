#!/usr/bin/env bash
# migrate-to-v0.5.sh
# 一次性把旧版（≤ 0.4.x）auto-dev 项目迁移到 v0.5+ 的 10 阶段中文目录结构。
#
# 用法（在 auto-dev 项目根目录跑）：
#   bash "$CLAUDE_PLUGIN_ROOT/scripts/migrate-to-v0.5.sh"           # 默认 dry-run
#   bash "$CLAUDE_PLUGIN_ROOT/scripts/migrate-to-v0.5.sh" --apply   # 真执行

set -euo pipefail

DRY_RUN=true
[[ "${1:-}" == "--apply" ]] && DRY_RUN=false

if [ ! -d backend ] && [ ! -d front ] && [ ! -d frontend ] && [ ! -f package.json ] && [ ! -f pom.xml ]; then
  echo "❌ 当前目录不像项目根，退出"
  exit 1
fi

echo "========================================"
echo "  auto-dev 0.5 目录迁移"
echo "  模式: $([ "$DRY_RUN" = true ] && echo "🔍 DRY-RUN（仅展示）" || echo "🔥 APPLY（真执行）")"
echo "========================================"
echo ""

# ============ 函数：移动文件（保留父目录结构） ============
# 修正 v0.5 dry-run bug：dst 是空目录时不再跳过，而是把 src 内容搬入
mv_path() {
  local src="$1"
  local dst="$2"
  if [ ! -e "$src" ]; then
    return 0  # 源不存在，跳过
  fi
  # dst 已存在时分两种情况：
  if [ -e "$dst" ]; then
    # 1) dst 是空目录 + src 也是目录 → 把 src 内容搬入并删 src
    if [ -d "$dst" ] && [ -z "$(ls -A "$dst" 2>/dev/null)" ] && [ -d "$src" ]; then
      if [ "$DRY_RUN" = true ]; then
        echo "  📦 [dry] $src/* → $dst/  (dst 空目录，搬入内容)"
      else
        cp -R "$src"/* "$dst"/ 2>/dev/null
        # 兼容隐藏文件
        find "$src" -mindepth 1 -maxdepth 1 -name ".*" -exec cp -R {} "$dst"/ \; 2>/dev/null
        rm -rf "$src"
        echo "  ✅ $src/* → $dst/  (内容搬入)"
      fi
      return 0
    fi
    # 2) dst 已是非空 / 是文件 → 跳过避免覆盖
    echo "  ⏭  $dst 已存在（非空），跳过 $src"
    return 0
  fi
  if [ "$DRY_RUN" = true ]; then
    echo "  📦 [dry] $src → $dst"
  else
    mkdir -p "$(dirname "$dst")"
    mv "$src" "$dst"
    echo "  ✅ $src → $dst"
  fi
}

# ============ 1. 创建新目录骨架 ============
echo "## 1. 创建 10 阶段中文目录"
DIRS=(
  "docs/00-需求"
  "docs/01-设计"
  "docs/02-计划"
  "docs/03-原型"
  "docs/04-测试/E2E用例"
  "docs/04-测试/E2E报告"
  "docs/04-测试/视觉对比"
  "docs/05-交付"
  "docs/06-质量与安全"
  "docs/07-沟通管理/会议纪要"
  "docs/07-沟通管理/临时材料"
  "docs/07-沟通管理/现场照片"
  "docs/08-验收与上线"
  "docs/09-项目收尾"
  ".auto-dev/state"
  ".auto-dev/logs"
  ".auto-dev/worktrees"
  ".auto-dev/artifacts/e2e"
  ".auto-dev/artifacts/unit"
  ".auto-dev/e2e"
)
for d in "${DIRS[@]}"; do
  if [ -d "$d" ]; then
    echo "  ⏭  $d"
  else
    [ "$DRY_RUN" = true ] && echo "  📁 [dry] mkdir $d" || (mkdir -p "$d" && echo "  ✅ mkdir $d")
  fi
done
echo ""

# ============ 2. 迁移文档 ============
echo "## 2. 迁移文档"

# 2.1 需求类
mv_path "docs/spec/PRD.md"                          "docs/00-需求/产品需求文档.md"
mv_path "docs/spec/QUESTIONS.md"                    "docs/00-需求/不确定项.md"
mv_path "docs/spec/GLOSSARY.md"                     "docs/00-需求/领域词表.md"
mv_path "docs/spec/UI_SPEC.md"                      "docs/00-需求/界面规格.md"
# 用户原始资料（按文件名特征推断归宿；跳过 2.1 已处理的）
for f in docs/spec/*.md docs/spec/*.docx docs/spec/*.pdf; do
  [ -f "$f" ] || continue
  base=$(basename "$f")
  case "$base" in
    PRD.md|QUESTIONS.md|GLOSSARY.md|UI_SPEC.md) continue ;;  # 2.1 已显式处理
    *原型*|*UI*|*设计提示词*) mv_path "$f" "docs/03-原型/$base" ;;
    *) mv_path "$f" "docs/00-需求/$base" ;;
  esac
done

# 2.2 设计类
mv_path "docs/design/SCHEMA.md"                     "docs/01-设计/数据库设计.md"
mv_path "shared/openapi.yaml"                       "docs/01-设计/API契约.yaml"
mv_path "docs/plan/DECISIONS.md"                    "docs/01-设计/技术决策.md"

# 2.3 计划类
mv_path "docs/plan/PHASES.md"                       "docs/02-计划/阶段切片.md"
mv_path "docs/plan/RISKS.md"                        "docs/02-计划/风险登记.md"
mv_path "repos.yaml"                                "docs/02-计划/仓库拓扑.yaml"

# 2.4 原型类
if [ -d "docs/prototypes" ]; then
  for f in docs/prototypes/*; do
    [ -e "$f" ] || continue
    mv_path "$f" "docs/03-原型/$(basename "$f")"
  done
fi

# 2.5 安全类
mv_path "docs/security/AUDIT.md"                    "docs/06-质量与安全/安全审计.md"

# 2.6 交付类（项目根的）
mv_path "BLOCKERS.md"                               "docs/05-交付/阻塞登记.md"
mv_path "DECISIONS.md"                              "docs/05-交付/实施决策.md"
mv_path ".progress.md"                              "docs/05-交付/进度日志.md"
mv_path "DELIVERY.md"                               "docs/05-交付/交付报告.md"

# ============ 3. 迁移测试基础设施 ============
echo ""
echo "## 3. 迁移测试基础设施"

# 3.1 spec → docs/04-测试/E2E用例/（只搬有意义的，扔掉 debug*.spec）
if [ -d "tests/e2e" ]; then
  for f in tests/e2e/*.spec.ts tests/e2e/*.spec.js; do
    [ -f "$f" ] || continue
    base=$(basename "$f")
    case "$base" in
      debug*|tmp*|temp*)
        if [ "$DRY_RUN" = true ]; then
          echo "  🗑  [dry] rm $f （调试废物）"
        else
          rm "$f"
          echo "  🗑  rm $f"
        fi
        ;;
      *)
        mv_path "$f" "docs/04-测试/E2E用例/$base"
        ;;
    esac
  done
fi

# 3.2 playwright 运行时
mv_path "playwright.config.ts"                      ".auto-dev/e2e/playwright.config.ts"
mv_path "package.json"                              ".auto-dev/e2e/package.json"
mv_path "package-lock.json"                         ".auto-dev/e2e/package-lock.json"
mv_path "node_modules"                              ".auto-dev/e2e/node_modules"
mv_path "playwright-report"                         "docs/04-测试/E2E报告"

# 3.3 artifacts 拆分：visual 进 docs，e2e/unit 进 .auto-dev
if [ -d "artifacts/visual" ]; then
  for f in artifacts/visual/*; do
    [ -e "$f" ] || continue
    mv_path "$f" "docs/04-测试/视觉对比/$(basename "$f")"
  done
  if [ "$DRY_RUN" = false ] && [ -d "artifacts/visual" ] && [ -z "$(ls -A artifacts/visual)" ]; then
    rmdir artifacts/visual
  fi
fi
if [ -d "artifacts/e2e" ]; then
  for f in artifacts/e2e/*; do
    [ -e "$f" ] || continue
    mv_path "$f" ".auto-dev/artifacts/e2e/$(basename "$f")"
  done
  if [ "$DRY_RUN" = false ] && [ -d "artifacts/e2e" ] && [ -z "$(ls -A artifacts/e2e)" ]; then
    rmdir artifacts/e2e
  fi
fi
if [ -d "artifacts/unit" ]; then
  for f in artifacts/unit/*; do
    [ -e "$f" ] || continue
    mv_path "$f" ".auto-dev/artifacts/unit/$(basename "$f")"
  done
  if [ "$DRY_RUN" = false ] && [ -d "artifacts/unit" ] && [ -z "$(ls -A artifacts/unit)" ]; then
    rmdir artifacts/unit
  fi
fi

# 4. 旧空目录清理
echo ""
echo "## 4. 清理旧空目录"
for d in docs/spec docs/design docs/plan docs/prototypes docs/security shared tests/e2e tests artifacts; do
  if [ -d "$d" ] && [ -z "$(ls -A "$d" 2>/dev/null)" ]; then
    if [ "$DRY_RUN" = true ]; then
      echo "  📁 [dry] rmdir $d"
    else
      rmdir "$d" && echo "  ✅ rmdir $d"
    fi
  elif [ -d "$d" ]; then
    echo "  ⚠️  $d 还有残留内容，保留"
    ls -la "$d" | head -5
  fi
done

# 5. 老 worktree manifest 迁移
if [ -f ".worktrees/manifest.json" ]; then
  echo ""
  echo "## 5. 迁移 worktree manifest"
  mv_path ".worktrees/manifest.json" ".auto-dev/worktrees/manifest.json"
  if [ "$DRY_RUN" = false ] && [ -d ".worktrees" ] && [ -z "$(ls -A .worktrees)" ]; then
    rmdir .worktrees && echo "  ✅ rmdir .worktrees"
  fi
fi

echo ""
echo "========================================"
if [ "$DRY_RUN" = true ]; then
  echo "  🔍 DRY-RUN 完成，未做任何改动"
  echo "  确认无误后跑：bash $0 --apply"
else
  echo "  🎉 迁移完成"
  echo ""
  echo "  下一步建议："
  echo "  1. 检查 docs/ 目录结构：tree -L 2 docs/"
  echo "  2. 跑一遍 git status 看哪些文件被移了"
  echo "  3. 如有 worktree（backend/.worktrees/...），手动检查里面是否有遗留资料要保留"
fi
echo "========================================"

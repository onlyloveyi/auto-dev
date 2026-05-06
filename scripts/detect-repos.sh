#!/usr/bin/env bash
# detect-repos.sh
# 扫描当前目录及子目录，输出探测到的 repo 拓扑（YAML 草稿到 stdout）

set -euo pipefail

ROOT="$(pwd)"

echo "# 自动探测的 repo 拓扑（由 auto-dev/scripts/detect-repos.sh 生成）"
echo "project: $(basename "$ROOT")"
echo "repos:"

# 找所有 .git 目录（最多 4 层深）
while IFS= read -r gitdir; do
  repo_dir=$(dirname "$gitdir")
  rel_path="${repo_dir#$ROOT}"
  rel_path="${rel_path#/}"
  if [ -z "$rel_path" ]; then
    rel_path="."
  fi
  name=$(basename "$repo_dir")

  # 识别栈
  type="unknown"
  build=""
  test=""
  run=""
  if [ -f "$repo_dir/pom.xml" ]; then
    type="spring-boot"
    build="mvn clean compile"
    test="mvn test"
    run="mvn spring-boot:run"
  elif [ -f "$repo_dir/build.gradle" ] || [ -f "$repo_dir/build.gradle.kts" ]; then
    type="gradle"
    build="./gradlew build"
    test="./gradlew test"
    run="./gradlew bootRun"
  elif [ -f "$repo_dir/package.json" ]; then
    if grep -q "\"vue\":" "$repo_dir/package.json" 2>/dev/null; then
      type="vue3"
    elif grep -q "\"react\":" "$repo_dir/package.json" 2>/dev/null; then
      type="react"
    elif grep -q "\"next\":" "$repo_dir/package.json" 2>/dev/null; then
      type="nextjs"
    elif grep -q "\"@nestjs/core\":" "$repo_dir/package.json" 2>/dev/null; then
      type="nestjs"
    else
      type="node"
    fi
    build="npm run build"
    test="npm test"
    run="npm run dev"
  elif [ -f "$repo_dir/requirements.txt" ] || [ -f "$repo_dir/pyproject.toml" ]; then
    type="python"
    build="pip install -e ."
    test="pytest"
    run="python main.py"
  elif [ -f "$repo_dir/Cargo.toml" ]; then
    type="rust"
    build="cargo build"
    test="cargo test"
    run="cargo run"
  elif [ -f "$repo_dir/go.mod" ]; then
    type="golang"
    build="go build"
    test="go test ./..."
    run="go run ."
  fi

  cat <<EOF
  - name: ${name}
    path: ./${rel_path}
    type: ${type}
    git: independent
    build: "${build}"
    test: "${test}"
    run: "${run}"
EOF
done < <(find "$ROOT" -name .git -maxdepth 4 -type d 2>/dev/null | sort)

# 找 OpenAPI 契约
openapi=$(find "$ROOT" -maxdepth 4 \( -name "docs/01-设计/API契约.yaml" -o -name "openapi.yml" -o -name "openapi.json" -o -name "swagger.yaml" \) 2>/dev/null | head -1)

echo ""
echo "contracts:"
if [ -n "$openapi" ]; then
  echo "  openapi: ${openapi#$ROOT/}"
else
  echo "  openapi: ./docs/01-设计/API契约.yaml  # 未找到，待架构师生成"
fi

echo ""
echo "workflow:"
echo "  parallel: true"
echo "  worktree:"
echo "    enabled: true"
echo "    location: .worktrees/"

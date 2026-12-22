#!/usr/bin/env bash
set -euo pipefail

test_dir=$(mktemp -d)
trap 'rm -rf "$test_dir"' EXIT
mkdir "$test_dir/scripts"
cp "$(dirname "$0")/validate.sh" "$test_dir/scripts/validate.sh"
cat > "$test_dir/SKILL.md" <<'EOF'
---
name: rpcwright
description: Validate Ethereum JSON-RPC changes.
---
EOF
for mirror in AGENTS.md CLAUDE.md llms.txt; do
  ln -s SKILL.md "$test_dir/$mirror"
done

bash "$test_dir/scripts/validate.sh"

mkdir "$test_dir/.claude-plugin"
printf '%s\n' '{"name":"rpcwright"}' > "$test_dir/.claude-plugin/plugin.json"
if bash "$test_dir/scripts/validate.sh" > "$test_dir/result" 2>&1; then
  echo "FAIL: validator accepts a plugin manifest that changes the Codex skill name"
  exit 1
fi
grep -q 'rpcwright:rpcwright' "$test_dir/result"
rm "$test_dir/.claude-plugin/plugin.json"

sed '$d' "$test_dir/SKILL.md" > "$test_dir/incomplete"
mv "$test_dir/incomplete" "$test_dir/SKILL.md"
if bash "$test_dir/scripts/validate.sh" > "$test_dir/result" 2>&1; then
  echo "FAIL: validator accepts unclosed frontmatter"
  exit 1
fi
grep -q "closing '---'" "$test_dir/result"

printf -- '---\nname: rpcwright\ndescription: Validate Ethereum JSON-RPC changes.\n---\n' > "$test_dir/SKILL.md"
for _ in $(seq 1 220); do echo "line" >> "$test_dir/SKILL.md"; done
if bash "$test_dir/scripts/validate.sh" > "$test_dir/result" 2>&1; then
  echo "FAIL: validator accepts an overlong SKILL.md"
  exit 1
fi
grep -q "over 220 lines" "$test_dir/result"
echo "rpcwright: validator regression check passed"

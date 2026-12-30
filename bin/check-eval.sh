#!/usr/bin/env bash

set -euo pipefail

# 1. Discover all defined homeConfigurations
echo "🔍 Discovering defined homeConfigurations..."
configs=$(nix eval --json .#homeConfigurations --apply 'builtins.attrNames')

echo "📦 Found configurations: ${configs}"

# 2. Iterate and evaluate each configuration's activation package
for config in $(echo "${configs}" | jq -r '.[]'); do
  echo "⏳ Evaluating configuration: ${config}..."
  nix eval --json ".#homeConfigurations.\"${config}\".activationPackage.outPath" >/dev/null
  echo "✅ ${config} evaluated successfully!"
done

echo "🎉 All homeConfigurations evaluated successfully!"

# 3. Evaluate each NixOS host. Evaluation only, so it also works on macOS.
echo "🔍 Discovering defined nixosConfigurations..."
hosts=$(nix eval --json .#nixosConfigurations --apply 'builtins.attrNames')

echo "📦 Found hosts: ${hosts}"

for host in $(echo "${hosts}" | jq -r '.[]'); do
  echo "⏳ Evaluating host: ${host}..."
  nix eval --raw ".#nixosConfigurations.\"${host}\".config.system.build.toplevel.drvPath" >/dev/null
  echo "✅ ${host} evaluated successfully!"
done

echo "🎉 All nixosConfigurations evaluated successfully!"

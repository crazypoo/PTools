#!/usr/bin/env python3
# English: Generate real per-product SwiftPM consumer sources; generation never means a build passed.
# Español: Genera fuentes reales de consumidor por producto SwiftPM; generar nunca significa que la compilación pasó.
# 中文：生成每个 SwiftPM product 的真实消费者源码；生成文件不代表构建通过。

from __future__ import annotations

import json
import re
import argparse
import shutil
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from pt6_swiftpm import swift_package_command


def safe_name(value: str) -> str:
    # Keep the dump-package spelling, including internal capitals. This is a
    # filesystem-safe projection only; it is never a case-normalized product ID.
    return re.sub(r"[^A-Za-z0-9_]", "_", value)


def module_names(product: dict) -> list[str]:
    name = product["name"]
    if name == "PooToolsAll":
        return ["ptools", "PToolsCore", "PooToolsPageControl"]
    if name == "PooToolsNetwork":
        return ["PooToolsNetwork"]
    if name == "PooToolsVideoCache":
        return ["ptools"]
    return list(product.get("targets", []))


def product_kind(product: dict) -> str:
    product_type = product.get("type", {})
    if "library" in product_type:
        return "library"
    if "executable" in product_type:
        return "executable"
    if "macro" in product_type:
        return "macro"
    if "plugin" in product_type:
        return "plugin"
    return "unknown"


def non_library_reason(kind: str) -> str:
    return {
        "executable": "SwiftPM executable product; no iOS library import host is generated",
        "macro": "SwiftPM macro product; compiler-plugin fixture is validated separately",
        "plugin": "SwiftPM plugin product; host application build is not applicable",
    }.get(kind, "unknown SwiftPM product type; fail closed")


def source_for(product: dict, modules: list[str]) -> str:
    imports = "\n".join(f"import {module}" for module in modules)
    return f'''// English: Minimal iOS host source for the isolated SwiftPM product {product["name"]}.
// Español: Fuente mínima del host iOS para el producto SwiftPM aislado {product["name"]}.
// 中文：用于隔离验证 SwiftPM product {product["name"]} 的最小 iOS 宿主源码。
import UIKit
{imports}

@main
final class ConsumerApp: UIResponder, UIApplicationDelegate {{
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {{
        window = UIWindow(frame: UIScreen.main.bounds)
        window?.rootViewController = UIViewController()
        window?.makeKeyAndVisible()
        return true
    }}
}}
'''


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--manifest-json", type=Path)
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[2]
    if args.manifest_json is not None:
        products = json.loads(args.manifest_json.read_text())['products']
    else:
        result = subprocess.run(
            swift_package_command(root, "dump-package"),
            cwd=root,
            text=True,
            capture_output=True,
            check=False,
        )
        if result.returncode != 0:
            print(result.stderr, file=sys.stderr)
            return result.returncode
        products = json.loads(result.stdout)['products']
    fixture_root = root / "Tests/SPMConsumerFixtures"
    generated_root = fixture_root / "Generated"
    generated_root.mkdir(parents=True, exist_ok=True)
    expected_dirs = {safe_name(product["name"]) for product in products}
    for stale_dir in generated_root.iterdir():
        if stale_dir.is_dir() and stale_dir.name not in expected_dirs:
            shutil.rmtree(stale_dir)
    index: list[dict] = []
    for product in products:
        if product["name"] == "PooToolsNetWork":
            raise ValueError("retired product spelling PooToolsNetWork must not be generated")
        kind = product_kind(product)
        modules = module_names(product) if kind == "library" else []
        safe = safe_name(product["name"])
        product_dir = generated_root / safe
        product_dir.mkdir(parents=True, exist_ok=True)
        if kind == "library":
            (product_dir / "ImportSmoke.swift").write_text(source_for(product, modules))
            (product_dir / "APISmoke.swift").write_text(
                "// English: Import-only smoke coverage is intentional; product APIs differ.\n"
                "// Español: La cobertura de humo solo importa el módulo porque las APIs varían.\n"
                "// 中文：这里只做模块导入冒烟检查，因为各 product API 不同。\n"
                "import UIKit\n"
                + "\n".join(f"import {module}" for module in modules)
                + "\n"
            )
        index.append({
            "product": product["name"],
            "targets": product.get("targets", []),
            "modules": modules,
            "kind": kind,
            "targetName": f"SPMConsumer_{safe}" if kind == "library" else "",
            "status": "not_run" if kind == "library" else "not_applicable",
            "statusReason": "independent iOS consumer build required" if kind == "library" else non_library_reason(kind),
        })

    (generated_root / "ProductIndex.json").write_text(json.dumps(index, ensure_ascii=False, indent=2) + "\n")
    (fixture_root / "ProductImportMatrix.json").write_text(json.dumps({
        "generatedFrom": "swift package dump-package",
        "statusMeaning": "not_run is not a pass; each library product requires an independent iOS host build",
        "products": index,
    }, ensure_ascii=False, indent=2) + "\n")
    (fixture_root / "README.md").write_text(
        "# SwiftPM consumer fixtures\n\n"
        "Generated sources cover every library product and are consumed by `Tests/SPMConsumerHost`.\n"
        "The generated status is `not_run` until the independent Xcode target is built.\n\n"
        "生成源码覆盖每个 library product；只有 Xcode 独立 consumer target 构建成功后才能记录 pass。\n"
    )
    print(f"consumer_products={len(index)} library_products={sum(item['kind'] == 'library' for item in index)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

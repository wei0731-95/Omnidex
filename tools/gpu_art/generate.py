#!/usr/bin/env python3
"""用另一台電腦上的 NVIDIA 顯卡（例如 RTX 3070）生成 Omnidex 的固定素材。

會自動判斷對方跑的是 ComfyUI（預設埠 8188）還是 Stable Diffusion WebUI / Forge（--api，預設埠 7860）。
只用 Python 標準函式庫，不用另外安裝套件。

用法（在專案根目錄）：
  python3 tools/gpu_art/generate.py --host 192.168.0.20             # 全部素材，每張 3 個候選
  python3 tools/gpu_art/generate.py --host desktop-xxxx --only bg_brawl --variants 4
  OMNIDEX_GPU_HOST=192.168.0.20 python3 tools/gpu_art/generate.py --list-models

輸出：
  GPUAssets/candidates/<名稱>_<n>.png   每個候選
  GPUAssets/<名稱>.png                  預設挑第 1 張，可以自己換成喜歡的那張
挑好之後匯入 App：
  swiftc -O tools/import_assets.swift -o /tmp/import_assets && /tmp/import_assets --from GPUAssets bg_brawl npc_fish ...
"""
from __future__ import annotations

import argparse
import base64
import json
import os
import random
import shutil
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MANIFEST = Path(__file__).with_name("assets.json")
OUT = ROOT / "GPUAssets"

# 依素材種類決定比例：(SDXL 尺寸, SD1.5 尺寸)
SIZES = {
    "scene": ((768, 1344), (512, 896)),     # 9:16 直式背景
    "avatar": ((1024, 1024), (512, 512)),
    "object": ((1024, 1024), (512, 512)),
    "creature": ((1024, 1024), (512, 512)),
    "mascot": ((1024, 1024), (512, 512)),
    "banner": ((1344, 768), (896, 512)),     # 16:9 必殺演出橫幅
}


def http(method: str, url: str, body: dict | None = None, timeout: float = 30) -> bytes:
    data = json.dumps(body).encode() if body is not None else None
    request = urllib.request.Request(url, data=data, method=method, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(request, timeout=timeout) as response:
        return response.read()


def get_json(url: str, timeout: float = 10):
    return json.loads(http("GET", url, timeout=timeout))


# MARK: - 偵測

def detect(host: str, port: int | None) -> tuple[str, str]:
    """回傳 (後端種類, base URL)。"""
    candidates = [(port, None)] if port else [(8188, "comfy"), (7860, "a1111"), (7861, "a1111")]
    for p, hint in candidates:
        base = f"http://{host}:{p}"
        if hint in (None, "comfy"):
            try:
                get_json(f"{base}/system_stats", timeout=4)
                return "comfy", base
            except Exception:
                pass
        if hint in (None, "a1111"):
            try:
                get_json(f"{base}/sdapi/v1/sd-models", timeout=4)
                return "a1111", base
            except Exception:
                pass
    raise SystemExit(
        f"連不到 {host} 上的生圖服務。\n"
        "- ComfyUI：啟動時加 --listen，防火牆允許 8188\n"
        "- SD WebUI / Forge：COMMANDLINE_ARGS 加 --api --listen，防火牆允許 7860"
    )


# MARK: - 模型與參數

def family(model_name: str) -> str:
    name = model_name.lower()
    if "z-image" in name or "z_image" in name or "zimage" in name:
        return "zimage-turbo" if "turbo" in name else "zimage"
    if "flux" in name:
        return "flux-schnell" if "schnell" in name else "flux"
    if any(k in name for k in ("lightning", "hyper", "turbo", "lcm")):
        return "xl-fast"
    if any(k in name for k in ("xl", "pony", "illustrious", "noob", "juggernaut", "playground")):
        return "xl"
    return "sd15"


SAMPLING = {
    # steps, cfg, comfy sampler, comfy scheduler, a1111 sampler
    "xl": (28, 6.0, "dpmpp_2m", "karras", "DPM++ 2M"),
    "xl-fast": (8, 2.0, "dpmpp_sde", "karras", "DPM++ SDE"),
    "sd15": (28, 7.0, "dpmpp_2m", "karras", "DPM++ 2M"),
    "flux": (20, 1.0, "euler", "simple", "Euler"),
    "flux-schnell": (4, 1.0, "euler", "simple", "Euler"),
    # Z-Image：模型、文字編碼器、VAE 是分開的檔案，只支援 ComfyUI
    "zimage-turbo": (9, 1.0, "res_multistep", "simple", ""),
    "zimage": (25, 4.0, "res_multistep", "simple", ""),
}


def pick_model(models: list[str]) -> str:
    if not models:
        raise SystemExit("生圖軟體裡沒有可用的模型。請放一個 SDXL 模型到 models/checkpoints，或安裝 Z-Image。")
    # 8GB 顯存：SDXL 最穩；有 Flux 也可以，但慢很多，放在後面
    ranked = sorted(models, key=lambda m: {"xl": 0, "xl-fast": 1, "zimage-turbo": 2, "zimage": 3, "sd15": 4, "flux-schnell": 5, "flux": 6}[family(m)])
    return ranked[0]


def size_for(kind: str, fam: str) -> tuple[int, int]:
    xl, sd15 = SIZES[kind]
    return sd15 if fam == "sd15" else xl


# MARK: - ComfyUI

def comfy_choices(base: str, node: str, field: str) -> list[str]:
    """某個節點的下拉選單裡有哪些檔案；沒裝這個節點就回傳空的。"""
    try:
        return list(get_json(f"{base}/object_info/{node}")[node]["input"]["required"][field][0])
    except (urllib.error.URLError, KeyError, IndexError, TypeError):
        return []


def comfy_models(base: str) -> list[str]:
    models = comfy_choices(base, "CheckpointLoaderSimple", "ckpt_name")
    # Z-Image 不是 checkpoint，放在 diffusion_models / unet（GGUF 量化版 8GB 顯存也跑得動）
    split = comfy_choices(base, "UnetLoaderGGUF", "unet_name") + comfy_choices(base, "UNETLoader", "unet_name")
    return models + [m for m in split if family(m).startswith("zimage")]


def pick_file(names: list[str], keywords: tuple[str, ...], what: str) -> str:
    for keyword in keywords:
        for name in names:
            if keyword in name.lower():
                return name
    raise SystemExit(f"找不到 Z-Image 需要的{what}（檔名要有 {' 或 '.join(keywords)}）")


def zimage_nodes(base: str, model: str) -> dict:
    """Z-Image 的載入節點，輸出編號和一般流程一致：模型 4、文字編碼器 40、VAE 41。"""
    clip = pick_file(comfy_choices(base, "CLIPLoader", "clip_name"), ("qwen_3_4b", "qwen"), "文字編碼器")
    vae = pick_file(comfy_choices(base, "VAELoader", "vae_name"), ("zimage_ae", "ae.safetensors", "ae"), "VAE")
    loader = {"class_type": "UnetLoaderGGUF", "inputs": {"unet_name": model}} if model.lower().endswith(".gguf") else \
             {"class_type": "UNETLoader", "inputs": {"unet_name": model, "weight_dtype": "default"}}
    return {
        "39": loader,
        "4": {"class_type": "ModelSamplingAuraFlow", "inputs": {"model": ["39", 0], "shift": 3.0}},
        "40": {"class_type": "CLIPLoader", "inputs": {"clip_name": clip, "type": "lumina2"}},
        "41": {"class_type": "VAELoader", "inputs": {"vae_name": vae}},
    }


def comfy_generate(base: str, model: str, prompt: str, negative: str, size, seed: int, steps: int, cfg: float, sampler: str, scheduler: str) -> bytes:
    width, height = size
    split = family(model).startswith("zimage")
    clip = ["40", 0] if split else ["4", 1]
    vae = ["41", 0] if split else ["4", 2]
    loaders = zimage_nodes(base, model) if split else {"4": {"class_type": "CheckpointLoaderSimple", "inputs": {"ckpt_name": model}}}
    latent = "EmptySD3LatentImage" if split else "EmptyLatentImage"
    workflow = {
        **loaders,
        "5": {"class_type": latent, "inputs": {"width": width, "height": height, "batch_size": 1}},
        "6": {"class_type": "CLIPTextEncode", "inputs": {"text": prompt, "clip": clip}},
        "7": {"class_type": "CLIPTextEncode", "inputs": {"text": negative, "clip": clip}},
        "3": {"class_type": "KSampler", "inputs": {
            "seed": seed, "steps": steps, "cfg": cfg, "sampler_name": sampler, "scheduler": scheduler, "denoise": 1.0,
            "model": ["4", 0], "positive": ["6", 0], "negative": ["7", 0], "latent_image": ["5", 0]}},
        "8": {"class_type": "VAEDecode", "inputs": {"samples": ["3", 0], "vae": vae}},
        "9": {"class_type": "SaveImage", "inputs": {"filename_prefix": "omnidex", "images": ["8", 0]}},
    }
    response = json.loads(http("POST", f"{base}/prompt", {"prompt": workflow, "client_id": str(uuid.uuid4())}))
    prompt_id = response["prompt_id"]
    deadline = time.time() + 600
    while time.time() < deadline:
        time.sleep(1.5)
        history = get_json(f"{base}/history/{prompt_id}")
        if prompt_id not in history:
            continue
        entry = history[prompt_id]
        status = entry.get("status", {})
        if status.get("status_str") == "error":
            raise RuntimeError(f"ComfyUI 生成失敗：{json.dumps(status.get('messages', []), ensure_ascii=False)[:400]}")
        images = entry.get("outputs", {}).get("9", {}).get("images", [])
        if images:
            image = images[0]
            query = urllib.parse.urlencode({"filename": image["filename"], "subfolder": image.get("subfolder", ""), "type": image.get("type", "output")})
            return http("GET", f"{base}/view?{query}", timeout=60)
    raise TimeoutError("ComfyUI 超過 10 分鐘沒有畫完")


# MARK: - SD WebUI / Forge

def a1111_models(base: str) -> list[str]:
    return [m["title"] for m in get_json(f"{base}/sdapi/v1/sd-models")]


def a1111_generate(base: str, model: str, prompt: str, negative: str, size, seed: int, steps: int, cfg: float, sampler: str) -> bytes:
    width, height = size
    body = {
        "prompt": prompt, "negative_prompt": negative, "width": width, "height": height,
        "steps": steps, "cfg_scale": cfg, "sampler_name": sampler, "seed": seed, "batch_size": 1,
        "override_settings": {"sd_model_checkpoint": model}, "override_settings_restore_afterwards": False,
    }
    response = json.loads(http("POST", f"{base}/sdapi/v1/txt2img", body, timeout=600))
    return base64.b64decode(response["images"][0].split(",", 1)[-1])


# MARK: - 主程式

def main() -> None:
    parser = argparse.ArgumentParser(description="用區網 GPU 生成 Omnidex 素材")
    parser.add_argument("--host", default=os.environ.get("OMNIDEX_GPU_HOST"), help="生圖電腦的 IP 或名稱（也可用環境變數 OMNIDEX_GPU_HOST）")
    parser.add_argument("--port", type=int, help="不指定就自動試 8188、7860、7861")
    parser.add_argument("--model", help="指定模型檔名；不指定就自動挑 SDXL")
    parser.add_argument("--only", nargs="*", help="只生成這些素材")
    parser.add_argument("--variants", type=int, default=3, help="每個素材生成幾個候選")
    parser.add_argument("--steps", type=int)
    parser.add_argument("--cfg", type=float)
    parser.add_argument("--seed", type=int, help="固定起始種子，方便重現")
    parser.add_argument("--list-models", action="store_true")
    args = parser.parse_args()
    if not args.host:
        parser.error("請用 --host 指定生圖電腦（或設定 OMNIDEX_GPU_HOST）")

    backend, base = detect(args.host, args.port)
    models = comfy_models(base) if backend == "comfy" else a1111_models(base)
    print(f"✓ 找到 {'ComfyUI' if backend == 'comfy' else 'SD WebUI'}：{base}")
    if args.list_models:
        for m in models:
            print(f"  [{family(m)}] {m}")
        return
    model = args.model or pick_model(models)
    fam = family(model)
    steps, cfg, comfy_sampler, comfy_scheduler, a1111_sampler = SAMPLING[fam]
    steps = args.steps or steps
    cfg = args.cfg or cfg
    print(f"✓ 模型：{model}（{fam}，{steps} 步，CFG {cfg}）")

    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    style = manifest["styles"]
    assets = [a for a in manifest["assets"] if not args.only or a["name"] in args.only]
    if not assets:
        raise SystemExit(f"找不到素材：{args.only}")
    (OUT / "candidates").mkdir(parents=True, exist_ok=True)
    rng = random.Random(args.seed)

    for asset in assets:
        name, kind = asset["name"], asset["kind"]
        prompt = f"{asset['prompt']} {style[kind]['suffix']}".strip()
        negative = style[kind]["negative"]
        size = size_for(kind, fam)
        for n in range(1, args.variants + 1):
            seed = rng.randrange(1, 2**31)
            started = time.time()
            try:
                if backend == "comfy":
                    png = comfy_generate(base, model, prompt, negative, size, seed, steps, cfg, comfy_sampler, comfy_scheduler)
                else:
                    png = a1111_generate(base, model, prompt, negative, size, seed, steps, cfg, a1111_sampler)
            except (urllib.error.URLError, RuntimeError, TimeoutError, KeyError) as error:
                print(f"✗ {name} #{n}：{error}", file=sys.stderr)
                continue
            path = OUT / "candidates" / f"{name}_{n}.png"
            path.write_bytes(png)
            print(f"✓ {name} #{n}  {size[0]}×{size[1]}  seed {seed}  {time.time() - started:.1f}s")
            final = OUT / f"{name}.png"
            if not final.exists():   # 第一張成功的當預設
                shutil.copy(path, final)
    print(f"完成。候選在 {OUT / 'candidates'}，挑好的放成 GPUAssets/<名稱>.png 再匯入。")


if __name__ == "__main__":
    main()

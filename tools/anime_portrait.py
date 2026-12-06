#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Shogo Muramatsu
"""Anime-style portrait from a face photo (AnimatedSlide, asl.makeAnimePortrait).

    python anime_portrait.py --photo me.jpg --out <folder> [--seed 0] [--steps 40] [--size 1024] [--quant auto]

Writes into <folder>:
    base.png          anime-style head-and-shoulders portrait, facing front, eyes open, mouth closed, plain background
    eyes_closed.png   the same picture with the eyes closed
    mouth_half.png    the same picture with the mouth slightly open
    mouth_open.png    the same picture with the mouth wide open
    alpha.png         the person's mask of base.png (white = person)
    info.json         model, seed, steps, prompts, seconds

Everything runs on this PC (Qwen-Image-Edit-2511, Apache-2.0, through diffusers; background removal with rembg's
isnet-anime, Apache-2.0). The photo is not sent anywhere and is not copied into <folder>. Only for the presenter's own face.

Memory: --quant none does the work in stages, each part loaded straight onto the GPU and freed before the next
(text encoder -> prompt embeddings, then the bfloat16 image model): about 43 GB of GPU memory and 12 GB of main memory.
--quant 8bit loads both parts in 8 bit (bitsandbytes) instead: about 28 GB of GPU memory and 26 GB of main memory, slower
(about 4.5 min a picture). --quant auto (default) takes none when the GPU has 46 GB or more, else 8bit.
4 bit (nf4) was tried and gave pictures full of noise.
Moving the whole bfloat16 model between main memory and the GPU (enable_model_cpu_offload) needed 54 GB of main memory and
ran a 64 GB PC out of memory, taking other programs down with it, so it is not used.
"""
import argparse
import json
import os
import sys
import time

PROMPTS = {
    "base": ("Turn this photo into a clean anime-style illustration of the same person: head and shoulders, facing the viewer, "
             "eyes open, mouth closed with a gentle neutral expression, keep the hairstyle, face shape and clothing exactly as in the photo, "
             "do not add anything that is not in the photo (such as eyeglasses, hats or jewelry), "
             "soft cel shading, clear outlines, plain pure white background."),
    "eyes_closed": ("Close the person's eyes as in a blink, drawn in the same anime style as gently curved dark eyelash lines, "
                    "same eyebrows. Keep everything else exactly the same."),
    "mouth_half": ("Make the person's lips part slightly, a small natural opening as in the middle of calm talking, "
                   "no teeth visible, same calm expression. Keep everything else exactly the same."),
    "mouth_open": ("Open the person's mouth moderately, as when saying 'a' in calm talking (about a third of the mouth width), "
                   "no teeth visible, same calm expression and eyebrows. Keep everything else exactly the same."),
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--photo", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--model", default="Qwen/Qwen-Image-Edit-2511")
    ap.add_argument("--seed", type=int, default=0)
    ap.add_argument("--steps", type=int, default=40)
    ap.add_argument("--size", type=int, default=1024, help="longer side of the picture (pixels)")
    ap.add_argument("--only", default="", help="comma separated subset of base,eyes_closed,mouth_half,mouth_open,alpha")
    ap.add_argument("--glasses", default="photo", choices=["photo", "remove"],
                    help="photo: as in the photo (add none), remove: draw the person without eyeglasses")
    ap.add_argument("--extra-file", default="", help="UTF-8 text file with an extra instruction appended to the base prompt")
    ap.add_argument("--quant", default="auto", choices=["auto", "none", "8bit"], help="weights of the model (see above)")
    a = ap.parse_args()
    if a.glasses == "remove":
        PROMPTS["base"] = PROMPTS["base"].replace("soft cel shading,", "remove the eyeglasses and draw the eyes without glasses, soft cel shading,")
    if a.extra_file:
        with open(a.extra_file, encoding="utf-8") as f:
            extra = f.read().strip()
        if extra:
            PROMPTS["base"] = PROMPTS["base"] + " " + extra

    import torch
    from PIL import Image, ImageOps

    os.makedirs(a.out, exist_ok=True)
    if a.quant == "auto":
        a.quant = "none" if torch.cuda.get_device_properties(0).total_memory >= 46 * 2**30 else "8bit"
    want = [w for w in a.only.split(",") if w] or list(PROMPTS) + ["alpha"]
    t0 = time.time()
    info = {"model": a.model, "seed": a.seed, "steps": a.steps, "quant": a.quant, "prompts": PROMPTS, "license": "Apache-2.0"}

    gen_keys = [k for k in PROMPTS if k in want]
    if gen_keys:
        import gc
        from diffusers import QwenImageEditPlusPipeline, QwenImageTransformer2DModel
        from diffusers.pipelines.qwenimage.pipeline_qwenimage_edit_plus import CONDITION_IMAGE_SIZE, calculate_dimensions
        bf16 = torch.bfloat16

        def free():
            gc.collect()
            torch.cuda.empty_cache()

        def run(img, **kw):
            with torch.inference_mode():
                return kw.pop("pipe")(image=[img], true_cfg_scale=4.0, guidance_scale=1.0, num_inference_steps=a.steps,
                                      generator=torch.manual_seed(a.seed), num_images_per_prompt=1, **kw).images[0]

        if a.quant == "8bit":
            from diffusers.quantizers import PipelineQuantizationConfig
            q = PipelineQuantizationConfig(quant_backend="bitsandbytes_8bit", quant_kwargs={"load_in_8bit": True},
                                           components_to_quantize=["transformer", "text_encoder"])
            pipe8 = QwenImageEditPlusPipeline.from_pretrained(a.model, torch_dtype=bf16, quantization_config=q).to("cuda")
            pipe8.set_progress_bar_config(disable=True)

            def edits(img, prompts):
                return [run(img, pipe=pipe8, prompt=p, negative_prompt=" ") for p in prompts]
        else:
            def edits(img, prompts):
                # 1) the text encoder alone on the GPU: prompt embeddings (they depend on the input picture too)
                pe = QwenImageEditPlusPipeline.from_pretrained(a.model, transformer=None, vae=None, torch_dtype=bf16)
                pe.text_encoder.to("cuda")
                w, h = calculate_dimensions(CONDITION_IMAGE_SIZE, img.width / img.height)
                cond = [pe.image_processor.resize(img, h, w)]
                cpu = lambda t: None if t is None else t.cpu()
                with torch.inference_mode():
                    neg = [cpu(t) for t in pe.encode_prompt(image=cond, prompt=" ", device="cuda")]
                    emb = [[cpu(t) for t in pe.encode_prompt(image=cond, prompt=p, device="cuda")] for p in prompts]
                del pe
                free()
                # 2) the bfloat16 image model straight onto the GPU (not through main memory)
                tr = QwenImageTransformer2DModel.from_pretrained(a.model, subfolder="transformer", torch_dtype=bf16, device_map="cuda")
                pipe = QwenImageEditPlusPipeline.from_pretrained(a.model, transformer=tr, text_encoder=None, torch_dtype=bf16)
                pipe.vae.to("cuda")
                pipe.set_progress_bar_config(disable=True)
                gpu = lambda t: None if t is None else t.to("cuda")
                out = [run(img, pipe=pipe, prompt_embeds=gpu(e[0]), prompt_embeds_mask=gpu(e[1]),
                           negative_prompt_embeds=gpu(neg[0]), negative_prompt_embeds_mask=gpu(neg[1])) for e in emb]
                del pipe, tr
                free()
                return out

        base_file = os.path.join(a.out, "base.png")
        if "base" in gen_keys:
            photo = ImageOps.exif_transpose(Image.open(a.photo)).convert("RGB")
            photo.thumbnail((a.size, a.size))
            edits(photo, [PROMPTS["base"]])[0].save(base_file)
            print("base", round(time.time() - t0, 1), flush=True)
        base = Image.open(base_file).convert("RGB")
        keys = [k for k in gen_keys if k != "base"]
        for k, img in zip(keys, edits(base, [PROMPTS[k] for k in keys]) if keys else []):
            if img.size != base.size:
                img = img.resize(base.size, Image.LANCZOS)
            img.save(os.path.join(a.out, k + ".png"))
        if keys:
            print(",".join(keys), round(time.time() - t0, 1), flush=True)
        info["gpu_peak_gb"] = round(torch.cuda.max_memory_allocated() / 2**30, 1)
        free()

    if "alpha" in want:
        from rembg import new_session, remove
        base = Image.open(os.path.join(a.out, "base.png")).convert("RGB")
        # CPU で十分速い (数秒)。onnxruntime の CUDA 版は torch の CUDA と版が合わないことがある
        m = remove(base, session=new_session("isnet-anime", providers=["CPUExecutionProvider"]), only_mask=True)
        m.save(os.path.join(a.out, "alpha.png"))
        print("alpha", round(time.time() - t0, 1), flush=True)

    info["seconds"] = round(time.time() - t0, 1)
    with open(os.path.join(a.out, "info.json"), "w", encoding="utf-8") as f:
        json.dump(info, f, ensure_ascii=False, indent=1)
    return 0


if __name__ == "__main__":
    sys.exit(main())

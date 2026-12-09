---
name: benchmark-comparison-chart
description: Build the light-theme HTML comparison chart (horizontal-bar panel per benchmark, new model's quant variants highlighted in blue) comparing a benchmarked model against the reference runs in results/. Use when asked for a comparison chart/image/page/"so sánh" of benchmark scores between models, or after a campaign finishes and a visual comparison is wanted.
---

# Benchmark comparison chart (HTML)

Output: one self-contained HTML file, `results/<name>-comparison.html` (e.g. `results/ergo-comparison.html`).
Always HTML, never PNG (user preference).

## Style (fixed, from the user's reference `benchmarks.png`)

- Light theme, white background, system sans-serif.
- One panel per benchmark: bold title, grey subtitle with **only the metric and N** (no notes, no caveats, no footnotes).
- Horizontal bars, sorted high to low, value (1 decimal) on the right, bar length = value / panel max.
- Highlight the new model's arms: bold label + blue bar. First (main / higher precision) arm `#2563eb`, second arm `#60a5fa`. Every other model is grey `#cbd5e1`.
- 3 panels per row (440 px each), last row centered.

## Steps

1. Copy `template.html` (this skill dir) to `results/<name>-comparison.html`.
2. Edit only the three JS constants:
   - `MODELS`: display names, new model's arms first, then reference runs (`DeepSeek V4.1 Flash FP8`, `DeepSeek V4.1 Flash NVFP4`, `GLM 5.3 FP8`, `GLM 5.3 NVFP4`, ... whichever the user asks for).
   - `CLS`: map each highlighted arm to `"ergo ergo8"` (dark blue) or `"ergo ergo4"` (light blue). Class names are generic; keep them.
   - `PANELS`: `[title, metric subtitle, values in MODELS order]`.
   Also update `<title>`.
3. Take numbers from each run's `results/<run>/README.md` summary table. Do not recompute.

## Benchmark choices

| Panel | Subtitle | Source value |
|---|---|---|
| GPQA Diamond | accuracy, flexible-extract (198) | flexible-extract |
| MMLU-Pro | accuracy (504), bold answers accepted | **bold-accepted** score, not stock |
| LiveCodeBench | pass@1 (200) | |
| SciCode | sub-step accuracy (30 problems) | sub-step %, not whole-problem |
| HLE | accuracy, LLM judge (250) | deepseek-v4-pro judge |
| BFCL v4 Non-Live | single-turn accuracy | separate panel |
| BFCL v4 Live | single-turn accuracy | separate panel |
| DeepSWE | pass@1 (64 tasks) | reward |

- Skip SWE-bench Pro while scores carry the git-history leak (see run-benchmark-campaign), and skip any benchmark a compared model has no complete score for, unless the user says otherwise.
- If a run's MMLU-Pro README only has the stock number, ask or rescore before mixing scorers.

## Check

No browser on the VM; verify by reading the arrays (each `PANELS` row has exactly `MODELS.length` values) and give the user the absolute path to open.

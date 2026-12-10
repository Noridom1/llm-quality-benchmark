---
name: benchmark-comparison-chart
description: Maintain the interactive light-theme HTML comparison page (results/benchmark-comparison.html; horizontal-bar panel per benchmark, toggles for which benchmarks/models are shown and which models are highlighted) that compares every benchmarked model. Use when asked for a comparison chart/image/page/"so sánh" of benchmark scores between models, or after a campaign finishes and the new model should be added.
---

# Benchmark comparison page (interactive HTML)

One self-contained page holds every model: `results/benchmark-comparison.html` (it replaced the static
Ergo-only `ergo-comparison.html`). `template.html` in this skill dir is a copy of it; keep the two in sync.
Always HTML, never PNG (user preference).

## What the page does

- Control bar on top: **Preset** chips, **Benchmarks** chips (show/hide panels), **Models** chips (show/hide rows, grouped by
  family), **Highlight** chips (bold label + colored bar). all/none/clear buttons. The view is stored in the URL hash, so a
  link reproduces it.
- Panels: same style as the user's reference `benchmarks.png`. Light theme, bold title, grey subtitle with **only the metric and N**
  (no notes, no caveats), horizontal bars sorted high to low, value with 1 decimal, bar length = value / max of the shown rows,
  3 panels per row at 440 px, last row centered. Non-highlighted bars are grey `#cbd5e1`.
- Highlight colors go out in click order: `#2563eb` (main / higher-precision arm), `#60a5fa` (second arm), then amber,
  emerald, violet, ...
- A model with `null` for a benchmark is simply absent from that panel. A panel with no rows is hidden.

## Adding a new model (the usual job)

Edit only the data block at the top of the `<script>`:

1. `MODELS`: add one row per arm, `[display name, family, run dir, ...values in BENCHES order]`, `null` where not run.
   Keep a family's rows together (the Models chips break lines by family).
2. `PRESETS`: add a preset for the new comparison, e.g. `"<Model> vs DeepSeek / GLM 5.3"` with `m` (shown), `h` (highlighted,
   main arm first), `b` (benchmarks). Set `DEFAULT_PRESET` to it, so the page opens on the newest comparison.
3. Avoid reordering or deleting existing `MODELS`/`BENCHES` entries: the URL hash stores indexes, so old links would
   point at other models.
4. Copy the page to `template.html`.

Take numbers from each run's `results/<run>/README.md` summary table. Do not recompute.

## Benchmarks

| id | Panel | Subtitle | Source value |
|---|---|---|---|
| gpqa | GPQA Diamond | accuracy, flexible-extract (198) | flexible-extract |
| mmlu | MMLU-Pro | accuracy (504), bold answers accepted | **bold-accepted** score if the README has one, else stock (same thing for models that do not answer in markdown bold) |
| lcb | LiveCodeBench | pass@1 (200) | |
| scicode | SciCode | sub-step accuracy (30 problems) | sub-step %, not whole-problem |
| hle | HLE | accuracy, LLM judge (250) | deepseek-v4-pro judge |
| bfclnl | BFCL v4 Non-Live | single-turn accuracy | |
| bfcll | BFCL v4 Live | single-turn accuracy | |
| deepswe | DeepSWE | pass@1 (64 tasks) | reward |

- SWE-bench Pro is left out while scores carry the git-history leak (see run-benchmark-campaign). If a clean benchmark is
  added, append it to `BENCHES` and append one value to every `MODELS` row.
- gemma4-31b-fp8 DeepSWE is 0/44 valid trials (20 excluded), shown as 0.0.

## Check

No browser on the VM. Validate with node: every `MODELS` row has `3 + BENCHES.length` entries, every preset model exists,
`node --check` on the extracted script. For a click-through test, install `jsdom` in `$CLAUDE_JOB_DIR/tmp` and click the chips.
Give the user the absolute path to open.

## general-docs copy

The team docs repo `~/general-docs/llm-quality-benchmark/` has two pages to keep in step (same data):
`comparison-chart.html` (this page, with general-docs model names such as `GLM-5.3 FP8`, `DeepSeek-V4.1-Flash FP8`)
and `comparison.html` (Vietnamese table page with deltas, includes SWE-bench Pro; `null` = not run). A new model there
also needs `models/<model>.md` and a column in the README comparison table. Follow that repo's CONTRIBUTING.md
(`status: draft`, branch `docs/<topic>`, every number links the harness `results/<run>/README.md`).

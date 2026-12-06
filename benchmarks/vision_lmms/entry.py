"""Entry point (copied from the lmms-eval trial): optional round-robin stratified ordering for --limit, then lmms-eval's CLI.

LMMS_STRATIFY_FIELD=subtype  -> docs are visited round-robin across that field's values, so
--limit N takes a spread instead of the first N rows. The dataset itself is reordered (both the\nmedia and no-media copies), so doc_id is the position in the stratified order.
Unset -> stock behaviour. Docs/prompts/scorers are never modified."""
import os, runpy, sys
from collections import defaultdict

field = os.environ.get("LMMS_STRATIFY_FIELD")
if field:
    from lmms_eval.api.task import ConfigurableTask

    def _perm(ds):
        groups = defaultdict(list)
        for i, v in enumerate(ds[field]):
            groups[str(v)].append(i)
        pools = [groups[k] for k in sorted(groups)]
        return [p[j] for j in range(max(map(len, pools))) for p in pools if j < len(p)]

    _orig_download = ConfigurableTask.download

    def download(self, *a, **k):
        _orig_download(self, *a, **k)
        for attr in ("dataset", "dataset_no_image"):
            dd = getattr(self, attr, None)
            if dd is None:
                continue
            for split in list(dd):
                if field in dd[split].column_names:
                    dd[split] = dd[split].select(_perm(dd[split]))

    ConfigurableTask.download = download

sys.argv[0] = "lmms_eval"
runpy.run_module("lmms_eval", run_name="__main__")

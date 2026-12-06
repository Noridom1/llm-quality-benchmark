"""Streaming + reasoning_content shim for lmms-eval's OpenAI SDK calls.

Load with PYTHONPATH=<this dir> and LMMS_STREAM_PATCH=1.

lmms-eval's `openai` model calls `client.chat.completions.create(...)` without
streaming and reads only `message.content`. For reasoning models behind a
gateway this means (a) the connection is idle until the whole trace is done and
(b) a run that spends its budget thinking returns empty content and is retried.

This wraps `Completions.create` so that non-streaming calls are sent with
stream=True, accumulated, and returned as a normal ChatCompletion. If content is
empty it falls back to reasoning_content, as the repo's lm-eval patch does
(benchmarks/_shared/lm-eval-streaming/sitecustomize.py).

The fallback is skipped for short calls (max tokens <= 100): LLM-judge calls such
as BabyVision's (max_tokens=10) must not have a reasoning trace parsed as a verdict.

Short calls also get thinking disabled via extra_body (chat_template_kwargs and
thinking), so the judge answers within its token budget. Set LMMS_JUDGE_THINK_OFF=0
to turn that off. Long calls (the model under test) are never touched.
"""

import os

if os.environ.get("LMMS_STREAM_PATCH") == "1":
    try:
        from openai.resources.chat.completions import Completions
        from openai.types.chat import ChatCompletion

        _orig_create = Completions.create

        def _create(self, *args, **kwargs):
            if kwargs.get("stream"):
                return _orig_create(self, *args, **kwargs)
            limit = kwargs.get("max_tokens") or kwargs.get("max_completion_tokens") or 0
            kwargs["stream"] = True
            # Short calls are LLM-judge verdicts: thinking must be off or the 10-token budget is
            # spent on reasoning and the reply is empty. Both field styles are sent so this works
            # across gateways; set LMMS_JUDGE_THINK_OFF=0 to disable. Never applied to long calls.
            if 0 < limit <= 100 and os.environ.get("LMMS_JUDGE_THINK_OFF", "1") != "0":
                eb = dict(kwargs.get("extra_body") or {})
                eb.setdefault("chat_template_kwargs", {"enable_thinking": False})
                eb.setdefault("thinking", {"type": "disabled"})
                kwargs["extra_body"] = eb
            kwargs.setdefault("stream_options", {"include_usage": True})
            content, reasoning, finish, usage, meta = {}, {}, {}, None, {}
            for chunk in _orig_create(self, *args, **kwargs):
                d = chunk.model_dump()
                for k in ("id", "model", "created"):
                    meta.setdefault(k, d.get(k))
                if d.get("usage"):
                    usage = d["usage"]
                for ch in d.get("choices") or []:
                    i = ch.get("index", 0)
                    delta = ch.get("delta") or {}
                    if delta.get("content"):
                        content[i] = content.get(i, "") + delta["content"]
                    rc = delta.get("reasoning_content") or delta.get("reasoning")
                    if rc:
                        reasoning[i] = reasoning.get(i, "") + rc
                    if ch.get("finish_reason"):
                        finish[i] = ch["finish_reason"]
            choices = []
            for i in sorted(set(content) | set(reasoning) | set(finish) | {0}):
                text = content.get(i, "")
                if not text and reasoning.get(i) and limit > 100:
                    text = reasoning[i]
                msg = {"role": "assistant", "content": text}
                if reasoning.get(i):
                    msg["reasoning_content"] = reasoning[i]
                choices.append({"index": i, "message": msg, "finish_reason": finish.get(i, "stop")})
            body = {
                "id": meta.get("id") or "stream",
                "object": "chat.completion",
                "created": meta.get("created") or 0,
                "model": meta.get("model") or kwargs.get("model", ""),
                "choices": choices,
            }
            if usage:
                body["usage"] = usage
            return ChatCompletion.model_validate(body)

        Completions.create = _create
    except Exception as exc:  # never break interpreter start-up
        print(f"[lmms-stream-patch] not installed: {exc}")

# --- HallusionBench judge routing -------------------------------------------------------------
# hallusion_bench/utils.py posts raw HTTP to $OPENAI_API_URL/chat/completions with model "gpt-4",
# max_tokens 16 and the Bearer key of $OPENAI_API_KEY (which is the key of the model under test).
# With LMMS_JUDGE_KEY set, calls to that judge URL get the judge's key, LMMS_JUDGE_MODEL in place
# of "gpt-4", and thinking disabled (a 16-token budget cannot hold a reasoning trace). The judge
# prompt and the correct/incorrect parsing are untouched.
if os.environ.get("LMMS_JUDGE_KEY"):
    try:
        import requests

        _judge_root = (os.environ.get("OPENAI_API_URL") or "").rstrip("/")
        _orig_post = requests.post

        def _post(url, *args, **kwargs):
            if _judge_root and str(url).startswith(_judge_root):
                headers = dict(kwargs.get("headers") or {})
                headers["Authorization"] = f"Bearer {os.environ['LMMS_JUDGE_KEY']}"
                kwargs["headers"] = headers
                body = kwargs.get("json")
                if isinstance(body, dict):
                    body = dict(body)
                    if os.environ.get("LMMS_JUDGE_MODEL"):
                        body["model"] = os.environ["LMMS_JUDGE_MODEL"]
                    if 0 < (body.get("max_tokens") or 0) <= 100 and os.environ.get("LMMS_JUDGE_THINK_OFF", "1") != "0":
                        body.setdefault("chat_template_kwargs", {"enable_thinking": False})
                        body.setdefault("thinking", {"type": "disabled"})
                    kwargs["json"] = body
            return _orig_post(url, *args, **kwargs)

        requests.post = _post
    except Exception as exc:
        print(f"[lmms-judge-patch] not installed: {exc}")

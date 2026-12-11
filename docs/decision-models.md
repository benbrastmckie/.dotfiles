# Sub-Quadratic and Decision Models

Two model providers wired through the existing sops path: SubQ (Savant and Snap) and TypeSafe
(the Jev System One model). Both are reached by API key over HTTPS; neither runs locally.

The two are grouped here because Snap and Jev are the same *kind* of model — a System One
decision model that returns typed probabilities instead of text — and because the integration
decision for each turns on the same property.

## What Is Configured

| Piece | Location | Notes |
|-------|----------|-------|
| Encrypted SubQ key | `secrets/secrets.yaml` (`subq_api_key`) | age-encrypted, committed encrypted |
| Encrypted TypeSafe key | `secrets/secrets.yaml` (`typesafe_api_key`) | age-encrypted, committed encrypted |
| Secret declarations | `modules/system/secrets.nix` | owner `benjamin`, mode `0400` |
| Runtime exports | `modules/system/shell.nix` | `SUBQ_API_KEY`, `TYPESAFE_API_KEY`, fish and bash |
| opencode provider | `config/opencode.json` (`subq`) | Savant only — see "Why Only Savant" below |

Both secrets are named for the **provider**, not the model: one TypeSafe key serves every Jev
version, and one SubQ key serves both Savant and Snap. Each vendor's own quickstart reads the
variable under the name used here, so no separate login step or config file is needed.

## Verify After a Rebuild

Both variables are exported from `interactiveShellInit`, so they reach interactive login shells
only. A fresh shell is required after `sudo nixos-rebuild switch --flake .#<hostname>`:

```bash
test -r /run/secrets/subq_api_key && test -r /run/secrets/typesafe_api_key && echo "secrets present"

# SubQ: a real completion. 200 with a choices[] array is success.
curl -s https://api.subq.ai/v1/chat/completions \
  -H "Authorization: Bearer $SUBQ_API_KEY" -H "content-type: application/json" \
  -d '{"model":"subq-savant-latest","max_tokens":8,"messages":[{"role":"user","content":"say ok"}]}'

# TypeSafe: a real decision. 200 with an answers{} object is success.
curl -s https://api.typesafe.ai/v1/systemone \
  -H "Authorization: Bearer $TYPESAFE_API_KEY" -H "content-type: application/json" \
  -d '{"model":"jev-1.14.0","state":"Customer says they were double charged.",
       "questions":{"billing":{"type":"noul","instructions":"Is this about billing?"}}}'
```

Do **not** verify either key with a `GET /v1/models` call. Both providers serve that endpoint
**without authentication** — `api.subq.ai/v1/models` returns 200 with no header at all, and so
does `api.aimlapi.com/v1/models`. A 200 there says nothing about whether a key is valid. Only a
call that consumes the credential discriminates. (`api.typesafe.ai/v1/models` *does* enforce
auth, returning 403 with no key and 401 with a bad one, but relying on that asymmetry is a trap
worth avoiding entirely.)

If a variable is empty, check `ls -l /run/secrets/<name>` for owner `benjamin` and mode `0400`.
Non-interactive contexts — systemd `--user` units in particular — do NOT inherit these
variables and must read `/run/secrets/<name>` directly, or use the `systemctl --user
set-environment` pattern in `modules/home/services/zotero-env.nix`.

## SubQ: Two Different Model Families

| Model | Endpoint | Shape |
|-------|----------|-------|
| `subq-savant-latest`, `subq-savant-1.4` | `/v1/chat/completions`, `/v1/responses` | Ordinary chat, 4M-token context |
| `subq-snap-*` | `/v1/systemone` only | Typed decisions, no text |

Savant is OpenAI-wire-compatible, so the `openai` SDK reaches it with only `base_url` changed:

```python
from openai import OpenAI
import os
c = OpenAI(base_url="https://api.subq.ai/v1", api_key=os.environ["SUBQ_API_KEY"])
c.chat.completions.create(model="subq-savant-latest", messages=[{"role":"user","content":"hi"}])
```

Two constraints on Savant, both enforced server-side:

- `temperature` must be `1` or omitted. Any other value is a hard `400 must be 1`.
- Reasoning is always on at high effort and cannot be disabled.

Tool calling works, so Savant is usable as an agent model rather than for chat alone.

### Why Only Savant Is an opencode Provider

All five Snap models reject `/v1/chat/completions` with `400 does not support completions
requests`. Snap answers only `POST /v1/systemone`, returns no text, and is therefore unreachable
through any OpenAI-compatible client. The `subq` provider in `config/opencode.json` registers
Savant alone, and sets the `temperature: false` capability flag so opencode omits the field
entirely — without that flag the provider fails on its first message.

The documented output limit of 64000 in that provider block is a deliberate conservative request
bound, not a discovered cap: the API accepts `max_tokens` up to at least 1000000. The 4000000
context figure is the documented one.

## TypeSafe: the Jev Decision Model

```
POST https://api.typesafe.ai/v1/systemone
Authorization: Bearer $TYPESAFE_API_KEY
```

One `state` string plus a `questions` object. Every question shares the single `state`, so
asking many questions in one call is the main efficiency lever.

| Type | `criteria` | Returns |
|------|-----------|---------|
| `noul` | none | one probability |
| `choice` | **object**, label to description | winning label, per-label probabilities, confidence |
| `score` | **array** of endpoints | continuous 0–1, plus `legend` and confidence |
| `box` | none | normalized `top`/`bottom`/`left`/`right` rectangle |

The `criteria` shape differs by type — an object for `choice`, an array for `score`. Passing an
array to `choice` yields `criteria: must be object`. `box` additionally requires the header
`TypeSafe-Danger-Zone-Images: true`; without it the call is refused with `400 "Images are
experimental"`.

Model IDs: `jev-latest` and `jev-preview` both currently resolve to `jev-1.14.0`. The pinned
`jev-1.13.0` and `jev-1.14.0` are callable even though `GET /v1/models` advertises only the two
aliases, so a version *can* be pinned — worth doing, since 1.14 is marked experimental. The
patch component is mandatory: bare `jev-1.14` returns `400 Unknown model`.

Small calls measure 282–374 input tokens, so `state` is expanded substantially server-side.
Budget on measured usage rather than on the visible length of the prompt.

## The Property That Governs Where These Belong

A System One model returns **no reasoning or justification** — only numbers. That makes Snap and
Jev a good fit for ranking, shortlisting and triage, and a poor fit anywhere a *reason* must be
persisted and later re-read.

If a decision's output has to be auditable, record the probability, the question type and the
model ID alongside it, so a later reader can tell what judged what. That is a partial mitigation,
not a substitute for an explanation.

## Gotchas

- **Snap and Jev overlap.** Both provide `noul`/`choice`/`score` over the same `state` +
  `questions` shape. Jev adds `box`; otherwise the two are near-substitutes, so running both
  means paying two vendors for one capability.
- **`/v1/decisions` is not a TypeSafe route.** It returns 404 there. It belongs to third-party
  gateways that front TypeSafe. TypeSafe's own path is `/v1/systemone`.
- **A console-issued TypeSafe key may not authenticate immediately.** TypeSafe documents no
  "created but not yet active" error distinct from a wrong key, so an inactive key and a bad one
  are indistinguishable from the client: both return `401 authentication_error`. Check the key's
  status at `console.typesafe.ai/keys` before debugging the request.
- **`api.typesafe.ai` and `api.subq.ai` return identical error envelopes**
  (`{"detail":{"error_type":...}}`), being the same platform software. An error shape alone does
  not identify which provider answered.
- **Pricing is unsettled.** SubQ's own pages have listed Savant as free and as
  $0.10/1M-in / $0.50/1M-out at the same time. Treat neither provider as reliably free; check
  current pricing before any batch workload.

## Rotating a Key

```bash
cd ~/.dotfiles
SOPS_AGE_KEY_FILE=~/.config/sops/age/keys.txt sops secrets/secrets.yaml
# replace the subq_api_key or typesafe_api_key value, save
sudo nixos-rebuild switch --flake .#<hostname>
```

Then open a fresh shell and re-run the verification calls above. Revoke the old key at the
provider's console only after the new one is confirmed working.

Edit the file through `sops` rather than scripting a `sops set` against it: a decrypt piped into
a `sops set` on the *same* file runs both halves of the pipeline concurrently, and the write can
truncate the file before the read completes, storing an empty value. Keep a copy of
`secrets/secrets.yaml` before any scripted edit.

## Related

- [`docs/configuration.md`](configuration.md) — core configuration details
- [`docs/hetzner.md`](hetzner.md) — the same sops-to-shell credential pattern for `HCLOUD_TOKEN`
- [`docs/sapience.md`](sapience.md) — the vault's own provider-key handling, a different path

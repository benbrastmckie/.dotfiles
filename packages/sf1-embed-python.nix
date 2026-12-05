# The SF-1 embedder Python environment (Provision the SF-1 dev local memory): deliberately
# torch-free, matching sf1-v2/bin/setup-embed.sh's own stated design, because
# sf1-v2/sapience-mcp/local_index.py:116 spawns the index server directly on this interpreter
# (`[py, "-I", ...]`) rather than importing it into another process.
#
# Independent of packages/sf1-engine-python.nix: this environment never imports engram and
# carries no checkout dependency. It supplies only what the ONNX-based local index needs to run:
# numpy, onnxruntime, tokenizers and huggingface-hub (the last for
# modules/home/services/sf1-local-memory.nix's model-download oneshot).
{ python3 }:
python3.withPackages (ps: [
  ps.numpy
  ps.onnxruntime
  ps.tokenizers
  ps.huggingface-hub
])

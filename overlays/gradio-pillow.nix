# Overlay relaxing gradio's `pillow<13.0` upper bound.
#
# gradio 6.22.0 declares `pillow<13.0,>=8.0` in its wheel metadata, but nixpkgs ships pillow
# 13.0.0, so `pythonRuntimeDepsCheckHook` fails the build. The cap is a conservative upstream
# bound rather than a known incompatibility, so relaxing it is enough to let gradio -- and so
# `voxcpm`, and so `system-path` -- build.
#
# This overlay is deliberately self-contained: it takes no curried package set and references
# nothing outside the fixed point it is applied to. That is what lets the rocmSupport instance
# that supplies `voxcpm` apply it without reintroducing the overlay cycle that
# overlays/voxcpm-rocm.nix documents.
#
# It is applied ONLY to that instance, not to the shared package set. The shared set already
# overrides `python3` in overlays/python-packages.nix, and `python3.override` takes a single
# `packageOverrides` argument -- a second override replaces the first rather than composing
# with it, which would silently drop cvc5, vosk and pymupdf4llm. The shared set has no gradio
# consumer to fix; if one ever appears, fold the override below into python-packages.nix's
# `customPythonPackages` instead of adding this overlay there.
#
# Drop this once nixpkgs' gradio widens the bound.
# deadnix: skip
_final: prev: {
  python3 = prev.python3.override {
    packageOverrides = _pySelf: pySuper: {
      # The `// { inherit (pySuper.gradio) override; }` is load-bearing, not tidying.
      # gradio's own `passthru.sans-reverse-dependencies` calls `gradio.override` on the
      # package set's `gradio` -- that is, on this overridden one -- and the result of
      # `overridePythonAttrs` here has no `override` attribute, so evaluating gradio at all
      # fails with "attribute 'override' missing". Re-attaching the original restores it.
      # That variant is built without the relaxed bound, which is harmless: it sets
      # `doInstallCheck = false`, so pythonRuntimeDepsCheckHook never runs on it.
      # deadnix: skip
      gradio =
        (pySuper.gradio.overridePythonAttrs (old: {
          pythonRelaxDeps = (old.pythonRelaxDeps or [ ]) ++ [ "pillow" ];
        }))
        // {
          inherit (pySuper.gradio) override;
        };
    };
  };
}

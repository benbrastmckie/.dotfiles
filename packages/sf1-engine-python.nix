# The SF-1 engine Python environment (Provision the SF-1 dev local memory): one
# python3.withPackages environment that supplies every *dependency* engram's code needs --
# sentence-transformers and its closure -- while engram's own package code is read live from
# the mutable ~/Projects/Sapience/sf1-engine checkout through a site-packages symlink, so the
# checkout stays the source of the code that runs. No wheel, no uv, and no hand-built venv.
#
# PYTHONPATH cannot do this job. Every consumer that needs engram spawns its python with -I
# (sf1-v2/sapience-mcp/local_index.py, sf1-v2/bin/sf1.ts), and -I implies -E, so PYTHONPATH is
# ignored exactly where engram is needed. What works under -I is a runCommand output holding
# ${python3.sitePackages}/engram (sitePackages already carries its own leading "lib/") as a
# symlink straight into the checkout, carrying the passthru that python3.withPackages needs to
# accept it as a package: `import engram` then succeeds under -I and reports the checkout's own
# live __version__, confirmed with `readlink` to terminate at the checkout.
#
# This one environment serves both engram roles: the REST KO store on 127.0.0.1:8741
# (modules/home/services/sf1-local-memory.nix's `sf1-local-store` unit) and the lab engine
# python the plugin test suite and the picker spawn (packages/sf1-dev.nix's SF1_ENGINE_PY).
#
# The checkout path is a build-time input of the symlink target: moving the checkout needs a
# rebuild, but editing a file inside it needs only a service restart, since the symlink chain
# is followed at import time, not baked into file contents.
{
  runCommand,
  python3,
  checkout ? "/home/benjamin/Projects/Sapience/sf1-engine",
}:
let
  engramLive =
    runCommand "engram-live-5.6.0"
      {
        passthru = {
          pythonModule = python3;
          requiredPythonModules = [ ];
        };
      }
      ''
        mkdir -p "$out/${python3.sitePackages}"
        ln -s "${checkout}/mcp-ko-server/src/engram" "$out/${python3.sitePackages}/engram"
      '';
in
python3.withPackages (ps: [
  ps.sentence-transformers
  engramLive
])

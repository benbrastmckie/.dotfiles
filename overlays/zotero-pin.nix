# Overlay supplying `zotero` from a frozen nixpkgs revision.
#
# The caller (flake.nix) passes the package set of the `nixpkgs-zotero` input, which is locked
# to one revision and is not moved by `nix flake update`.
#
# Zotero is built on a Firefox ESR base. On current nixos-26.05, `firefox-esr-140-unwrapped`
# does not compile: ESR 140's cert-verifier subclasses no longer match the mozilla::pkix
# trust-domain interface in the `nss` that channel now ships, so `CheckRevocation` and
# `NetscapeStepUpMatchesServerAuth` are "marked 'override' but do not override any member
# functions" and NSSCertDBTrustDomain/AppTrustDomain are left abstract. Hydra fails the same
# way, so the derivation is absent from cache.nixos.org (404) and every local build attempts
# a ~1.5 hour source compile that then fails.
#
# The pinned revision holds the SAME zotero version, so this changes nothing a user can see;
# it only sources it from the last revision whose Firefox ESR base builds. Substituting a
# different ESR series is not an alternative: Zotero targets one specific ESR base, and
# pairing it with another breaks it at runtime.
#
# Drop this input and overlay once nixpkgs' firefox-esr-140 compiles against its own nss
# again -- check by building `.#nixosConfigurations.hamsa.pkgs.firefox-esr-140-unwrapped`.
pkgs-zotero: _final: _prev: {
  inherit (pkgs-zotero) zotero;
}

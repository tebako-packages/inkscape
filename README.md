# tebako-packages/inkscape

Feedstock for the **inkscape** tebako toolkit payload — metanorma's
graphics chain (SVG → PDF/PNG) as a dynamic, relocatable limnifs image.

Part of the [tebako-packages](https://github.com/tebako-packages) org;
conventions and the feedstock template live in
[tebako-packages/index](https://github.com/tebako-packages/index)
(`docs/conventions.md`). Phase A per spec 13 §9.

- `Tebakofile` — upstream tarball (sha256-pinned), cmake build,
  `link_mode: dynamic`, `rpath_origin: true`, vcpkg + apt dep provenance,
  platforms.
- `tools/` — `emit_matrix`, `build`, `stage`, `boot_smoke`, `publish`
  (ruby), plus the windows-leg helpers `ci_run` (the closed ucrt64 env)
  and `pacman_install` (GNOME stack provisioning) — thin YAML, logic here.
- `manifests/payload.yaml` — payload manifest template (spec 03), filled
  by `tools/stage`.
- `fixtures/smoke.svg` — boot-smoke export fixture.
- `docs/build-notes.md` — version choice, dep provenance, RPATH design,
  closure layout, proof results, limitations.

## Usage (maintainers)

```console
$ tools/build Tebakofile 1.4.3 x86_64-linux-gnu   # fetch+verify, vcpkg, cmake, closure
$ tools/stage out/x86_64-linux-gnu x86_64-linux-gnu   # limnifs image + manifest
$ tools/boot_smoke out/x86_64-linux-gnu           # --version + SVG→PNG/PDF from the image
$ git tag 1.4.3 && git push --tags                # CI builds legs, publishes the release
```

Releases carry per-triplet `*.tfs` payloads + `payload-*.yaml`
manifests + `SHA256SUMS` + `tpkg-registry.yaml`.

## The SBOM lane (the metanorma#168 feedstock template)

Every leg emits `inkscape-<version>-<triplet>.cdx.json` (CycloneDX 1.6)
into its dist artifact, and the publish job ships it beside the payload
with the same trust treatment as every other served name. tebako#1124's
standing rules bind: components carry **purl + sha256**.

- **The closure (tools/build).** A hashed closure per leg, recorded from
  the leg's pinned inputs: the upstream tarball (recipe sha256), each
  vcpkg port (vcpkg's `installed/status` `Abi` hash for the leg's
  triplet), and each apt/brew/pacman package (the sha256 of its install
  record — the dpkg file list, the Homebrew INSTALL_RECEIPT.json, the
  pacman desc record). It rides the leg's out dir into tools/stage.
- **Generation (per leg, tools/stage).** The pinned CLI's `sbom` verb
  (tebako#1120) in COMPLETE mode: `tebako sbom <image.tfs> --closure
  <closure> --ecosystem generic --triplet <triplet>`. Deterministic: the
  timestamp reads `SOURCE_DATE_EPOCH` pinned at the feedstock commit
  (spec 13 §5a). **Activation is the pin, never a workflow edit**: an
  older tools pin probes out and the step skips LOUDLY.
- **Signing (the offline GPG lane).** The publish job produces a
  detached `.cdx.json.asc` with the SAME CI signing subkey material
  `tebako publish --sign` consumes (`TEBAKO_CI_SIGNING_KEY`, the
  recipe's `signing.keyid`). Declared-signing + absent secret fails
  closed before any upload; skip-if-current like the CLI's own uploads.
  The SBOM joins the SLSA L3 attestation subjects.
- **The registry sidecar.** Each platform entry gains the additive
  `sbom: {artifact, sha256}` pin, re-rendered from the release's OWN
  served digests by `tools/render_sbom_sidecars.rb` at every publish —
  the L3 mirror-by-value rule.
- **The smoke (report-only, never fails).** The publish job runs
  osv-scanner over every staged SBOM — tebako#1124's universal
  acceptance proof. osv-scanner is pinned in Tebakofile's `sbom:` block,
  sha256-verified at fetch and cross-checked against the release's own
  `osv-scanner_SHA256SUMS`.

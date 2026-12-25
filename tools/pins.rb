#!/usr/bin/env ruby
# frozen_string_literal: true

# pins.rb — read Tebakofile's `tools:` block (the repo's toolchain pin
# SSOT) and emit KEY=VALUE lines for $GITHUB_ENV. The workflow carries NO
# version or digest literals — every value flows from the recipe.
#
#   ruby tools/pins.rb <tool-platform> [--env]
#   ruby tools/pins.rb --release-only
#
# <tool-platform> is the tebako release asset platform (macos-arm64,
# linux-gnu-x86_64, windows-ucrt64). --release-only emits just
# TEBAKO_RELEASE/PKG_NAME/PKG_VERSION. Unknown platform / missing
# pin is a named error, never a guess (spec 00 §9).
#
# NEVER emit a bare TEBAKO_VERSION: in the sibling feedstocks tools/build
# uses that name for the RUNTIME release line with an env override, so a
# tools-version export silently clobbers the runtime pin (the 2026-08-27
# metanorma collision: the press resolved runtime release v0.3.1, exit
# 124). The tools version lives inside the computed ASSET names.

require "yaml"

def die(msg)
  warn "pins.rb: #{msg}"
  exit 64
end

root = File.expand_path("..", __dir__)
recipe = YAML.load_file(File.join(root, "Tebakofile"))
tools = recipe.fetch("tools")
release = tools.fetch("release")
version = release.sub(/\Av/, "")
die "Tebakofile tools.sha256 missing" unless tools["sha256"].is_a?(Hash)

pairs = {
  "TEBAKO_RELEASE" => release,
  "PKG_NAME" => recipe.fetch("name"),
  "PKG_VERSION" => recipe.dig("upstream", "version") ||
                   die("Tebakofile upstream.version missing"),
  # Signing (spec 09 §9 — opt-in via the recipe's signing: block; the
  # hello pattern): the tamatebako root's PRIMARY keyid (low 64). The
  # publish step passes it to `tebako publish --sign=`; empty when the
  # recipe declares no signing (unsigned stays first-class, loudly).
  "SIGNING_KEYID" => recipe.dig("signing", "keyid").to_s,
  "PQC_SIGNING_KEYID" => recipe.dig("signing", "pqc_keyid").to_s,
}

unless ARGV.include?("--release-only")
  platform = ARGV[0] or die "usage: pins.rb <tool-platform> [--env] | pins.rb --release-only"
  exe = platform.start_with?("windows") ? ".exe" : ""
  { "tebako" => "TEBAKO", "tebako-shim" => "SHIM", "tfs" => "TFS" }.each do |tool, key|
    sha = tools.dig("sha256", tool, platform) or
      die "Tebakofile: no tools.sha256.#{tool}.#{platform} pin"
    pairs["#{key}_ASSET"] = "#{tool}-#{version}-#{platform}#{exe}"
    pairs["#{key}_SHA256"] = sha
  end
end

# The SBOM smoke tool (recipe sbom.osv_scanner — the publish job's
# report-only osv-scanner parse proof). The upstream release names assets
# by GOOS_GOARCH; the map covers the POSIX tool platforms (the publish
# job runs macos-arm64). Other platforms never consume the smoke — the
# keys stay unemitted there, never a failure. Absent block = the smoke
# skips loudly, never a guess.
if (osv = recipe.dig("sbom", "osv_scanner")) && !ARGV.include?("--release-only")
  platform = ARGV[0]
  goos_arch = {
    "macos-arm64" => "darwin_arm64", "macos-x86_64" => "darwin_amd64",
    "linux-gnu-x86_64" => "linux_amd64", "linux-gnu-arm64" => "linux_arm64",
  }[platform]
  if goos_arch
    pairs["OSV_SCANNER_REPO"] = osv.fetch("repo")
    pairs["OSV_SCANNER_VERSION"] = osv.fetch("version")
    pairs["OSV_SCANNER_ASSET"] = "osv-scanner_#{goos_arch}"
    pairs["OSV_SCANNER_SHA256"] = osv.dig("sha256", platform) or
      die "Tebakofile: no sbom.osv_scanner.sha256.#{platform} pin"
  end
end

if ARGV.include?("--env") || ARGV.include?("--release-only")
  pairs.each { |k, v| puts "#{k}=#{v}" }
else
  pairs.each { |k, v| puts "export #{k}=#{v}" }
end

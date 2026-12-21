{ pkgs }:
let
  # Nixpkgs' Dart 3 cannot compile the validator's pre-null-safety code.
  # Pin Google's prebuilt Dart 2 SDK for each host as a build-only dependency.
  sdk =
    {
      x86_64-linux = {
        platform = "linux-x64";
        sha256 = "0fdff25e6acba3d6094155a7e341634f8de3477e86c2fda4ad47232c1adf704f";
      };
      aarch64-linux = {
        platform = "linux-arm64";
        sha256 = "6913b7c0b3b78bc141d372cd473da21771e57372b1ab45c977ce1550c8ff0b9c";
      };
      aarch64-darwin = {
        platform = "macos-arm64";
        sha256 = "3c6b54b6f44bca38bdc7858ea45734f297951eba5fb10c8fa7b86b4a3f43edb6";
      };
    }
    .${pkgs.stdenv.hostPlatform.system};
  dart = pkgs.dart-bin.overrideAttrs (
    final: _: {
      version = "2.19.6";
      src = pkgs.fetchurl {
        url = "https://storage.googleapis.com/dart-archive/channels/stable/release/${final.version}/sdk/dartsdk-${sdk.platform}-release.zip";
        inherit (sdk) sha256;
      };
    }
  );
  buildDartApplication = pkgs.buildDartApplication.override { inherit dart; };
in
# Dart's native executable embeds its runtime but links dynamically on Linux.
# Copy the Nix closure with it to include the loader and glibc.
buildDartApplication rec {
  pname = "gltf_validator";
  version = "2.0.0-dev.3.10";
  src = pkgs.fetchFromGitHub {
    owner = "KhronosGroup";
    repo = "glTF-Validator";
    tag = version;
    hash = "sha256-cAQorRZYoyJIId+Yza+RQu9OkR9Fu6UhkXlxudDqK3k=";
  };
  pubspecLock = pkgs.lib.importJSON ./pubspec.lock.json;
  # Nixpkgs uses the resolved SDK floor (2.19) for the root language
  # version. Dart pub uses the root pubspec (2.11), before null safety.
  extraPackageConfigSetup = ''
    jq '(.packages[] | select(.name == "gltf")).languageVersion = "2.11"' "$out" > config.json
    mv config.json "$out"
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    "$out/bin/gltf_validator" -o ${../rdm4lib/rdm/gltf/triangle.gltf} > report.json
    jq -e --arg version "$version" '.validatorVersion == $version and .issues.numErrors == 0' report.json
    runHook postInstallCheck
  '';
}

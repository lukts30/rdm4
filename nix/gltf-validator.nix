{
  pkgs,
  windows ? false,
}:
let
  # Nixpkgs' Dart 3 cannot compile the validator's pre-null-safety code.
  # Pin Google's prebuilt Dart 2 SDK for each host as a build-only dependency.
  sdk =
    if windows then
      {
        platform = "windows-x64";
        sha256 = "45ce92693c6621664d13591f2c08a5acbc89622eed400e23b3ae2966acbde348";
      }
    else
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
      # Nixpkgs checks bin/dart directly. Exercise dart.exe via Wine below.
      doInstallCheck = !windows;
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
buildDartApplication (
  rec {
    pname = "gltf_validator" + pkgs.lib.optionalString windows "-windows";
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
      cp ${../rdm4lib/rdm/gltf/triangle.gltf} "test triangle.gltf"
      ${
        if windows then "wine $out/bin/gltf_validator.exe" else "$out/bin/gltf_validator"
      } -ar "test triangle.gltf"
      jq -e --arg version "$version" '.validatorVersion == $version and .issues.numErrors == 0' "test triangle.gltf.report.json"
      runHook postInstallCheck
    '';
  }
  // pkgs.lib.optionalAttrs windows {
    # Wine 11.0 minimal crashes in Dart's gen_snapshot.exe.
    nativeBuildInputs = [ pkgs.wineWow64Packages.staging ];
    dartEntryPoints."bin/gltf_validator.exe" = "bin/gltf_validator.dart";
    dartCompileCommand = "wine ${dart}/bin/dart.exe compile";
    preBuild = ''
      export HOME="$TMPDIR" CI=true
      export WINEPREFIX="$TMPDIR/wine" WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml="
      # Wine exposes the Nix store through its Z: drive.
      jq '(.packages[].rootUri | select(startswith("file:///"))) |= sub("^file:///"; "file:///Z:/")' \
        .dart_tool/package_config.json > config.json
      mv config.json .dart_tool/package_config.json
    '';
  }
)

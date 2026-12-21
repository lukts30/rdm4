use std::{fs, process::Command};

#[test]
fn output_collisions_report_the_path_and_respect_force() {
    let gltf = "rdm4lib/rdm/gltf/stormtrooper_with_tangent.gltf";
    let mesh = "rdm4lib/rdm/basalt_crusher_others_lod0.rdm";
    let format = "P4h_N4b_G4b_B4b_T2h_I4b";
    for (name, args) in [
        ("out.rdm", &["-i", gltf, "-g", format][..]),
        (
            "anim_0.rdm",
            &["-i", gltf, "-g", format, "-s", "-a", "--no_transform"][..],
        ),
        ("out.glb", &["-i", mesh, "-e", "glb"][..]),
        ("out.gltf", &["-i", mesh, "-e", "gltf"][..]),
        ("buffer0.bin", &["-i", mesh, "-e", "gltfmin"][..]),
    ] {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join(name);
        fs::write(&path, b"existing").unwrap();
        let mut command = Command::new(env!("CARGO_BIN_EXE_rdm4-bin"));
        command.args(args).arg("-o").arg(dir.path());
        let output = command.output().unwrap();
        let error = String::from_utf8_lossy(&output.stderr);
        assert_eq!(output.status.code(), Some(1), "{error}");
        assert!(
            error.contains(&format!("rdm: {}:", path.display())),
            "{error}"
        );
        assert!(!error.contains("panicked"));
        assert_eq!(fs::read(&path).unwrap(), b"existing");
        assert!(command.arg("--force").output().unwrap().status.success());
        let written = fs::read(path).unwrap();
        assert_ne!(written, b"existing");
        if name.ends_with(".rdm") {
            assert!(written.starts_with(b"RDM"));
        }
    }
}

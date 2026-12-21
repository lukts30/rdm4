use std::{fs, process::Command};

#[test]
fn skin_import_reports_duplicate_names_and_discarded_influences() {
    let dir = tempfile::tempdir().unwrap();
    let input = dir.path().join("skin.gltf");
    let output = dir.path().join("out.rdm");
    let source = fs::read_to_string("rdm4lib/rdm/gltf/stormtrooper_with_tangent.gltf").unwrap();
    let mut command = Command::new(env!("CARGO_BIN_EXE_rdm4-bin"));
    command
        .env("RUST_LOG", "warn")
        .args([
            "-s",
            "--no_transform",
            "-g",
            "P4h_N4b_G4b_B4b_T2h_I4b_W4b",
            "-i",
        ])
        .arg(&input)
        .arg("-o")
        .arg(&output);

    let duplicate = source.replace("mixamorig:HeadTop_End_01", "mixamorig:Head_00");
    fs::write(&input, &duplicate).unwrap();
    let result = command.output().unwrap();
    let error = String::from_utf8_lossy(&result.stderr);
    assert_eq!(result.status.code(), Some(1), "{error}");
    assert!(
        error.contains("UnstableIndex") && !error.contains("panicked"),
        "{error}"
    );
    assert!(!output.exists());

    command.args(["-u", "UnstableIndex"]);
    let result = command.output().unwrap();
    assert!(
        result.status.success(),
        "{}",
        String::from_utf8_lossy(&result.stderr)
    );
    let expected = fs::read(&output).unwrap();
    let extra = duplicate.replace(
        r#""WEIGHTS_0" : 5"#,
        r#""WEIGHTS_0" : 5, "JOINTS_1" : 4, "WEIGHTS_1" : 5"#,
    );
    fs::write(&input, extra).unwrap();
    let result = command.arg("--force").output().unwrap();
    let error = String::from_utf8_lossy(&result.stderr);
    assert!(result.status.success(), "{error}");
    assert!(error.contains("WEIGHTS_1"), "{error}");
    assert_eq!(fs::read(output).unwrap(), expected);
}

//! VIctory 9060 XT: the launcher no longer replaces itself from the upstream Bogdy
//! releases, so the self-update machinery is gone. All that remains is sweeping up
//! the `.old` file a Bogdy-era self-update may have left beside this program.

use std::path::{Path, PathBuf};

/// Where a self-replaced program waited to be deleted.
pub fn old_of(program: &Path) -> PathBuf {
    program.with_extension("old")
}

/// Deletes the program the last Bogdy-era update replaced (it may still be closing),
/// in a thread of its own.
pub fn clean() {
    let Ok(program) = std::env::current_exe() else { return };
    let old = old_of(&program);
    if old.is_file() {
        std::thread::spawn(move || {
            for _ in 0..20 {
                if std::fs::remove_file(&old).is_ok() {
                    return;
                }
                std::thread::sleep(std::time::Duration::from_millis(500));
            }
        });
    }
}

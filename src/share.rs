//! The Rust side of `FiliShareSheet` (`docs/host-contract.md`): runs `fili-share`. `protocols` and `peers` block while it
//! answers, so a host calls them from a thread and queues the signal back to Qt.
use std::os::unix::fs::DirBuilderExt;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

fn bin() -> Option<PathBuf> {
    let on_path = std::env::var_os("PATH").and_then(|p| {
        std::env::split_paths(&p)
            .map(|d| d.join("fili-share"))
            .find(|f| f.is_file())
    });
    on_path.or_else(|| {
        Some(PathBuf::from(std::env::var_os("HOME")?).join(".local/bin/fili-share"))
            .filter(|f| f.is_file())
    })
}

/// `fili-share` is installed: without it an application offers no "Share…"
pub fn available() -> bool {
    bin().is_some()
}

/// Output of `fili-share ARGS` (JSON); an empty list when it is missing or fails
fn run(args: &[&str]) -> String {
    let Some(bin) = bin() else {
        return "[]".to_string();
    };
    match Command::new(bin)
        .args(args)
        .stdin(Stdio::null())
        .stderr(Stdio::null())
        .output()
    {
        Ok(o) if o.status.success() && !o.stdout.is_empty() => {
            String::from_utf8_lossy(&o.stdout).trim().to_string()
        }
        _ => "[]".to_string(),
    }
}

/// The destinations, for `shareProtocolsReady`
pub fn protocols() -> String {
    run(&["protocols", "--apps"])
}

/// What to choose from in one destination, for `sharePeersReady`
pub fn peers(proto: &str) -> String {
    run(&["peers", proto])
}

fn send_args(proto: &str, id: &str, name: &str, paths: &str) -> Vec<String> {
    let mut args: Vec<String> = ["send-files", proto, id, name].map(str::to_string).to_vec();
    args.extend(paths.lines().filter(|l| !l.is_empty()).map(str::to_string));
    args
}

/// `shareSend`: detached, `fili-share` notifies the end itself. `paths` joined by "\n"
pub fn send(proto: &str, id: &str, name: &str, paths: &str) {
    let Some(bin) = bin() else { return };
    let child = Command::new(bin)
        .args(send_args(proto, id, name, paths))
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn();
    if let Ok(mut child) = child {
        std::thread::spawn(move || child.wait());
    }
}

/// How long the file made for a share is kept: a draft may read it long after the sheet closed
const KEPT: Duration = Duration::from_hours(168);

/// A file name out of a title: no separator, no control character, not hidden, 80 characters at most
fn file_name(title: &str) -> String {
    let clean: String = title
        .chars()
        .map(|c| {
            if c == '/' || c == '\\' || c.is_control() {
                ' '
            } else {
                c
            }
        })
        .take(80)
        .collect();
    let clean = clean.trim().trim_start_matches('.').trim();
    if clean.is_empty() {
        "shared".to_string()
    } else {
        clean.to_string()
    }
}

fn draft_in(dir: &Path, title: &str, extension: &str, content: &str) -> std::io::Result<PathBuf> {
    let now = SystemTime::now();
    for old in std::fs::read_dir(dir).into_iter().flatten().flatten() {
        let age = old
            .metadata()
            .and_then(|m| m.modified())
            .ok()
            .and_then(|t| now.duration_since(t).ok());
        if age.is_some_and(|a| a > KEPT) {
            let _ = std::fs::remove_dir_all(old.path());
        }
    }
    // A folder of its own, so that the file keeps its plain name and an earlier draft keeps its content
    let folder = dir.join(
        now.duration_since(UNIX_EPOCH)
            .unwrap_or_default()
            .as_nanos()
            .to_string(),
    );
    std::fs::DirBuilder::new()
        .recursive(true)
        .mode(0o700)
        .create(&folder)?;
    let file = folder.join(format!("{}.{extension}", file_name(title)));
    std::fs::write(&file, content)?;
    Ok(file)
}

/// Writes what is not a file yet (an event, a contact) so that it can be shared: the path, in a private folder of the cache
pub fn draft(app: &str, title: &str, extension: &str, content: &str) -> std::io::Result<PathBuf> {
    let cache = std::env::var_os("XDG_CACHE_HOME")
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
        .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".cache")))
        .ok_or(std::io::ErrorKind::NotFound)?;
    draft_in(
        &cache.join("filigrane/share").join(app),
        title,
        extension,
        content,
    )
}

#[cfg(test)]
mod tests {
    #[test]
    fn a_draft_keeps_its_name_and_its_content() {
        let dir = std::env::temp_dir().join(format!("fili-ui-share-{}", std::process::id()));
        let a = super::draft_in(&dir, "../Lunch / Zoé\n", "ics", "one").unwrap();
        let b = super::draft_in(&dir, "", "ics", "two").unwrap();
        assert_eq!(a.file_name().unwrap(), "Lunch   Zoé.ics");
        assert_eq!(b.file_name().unwrap(), "shared.ics");
        assert_eq!(std::fs::read_to_string(&a).unwrap(), "one");
        let _ = std::fs::remove_dir_all(dir);
    }

    #[test]
    fn one_argument_per_file() {
        assert_eq!(
            super::send_args("mail", "-", "Mail", "/a b\n\n/c\n"),
            ["send-files", "mail", "-", "Mail", "/a b", "/c"]
        );
    }
}

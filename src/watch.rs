//! Following a folder by inotify, without ever failing silently.
//!
//! The kernel allows a limited number of inotify instances per user (`fs.inotify.max_user_instances`, 128 by default) and
//! of watches (`fs.inotify.max_user_watches`). When the limit is reached a watcher cannot be created, and an application
//! that just gives up misses every later change (the theme, its settings) without a word. [`watch_dir`] reports the
//! failure with its cause, to be written in the application's journal.

use std::ffi::CString;
use std::io;
use std::os::unix::ffi::OsStrExt;
use std::path::Path;

/// The sentence for a failed `inotify_init1` or `inotify_add_watch`: what failed, the cause, and the setting to raise.
pub fn failure_message(dir: &Path, step: &str, error: &io::Error) -> String {
    let hint = match error.raw_os_error() {
        Some(libc::EMFILE) if step == "inotify_init1" => {
            " (too many inotify instances for this user: raise fs.inotify.max_user_instances)"
        }
        Some(libc::ENOSPC) => " (too many inotify watches: raise fs.inotify.max_user_watches)",
        Some(libc::ENOENT) => " (the folder does not exist)",
        _ => "",
    };
    format!("cannot follow {} ({step}: {error}){hint}; changes will be missed until the application restarts", dir.display())
}

/// Creates the watch on `dir`; the error text is [`failure_message`].
fn open(dir: &Path, mask: u32) -> Result<i32, String> {
    let path = CString::new(dir.as_os_str().as_bytes()).map_err(|_| format!("cannot follow {}: invalid path", dir.display()))?;
    // SAFETY: plain system calls on a valid C string
    unsafe {
        let fd = libc::inotify_init1(libc::IN_CLOEXEC);
        if fd < 0 {
            return Err(failure_message(dir, "inotify_init1", &io::Error::last_os_error()));
        }
        if libc::inotify_add_watch(fd, path.as_ptr(), mask) < 0 {
            let error = io::Error::last_os_error();
            libc::close(fd);
            return Err(failure_message(dir, "inotify_add_watch", &error));
        }
        Ok(fd)
    }
}

/// Follows `dir` (files written, moved in or created) on a thread blocked on the kernel, so nothing wakes up while nothing
/// changes. `on_change` runs after each batch of events; returning `false` stops the thread. When the watcher cannot be
/// created, `on_failure` gets the reason (log it as an error) and the thread ends.
pub fn watch_dir(
    dir: &Path,
    on_change: impl Fn() -> bool + Send + 'static,
    on_failure: impl FnOnce(String) + Send + 'static,
) {
    let dir = dir.to_path_buf();
    std::thread::spawn(move || {
        let mask = libc::IN_CLOSE_WRITE | libc::IN_MOVED_TO | libc::IN_CREATE;
        let fd = match open(&dir, mask) {
            Ok(fd) => fd,
            Err(why) => return on_failure(why),
        };
        let mut buf = [0u8; 4096];
        // SAFETY: `buf` is valid for its length
        while unsafe { libc::read(fd, buf.as_mut_ptr().cast(), buf.len()) } > 0 {
            if !on_change() {
                break;
            }
        }
        // SAFETY: `fd` is ours
        unsafe { libc::close(fd) };
    });
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::mpsc;
    use std::time::Duration;

    #[test]
    fn the_message_names_the_limit_to_raise() {
        let dir = Path::new("/x");
        let m = failure_message(dir, "inotify_init1", &io::Error::from_raw_os_error(libc::EMFILE));
        assert!(m.contains("fs.inotify.max_user_instances") && m.contains("/x"), "{m}");
        let m = failure_message(dir, "inotify_add_watch", &io::Error::from_raw_os_error(libc::ENOSPC));
        assert!(m.contains("fs.inotify.max_user_watches"), "{m}");
        // EMFILE from add_watch is not the instance limit
        let m = failure_message(dir, "inotify_add_watch", &io::Error::from_raw_os_error(libc::EMFILE));
        assert!(!m.contains("max_user_instances"), "{m}");
    }

    #[test]
    fn a_missing_folder_is_reported() {
        let (tx, rx) = mpsc::channel();
        watch_dir(Path::new("/nonexistent/fili-watch"), || true, move |why| tx.send(why).unwrap());
        let why = rx.recv_timeout(Duration::from_secs(5)).expect("a failure is reported");
        assert!(why.contains("does not exist"), "{why}");
    }

    #[test]
    fn a_change_in_the_folder_is_seen() {
        let dir = std::env::temp_dir().join(format!("fili-watch-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let (tx, rx) = mpsc::channel();
        watch_dir(&dir, move || tx.send(()).is_ok(), |why| panic!("{why}"));
        std::thread::sleep(Duration::from_millis(200));
        std::fs::write(dir.join("a.toml"), "x").unwrap();
        rx.recv_timeout(Duration::from_secs(5)).expect("the change is seen");
        std::fs::remove_dir_all(&dir).ok();
    }
}

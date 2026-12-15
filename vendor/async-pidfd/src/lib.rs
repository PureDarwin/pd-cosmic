use std::io;
use std::os::unix::io::{AsRawFd, RawFd};

#[derive(Debug)]
pub struct AsyncPidFd(RawFd);

#[derive(Debug, Clone, Copy)]
pub struct ExitInfo;

impl AsyncPidFd {
    pub fn from_pid(_pid: i32) -> io::Result<Self> {
        Err(io::Error::new(io::ErrorKind::Unsupported, "pidfd unsupported on darwin"))
    }
    pub async fn wait(&self) -> io::Result<ExitInfo> {
        Err(io::Error::new(io::ErrorKind::Unsupported, "pidfd unsupported on darwin"))
    }
    pub fn pid(&self) -> i32 { -1 }
}

impl AsRawFd for AsyncPidFd {
    fn as_raw_fd(&self) -> RawFd { self.0 }
}

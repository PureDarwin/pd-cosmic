#![allow(non_camel_case_types, unused_variables)]
use std::os::raw::{c_char, c_int, c_ulong};

pub unsafe extern "C" fn gettext(s: *const c_char) -> *mut c_char { s as *mut c_char }
pub unsafe extern "C" fn dgettext(_d: *const c_char, s: *const c_char) -> *mut c_char { s as *mut c_char }
pub unsafe extern "C" fn dcgettext(_d: *const c_char, s: *const c_char, _c: c_int) -> *mut c_char { s as *mut c_char }
pub unsafe extern "C" fn ngettext(s1: *const c_char, s2: *const c_char, n: c_ulong) -> *mut c_char { (if n == 1 { s1 } else { s2 }) as *mut c_char }
pub unsafe extern "C" fn dngettext(_d: *const c_char, s1: *const c_char, s2: *const c_char, n: c_ulong) -> *mut c_char { (if n == 1 { s1 } else { s2 }) as *mut c_char }
pub unsafe extern "C" fn dcngettext(_d: *const c_char, s1: *const c_char, s2: *const c_char, n: c_ulong, _c: c_int) -> *mut c_char { (if n == 1 { s1 } else { s2 }) as *mut c_char }
pub unsafe extern "C" fn bindtextdomain(_d: *const c_char, dir: *const c_char) -> *mut c_char { dir as *mut c_char }
pub unsafe extern "C" fn textdomain(d: *const c_char) -> *mut c_char { d as *mut c_char }
pub unsafe extern "C" fn bind_textdomain_codeset(_d: *const c_char, cs: *const c_char) -> *mut c_char { cs as *mut c_char }
pub unsafe extern "C" fn setlocale(_cat: c_int, loc: *const c_char) -> *mut c_char { loc as *mut c_char }

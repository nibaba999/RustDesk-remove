// Jakarta "super screen" on macOS: a virtual display shaped like the
// controlling phone, made with the CGVirtualDisplay API (macOS 11+; the
// technique Snug, DeskPad, BetterDisplay and Chromium's tests use).
//
// The phone asks for it with the stock "toggle virtual display" message, then
// sets its size with "change resolution". The display lives in this process
// and goes away when the last remote connection closes (or the process exits).

use cocoa::foundation::NSString;
use core_graphics::geometry::CGSize;
use hbb_common::{bail, lazy_static, log, ResultType};
use objc::runtime::{Class, Object, BOOL, NO, YES};
use objc::{msg_send, sel, sel_impl};
use std::ffi::{c_void, CString};
use std::sync::Mutex;

type Id = *mut Object;
const NIL: Id = std::ptr::null_mut();

/// Default size before the phone sends its own.
const DEFAULT_W: u32 = 1776;
const DEFAULT_H: u32 = 800;
const MAX_PIXELS: u32 = 3840;

struct Vd {
    obj: usize, // CGVirtualDisplay*, retained
    display_id: u32,
}

lazy_static::lazy_static! {
    static ref VDS: Mutex<Vec<Vd>> = Mutex::new(Vec::new());
    static ref QUEUE: usize = unsafe {
        let label = CString::new("jakarta.virtual-display").unwrap();
        dispatch_queue_create(label.as_ptr(), std::ptr::null()) as usize
    };
}

static SERIAL: std::sync::atomic::AtomicU32 = std::sync::atomic::AtomicU32::new(0);

type CGDisplayConfigRef = *mut c_void;

extern "C" {
    fn dispatch_queue_create(label: *const std::os::raw::c_char, attr: *const c_void)
        -> *mut c_void;
    fn CGBeginDisplayConfiguration(config: *mut CGDisplayConfigRef) -> i32;
    fn CGConfigureDisplayOrigin(config: CGDisplayConfigRef, display: u32, x: i32, y: i32)
        -> i32;
    fn CGCompleteDisplayConfiguration(config: CGDisplayConfigRef, option: u32) -> i32;
    fn CGCancelDisplayConfiguration(config: CGDisplayConfigRef) -> i32;
    fn CGMainDisplayID() -> u32;
}

fn class(name: &str) -> Option<&'static Class> {
    Class::get(name)
}

pub fn is_supported() -> bool {
    class("CGVirtualDisplay").is_some()
        && class("CGVirtualDisplayDescriptor").is_some()
        && class("CGVirtualDisplaySettings").is_some()
        && class("CGVirtualDisplayMode").is_some()
}

unsafe fn settings(w: u32, h: u32) -> ResultType<Id> {
    let (Some(mode_cls), Some(set_cls), Some(arr_cls)) = (
        class("CGVirtualDisplayMode"),
        class("CGVirtualDisplaySettings"),
        class("NSArray"),
    ) else {
        bail!("CGVirtualDisplay is not available");
    };
    let mode: Id = msg_send![mode_cls, alloc];
    let mode: Id = msg_send![mode, initWithWidth: w as usize height: h as usize refreshRate: 60.0f64];
    if mode == NIL {
        bail!("CGVirtualDisplayMode init failed");
    }
    let modes: Id = msg_send![arr_cls, arrayWithObject: mode];
    let _: () = msg_send![mode, release];
    let s: Id = msg_send![set_cls, new];
    // 1x: what the phone gets is exactly the desktop it sees, text sized for it.
    let _: () = msg_send![s, setHiDPI: NO];
    let _: () = msg_send![s, setModes: modes];
    Ok(s)
}

unsafe fn apply(obj: Id, w: u32, h: u32) -> ResultType<()> {
    let s = settings(w, h)?;
    let ok: BOOL = msg_send![obj, applySettings: s];
    let _: () = msg_send![s, release];
    if ok != YES {
        bail!("applySettings {}x{} failed", w, h);
    }
    Ok(())
}

/// Makes [display] the main display (menu bar, Dock and new windows go
/// there) and puts the old main display to its right.
unsafe fn make_main(display: u32, width: u32) {
    let old = CGMainDisplayID();
    if old == display {
        return;
    }
    let mut cfg: CGDisplayConfigRef = std::ptr::null_mut();
    if CGBeginDisplayConfiguration(&mut cfg) != 0 {
        return;
    }
    let a = CGConfigureDisplayOrigin(cfg, display, 0, 0);
    let b = CGConfigureDisplayOrigin(cfg, old, width as i32, 0);
    if a != 0 || b != 0 {
        CGCancelDisplayConfiguration(cfg);
        return;
    }
    // kCGConfigureForSession: undone when the display goes away / at logout.
    let r = CGCompleteDisplayConfiguration(cfg, 1);
    if r != 0 {
        log::warn!("Jakarta VD: make main failed: {}", r);
    }
}

/// Creates one phone screen (only one at a time). Returns its display id.
pub fn create() -> ResultType<u32> {
    if let Some(v) = VDS.lock().unwrap().first() {
        return Ok(v.display_id);
    }
    if !is_supported() {
        bail!("This macOS has no CGVirtualDisplay");
    }
    let id = unsafe {
        objc::rc::autoreleasepool(|| -> ResultType<u32> {
            let desc_cls = class("CGVirtualDisplayDescriptor").unwrap();
            let vd_cls = class("CGVirtualDisplay").unwrap();
            let desc: Id = msg_send![desc_cls, new];
            let name = NSString::alloc(cocoa::base::nil)
                .init_str("Jakarta 手机屏");
            let _: () = msg_send![desc, setName: name];
            let _: () = msg_send![name, release];
            let _: () = msg_send![desc, setMaxPixelsWide: MAX_PIXELS];
            let _: () = msg_send![desc, setMaxPixelsHigh: MAX_PIXELS];
            // ~110 dpi, a typical laptop panel.
            let _: () = msg_send![desc, setSizeInMillimeters: CGSize::new(
                DEFAULT_W as f64 * 25.4 / 110.0,
                DEFAULT_H as f64 * 25.4 / 110.0
            )];
            let _: () = msg_send![desc, setVendorID: 0x4A4Bu32];
            let _: () = msg_send![desc, setProductID: 0x5350u32];
            let serial = 0x100 + SERIAL.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
            let _: () = msg_send![desc, setSerialNum: serial];
            let _: () = msg_send![desc, setQueue: *QUEUE as Id];
            let vd: Id = msg_send![vd_cls, alloc];
            let vd: Id = msg_send![vd, initWithDescriptor: desc];
            let _: () = msg_send![desc, release];
            if vd == NIL {
                bail!("CGVirtualDisplay init failed");
            }
            if let Err(e) = apply(vd, DEFAULT_W, DEFAULT_H) {
                let _: () = msg_send![vd, release];
                return Err(e);
            }
            let did: u32 = msg_send![vd, displayID];
            VDS.lock().unwrap().push(Vd {
                obj: vd as usize,
                display_id: did,
            });
            Ok(did)
        })
    }?;
    // Wait for it to come online, then make it the main screen.
    for _ in 0..40 {
        if is_online(id) {
            break;
        }
        std::thread::sleep(std::time::Duration::from_millis(100));
    }
    std::thread::sleep(std::time::Duration::from_millis(300));
    unsafe { make_main(id, DEFAULT_W) };
    log::info!("Jakarta VD: created display {}", id);
    Ok(id)
}

fn is_online(id: u32) -> bool {
    let mut ids = [0u32; 32];
    let mut n: u32 = 0;
    extern "C" {
        fn CGGetOnlineDisplayList(max: u32, displays: *mut u32, count: *mut u32) -> i32;
    }
    unsafe {
        if CGGetOnlineDisplayList(32, ids.as_mut_ptr(), &mut n) != 0 {
            return false;
        }
    }
    ids[..n as usize].contains(&id)
}

/// `name` is RustDesk's display name on macOS: the CGDirectDisplayID.
/// Returns None when it is not ours.
pub fn change_resolution_if_virtual(name: &str, w: u32, h: u32) -> Option<bool> {
    let id: u32 = name.parse().ok()?;
    let lock = VDS.lock().unwrap();
    let v = lock.iter().find(|v| v.display_id == id)?;
    let (w, h) = (w.clamp(320, MAX_PIXELS), h.clamp(320, MAX_PIXELS));
    let r = unsafe { objc::rc::autoreleasepool(|| apply(v.obj as Id, w, h)) };
    match r {
        Ok(()) => {
            log::info!("Jakarta VD: display {} now {}x{}", id, w, h);
            Some(true)
        }
        Err(e) => {
            log::error!("Jakarta VD: resize to {}x{} failed: {}", w, h, e);
            Some(false)
        }
    }
}

pub fn remove_all() {
    let list: Vec<Vd> = VDS.lock().unwrap().drain(..).collect();
    for v in list {
        unsafe {
            let obj = v.obj as Id;
            let _: () = msg_send![obj, release];
        }
        log::info!("Jakarta VD: removed display {}", v.display_id);
    }
}

pub fn count() -> usize {
    VDS.lock().unwrap().len()
}

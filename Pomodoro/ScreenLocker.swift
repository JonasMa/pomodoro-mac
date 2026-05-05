import Foundation

enum ScreenLocker {
    static func lockScreen() {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/login.framework/login", RTLD_NOW) else {
            FileHandle.standardError.write(Data("ScreenLocker: dlopen login.framework failed\n".utf8))
            return
        }
        defer { dlclose(handle) }
        guard let sym = dlsym(handle, "SACLockScreenImmediate") else {
            FileHandle.standardError.write(Data("ScreenLocker: dlsym SACLockScreenImmediate failed\n".utf8))
            return
        }
        let fn = unsafeBitCast(sym, to: (@convention(c) () -> Int32).self)
        _ = fn()
    }
}

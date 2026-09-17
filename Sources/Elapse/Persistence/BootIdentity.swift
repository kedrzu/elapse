import Foundation

/// Identifies the current boot.
///
/// `kern.bootsessionuuid` rather than `kern.boottime`: boot time is derived from
/// the wall clock and shifts whenever NTP corrects it, which would make a
/// restored session look like it came from a different boot.
enum BootIdentity {
    static var current: String {
        var size = 0
        guard sysctlbyname("kern.bootsessionuuid", nil, &size, nil, 0) == 0, size > 0 else {
            return ""
        }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctlbyname("kern.bootsessionuuid", &buffer, &size, nil, 0) == 0 else {
            return ""
        }
        return String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
    }
}

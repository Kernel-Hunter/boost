import Darwin
import Foundation

/// What a thread that does not answer is doing: the functions it is in, the
/// innermost first, in the form of a crash report. No values and no text.
enum StuckThread {
    private static let most = 14

    static func places(of thread: thread_act_t) -> [String] {
        // Made before the thread is stopped. It may hold the lock that making
        // room for anything needs, and then nobody would ever go on.
        let found = UnsafeMutablePointer<UInt>.allocate(capacity: most)
        let frame = UnsafeMutablePointer<UInt>.allocate(capacity: 2)
        defer { found.deallocate(); frame.deallocate() }
        guard thread != thread_act_t(MACH_PORT_NULL), thread_suspend(thread) == KERN_SUCCESS else { return [] }
        let count = walk(thread, into: found, frame)
        thread_resume(thread)
        return (0..<count).compactMap { name(found[$0]) }
    }

    /// Runs while the thread stands still, so nothing here may allocate or lock.
    private static func walk(_ thread: thread_act_t, into found: UnsafeMutablePointer<UInt>, _ frame: UnsafeMutablePointer<UInt>) -> Int {
        #if arch(arm64)
        var state = arm_thread_state64_t()
        var size = mach_msg_type_number_t(MemoryLayout<arm_thread_state64_t>.size / MemoryLayout<natural_t>.size)
        let flavor = thread_state_flavor_t(ARM_THREAD_STATE64)
        #else
        var state = x86_thread_state64_t()
        var size = mach_msg_type_number_t(MemoryLayout<x86_thread_state64_t>.size / MemoryLayout<natural_t>.size)
        let flavor = thread_state_flavor_t(x86_THREAD_STATE64)
        #endif
        let read = withUnsafeMutablePointer(to: &state) { whole in
            whole.withMemoryRebound(to: natural_t.self, capacity: Int(size)) { thread_get_state(thread, flavor, $0, &size) }
        }
        guard read == KERN_SUCCESS else { return 0 }
        #if arch(arm64)
        found[0] = address(UInt(state.__pc))
        var at = address(UInt(state.__fp))
        #else
        found[0] = UInt(state.__rip)
        var at = UInt(state.__rbp)
        #endif
        var count = 1
        while count < most, at != 0, at % 8 == 0 {
            // Asks the kernel to copy it, which fails where reading would crash.
            var copied: vm_size_t = 0
            guard vm_read_overwrite(mach_task_self_, vm_address_t(at), 16, vm_address_t(UInt(bitPattern: frame)), &copied) == KERN_SUCCESS,
                  copied == 16, frame[1] != 0 else { break }
            // One back, to be inside the call and not after it.
            found[count] = address(frame[1]) - 1
            count += 1
            let next = address(frame[0])
            // The stack only goes up. Anything else is broken, or a circle.
            guard next > at else { break }
            at = next
        }
        return count
    }

    /// Without the signature that arm64e keeps in the upper bits.
    private static func address(_ raw: UInt) -> UInt { raw & 0x0000_7FFF_FFFF_FFFF }

    private static func name(_ address: UInt) -> String? {
        var info = Dl_info()
        guard dladdr(UnsafeRawPointer(bitPattern: address), &info) != 0, let file = info.dli_fname else { return nil }
        let image = (String(cString: file) as NSString).lastPathComponent
        let place = info.dli_sname.map { String(cString: $0) } ?? "+\(address - UInt(bitPattern: info.dli_fbase))"
        return "\(image)  \(place)"
    }
}

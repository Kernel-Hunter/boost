import Darwin
import Foundation

/// What a thread that does not answer is doing: the functions it is in, the
/// innermost first, in the form of a crash report. No values and no text.
enum StuckThread {
    private static let most = 14

    #if arch(arm64)
    private typealias State = arm_thread_state64_t
    private static let flavor = thread_state_flavor_t(ARM_THREAD_STATE64)
    #else
    private typealias State = x86_thread_state64_t
    private static let flavor = thread_state_flavor_t(x86_THREAD_STATE64)
    #endif

    static func places(of thread: thread_act_t) -> [String] {
        // All made before the thread is stopped. It may hold the lock that making
        // room for anything needs, and then nobody would ever go on.
        let found = UnsafeMutablePointer<UInt>.allocate(capacity: most)
        let pair = UnsafeMutablePointer<UInt>.allocate(capacity: 2)
        let state = UnsafeMutablePointer<State>.allocate(capacity: 1)
        defer { found.deallocate(); pair.deallocate(); state.deallocate() }
        state.initialize(to: State())
        let words = MemoryLayout<State>.size / MemoryLayout<natural_t>.size
        let raw = UnsafeMutableRawPointer(state).assumingMemoryBound(to: natural_t.self)
        let flavor = flavor, most = most
        var caller: UInt = 0
        guard thread != thread_act_t(MACH_PORT_NULL), thread_suspend(thread) == KERN_SUCCESS else { return [] }
        let count = walk(thread, flavor, state, raw, words, most, into: found, pair, &caller)
        thread_resume(thread)
        var names = (0..<count).compactMap { name(found[$0]) }
        // A call into the system has no frame, so the walk skips who made it.
        if names.first?.hasPrefix("libsystem_kernel.dylib ") == true, let at = call(before: caller), let who = name(at), !names.contains(who) {
            names.insert(who, at: 1)
        }
        return Array(names.prefix(most))
    }

    /// Runs while the thread stands still, so nothing here may allocate or lock.
    private static func walk(_ thread: thread_act_t, _ flavor: thread_state_flavor_t, _ state: UnsafeMutablePointer<State>,
                             _ raw: UnsafeMutablePointer<natural_t>, _ words: Int, _ most: Int,
                             into found: UnsafeMutablePointer<UInt>, _ pair: UnsafeMutablePointer<UInt>, _ caller: inout UInt) -> Int {
        var size = mach_msg_type_number_t(truncatingIfNeeded: words)
        guard thread_get_state(thread, flavor, raw, &size) == KERN_SUCCESS else { return 0 }
        #if arch(arm64)
        found[0] = address(UInt(state.pointee.__pc))
        var at = address(UInt(state.pointee.__fp))
        caller = UInt(state.pointee.__lr)
        #else
        found[0] = UInt(state.pointee.__rip)
        var at = UInt(state.pointee.__rbp)
        if copy(UInt(state.pointee.__rsp), into: pair) { caller = pair[0] }
        #endif
        var count = 1
        while count < most, at != 0, at % 8 == 0, copy(at, into: pair), let back = call(before: pair[1]) {
            found[count] = back
            count += 1
            let next = address(pair[0])
            // The stack only goes up. Anything else is broken, or a circle.
            guard next > at else { break }
            at = next
        }
        return count
    }

    /// Asks the kernel to copy two words, which fails where reading would crash.
    private static func copy(_ from: UInt, into pair: UnsafeMutablePointer<UInt>) -> Bool {
        var copied: vm_size_t = 0
        return vm_read_overwrite(mach_task_self_, vm_address_t(from), 16, vm_address_t(UInt(bitPattern: pair)), &copied) == KERN_SUCCESS && copied == 16
    }

    /// Without the signature that arm64e keeps in the upper bits.
    private static func address(_ raw: UInt) -> UInt { raw & 0x0000_7FFF_FFFF_FFFF }

    /// One back from where it returns to, which is inside the call. Nil when that is no address.
    static func call(before back: UInt) -> UInt? {
        let at = address(back)
        return at == 0 ? nil : at - 1
    }

    private static func name(_ address: UInt) -> String? {
        var info = Dl_info()
        guard dladdr(UnsafeRawPointer(bitPattern: address), &info) != 0, let file = info.dli_fname else { return nil }
        let image = (String(cString: file) as NSString).lastPathComponent
        let place = info.dli_sname.map { String(cString: $0) } ?? "+\(address - UInt(bitPattern: info.dli_fbase))"
        return "\(image)  \(place)"
    }
}

import AppKit
import Testing
@testable import BoostKit

@Suite("Started at login")
struct LoginLaunchTests {
    private func event(_ id: AEEventID, _ reason: OSType?) -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass), eventID: id, targetDescriptor: nil,
                                           returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        if let reason { event.setParam(NSAppleEventDescriptor(enumCode: reason), forKeyword: AEKeyword(keyAEPropData)) }
        return event
    }

    @Test("Only macOS opening it at login counts")
    func reason() {
        #expect(AppWindows.isLogin(event(AEEventID(kAEOpenApplication), OSType(keyAELaunchedAsLogInItem))))
        #expect(!AppWindows.isLogin(event(AEEventID(kAEOpenApplication), nil)))
        #expect(!AppWindows.isLogin(event(AEEventID(kAEReopenApplication), OSType(keyAELaunchedAsLogInItem))))
        #expect(!AppWindows.isLogin(nil))
    }

    @Test("The window stays away at login unless it was asked for")
    func choice() throws {
        let store = try #require(UserDefaults(suiteName: "login-\(UUID().uuidString)"))
        let login = event(AEEventID(kAEOpenApplication), OSType(keyAELaunchedAsLogInItem))
        #expect(AppWindows.staysInMenuBar(login, store: store))
        store.set(true, forKey: AppWindows.windowAtLoginKey)
        #expect(!AppWindows.staysInMenuBar(login, store: store))
        store.set(false, forKey: AppWindows.windowAtLoginKey)
        #expect(!AppWindows.staysInMenuBar(nil, store: store))
    }
}

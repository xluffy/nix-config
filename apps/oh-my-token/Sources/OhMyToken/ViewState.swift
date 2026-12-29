import SwiftUI

// Use @ViewState, not @State.
// From the macOS 27 SDK, `@State` is a macro. The macro plugin (SwiftUIMacros) comes only with Xcode,
// so the Nix Swift toolchain cannot expand it. `State` is still a property wrapper type, and an alias
// to that type does not use the macro. The result is the same on the macOS 14 SDK and the macOS 27 SDK.
typealias ViewState<Value> = State<Value>

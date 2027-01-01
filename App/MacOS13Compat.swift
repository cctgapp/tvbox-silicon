import Combine
import Foundation
import SwiftUI

/// 相容層自己的 placement 列舉，避免 macOS 13 上參照 ContentMarginPlacement。
enum CompatMarginPlacement {
    case scrollContent
    case compatAutomatic
}

/// macOS 13 沒有 ScrollPosition；保留相同呼叫形式，舊系統上不做偏移捲動。
final class CompatScrollPosition {
    func scrollTo(id: String?, anchor: UnitPoint? = nil) {}
    func scrollTo(x: CGFloat) {}
}

/// macOS 13 沒有帶 completion 的 withAnimation，改用延遲執行近似。
func compatWithAnimation(_ animation: Animation, _ body: () -> Void, completion: @escaping () -> Void) {
    #if os(macOS)
    if #available(macOS 14, *) {
        withAnimation(animation, body, completion: completion)
    } else {
        withAnimation(animation, body)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: completion)
    }
    #else
    withAnimation(animation, body, completion: completion)
    #endif
}

/// 把 Hashable 值包成 Identifiable，給 macOS 13 的 sheet 呈現相容 navigationDestination(item:)。
struct CompatNavBox<Value: Hashable>: Identifiable {
    let value: Value
    var id: Value { value }
}

/// 讓 `@StateObject` 能持有可為 nil 的模型：SwiftUI 的 StateObject 不接受 Optional，
/// 這層同時把模型自己的 objectWillChange 轉送出去，維持視圖更新。
@MainActor final class ObservableHolder<T: ObservableObject>: ObservableObject {
    @Published var value: T? {
        didSet {
            cancellation = nil
            if let value {
                cancellation = value.objectWillChange
                    .receive(on: DispatchQueue.main)
                    .sink { [weak self] _ in self?.objectWillChange.send() }
            }
        }
    }
    private var cancellation: AnyCancellable?
    init(_ value: T? = nil) {
        self.value = value
        // didSet does not run for the initial value, so subscribe here too.
        if let value {
            cancellation = value.objectWillChange
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.objectWillChange.send() }
        }
    }
}

/// Optional models in the environment: `@EnvironmentObject` cannot hold an Optional, and some windows
/// (the Mac player window) carry the Store but not the assistant. A key with a nil default keeps those
/// pages from stopping the app for want of a model they only use when it is there.
private struct OptionalAssistantKey: EnvironmentKey {
    static let defaultValue: AssistantController? = nil
}

private struct OptionalStoreKey: EnvironmentKey {
    static let defaultValue: Store? = nil
}

extension EnvironmentValues {
    var optionalAssistant: AssistantController? {
        get { self[OptionalAssistantKey.self] }
        set { self[OptionalAssistantKey.self] = newValue }
    }

    var optionalStore: Store? {
        get { self[OptionalStoreKey.self] }
        set { self[OptionalStoreKey.self] = newValue }
    }
}

/// macOS 13 (Ventura) 相容層：把新版 SwiftUI API 包起來，舊系統降級成對應的舊 API 或無操作。
/// App 程式碼呼叫 `compat*` 版本，讓同一份原始碼同時支援 Ventura 與新版 macOS。
extension View {
    @ViewBuilder
    func compatOnChange<Value: Equatable>(of value: Value, initial: Bool = false, _ action: @escaping (Value, Value) -> Void) -> some View {
        #if os(macOS)
        if #available(macOS 14, *) {
            onChange(of: value, initial: initial, action)
        } else {
            onChange(of: value) { action(value, $0) }
                .onAppear { if initial { action(value, value) } }
        }
        #else
        onChange(of: value, initial: initial, action)
        #endif
    }

    @ViewBuilder
    func compatOnChange<Value: Equatable>(of value: Value, _ action: @escaping () -> Void) -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { onChange(of: value) { _, _ in action() } }
        else { onChange(of: value) { _ in action() } }
        #else
        onChange(of: value) { _, _ in action() }
        #endif
    }

    @ViewBuilder
    func compatOnChange<Value: Equatable>(of value: Value, _ action: @escaping (Value) -> Void) -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { onChange(of: value) { _, new in action(new) } }
        else { onChange(of: value) { new in action(new) } }
        #else
        onChange(of: value) { _, new in action(new) }
        #endif
    }

    @ViewBuilder
    func compatSearchable(text: Binding<String>, isPresented: Binding<Bool>) -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { self.searchable(text: text, isPresented: isPresented) }
        else { self.searchable(text: text) }
        #elseif os(tvOS)
        self.searchable(text: text)
        #else
        self.searchable(text: text, isPresented: isPresented)
        #endif
    }

    @ViewBuilder
    func compatScrollClipDisabled(_ disabled: Bool = true) -> some View {
        #if os(macOS)
        if #available(macOS 14, *), disabled { self.scrollClipDisabled() } else { self }
        #else
        self.scrollClipDisabled(disabled)
        #endif
    }

    @ViewBuilder
    func compatScrollTargetLayout(_ enabled: Bool = true) -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { self.scrollTargetLayout(isEnabled: enabled) } else { self }
        #else
        self.scrollTargetLayout(isEnabled: enabled)
        #endif
    }

    @ViewBuilder
    func compatScrollPosition<ID: Hashable>(id: Binding<ID?>, anchor: UnitPoint? = nil) -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { self.scrollPosition(id: id, anchor: anchor) } else { self }
        #else
        self.scrollPosition(id: id, anchor: anchor)
        #endif
    }

    @ViewBuilder
    func compatScrollTargetBehaviorViewAligned() -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { self.scrollTargetBehavior(.viewAligned) } else { self }
        #else
        self.scrollTargetBehavior(.viewAligned)
        #endif
    }

    @ViewBuilder
    func compatContentMargins(_ edges: Edge.Set = .all, _ length: CGFloat, for placement: CompatMarginPlacement = .scrollContent) -> some View {
        #if os(macOS)
        if #available(macOS 14, *) {
            self.contentMargins(edges, length, for: placement == .compatAutomatic ? .automatic : .scrollContent)
        } else {
            self.padding(edges, length)
        }
        #else
        self.contentMargins(edges, length, for: placement == .compatAutomatic ? .automatic : .scrollContent)
        #endif
    }

    @ViewBuilder
    func compatOnKeyPress(_ key: KeyEquivalent, _ action: @escaping () -> Void) -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { self.onKeyPress(key) { action(); return .handled } } else { self }
        #else
        self.onKeyPress(key) { action(); return .handled }
        #endif
    }

    @ViewBuilder
    func compatOnKeyPress(keys: [KeyEquivalent], _ action: @escaping () -> Void) -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { self.onKeyPress(keys: Set(keys)) { _ in action(); return .handled } } else { self }
        #else
        self.onKeyPress(keys: Set(keys)) { _ in action(); return .handled }
        #endif
    }

    /// Like `compatOnKeyPress(keys:)`, but the action is told which key it was. macOS 13 has no
    /// `onKeyPress`, so there the keys do nothing (the on-screen keypad still works).
    @ViewBuilder
    func compatOnKeyPress(keys: [KeyEquivalent], _ action: @escaping (KeyEquivalent) -> Void) -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { self.onKeyPress(keys: Set(keys)) { press in action(press.key); return .handled } } else { self }
        #else
        self.onKeyPress(keys: Set(keys)) { press in action(press.key); return .handled }
        #endif
    }

    @ViewBuilder
    func compatFocusEffectDisabled() -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { self.focusEffectDisabled() } else { self }
        #else
        self.focusEffectDisabled()
        #endif
    }

    @ViewBuilder
    func compatToolbarRemovingTitle() -> some View {
        #if os(macOS)
        if #available(macOS 15, *) { self.toolbar(removing: .title) } else { self }
        #else
        self
        #endif
    }

    @ViewBuilder
    func compatButtonBorderShape(_ shape: ButtonBorderShape) -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { self.buttonBorderShape(shape) } else { self }
        #else
        self.buttonBorderShape(shape)
        #endif
    }

    @ViewBuilder
    func compatGeometryGroup() -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { self.geometryGroup() } else { self }
        #else
        self.geometryGroup()
        #endif
    }

    @ViewBuilder
    func compatCapsuleButtonBorderShape() -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { self.buttonBorderShape(.capsule) } else { self }
        #else
        self.buttonBorderShape(.capsule)
        #endif
    }

    @ViewBuilder
    func compatSymbolReplaceTransition() -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { self.contentTransition(.symbolEffect(.replace)) } else { self }
        #else
        self.contentTransition(.symbolEffect(.replace))
        #endif
    }

    @ViewBuilder
    func compatSensoryFeedbackSelection<T: Equatable>(trigger: T) -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { self.sensoryFeedback(.selection, trigger: trigger) } else { self }
        #else
        self.sensoryFeedback(.selection, trigger: trigger)
        #endif
    }

    @ViewBuilder
    func compatVariableColorSymbolEffect(isActive: Bool) -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { self.symbolEffect(.variableColor.iterative, isActive: isActive) } else { self }
        #else
        self.symbolEffect(.variableColor.iterative, isActive: isActive)
        #endif
    }

    @ViewBuilder
    func compatSymbolEffectPulse(isActive: Bool) -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { self.symbolEffect(.pulse, isActive: isActive) } else { self }
        #else
        self.symbolEffect(.pulse, isActive: isActive)
        #endif
    }

    @ViewBuilder
    func compatPresentationBackground(_ color: Color) -> some View {
        #if os(macOS)
        if #available(macOS 13.3, *) { self.presentationBackground(color) } else { self }
        #else
        self.presentationBackground(color)
        #endif
    }

    @ViewBuilder
    func compatNavigationDestination<Item: Hashable, Destination: View>(item: Binding<Item?>, @ViewBuilder destination: @escaping (Item) -> Destination) -> some View {
        #if os(macOS)
        if #available(macOS 14, *) {
            self.navigationDestination(item: item, destination: destination)
        } else {
            // macOS 13 沒有 navigationDestination(item:)，改以 sheet 呈現，避免頁面被吞掉變空白。
            let boxed = Binding<CompatNavBox<Item>?>(
                get: { item.wrappedValue.map(CompatNavBox.init) },
                set: { item.wrappedValue = $0?.value }
            )
            self.sheet(item: boxed) { box in NavigationStack { destination(box.value) } }
        }
        #else
        self.navigationDestination(item: item, destination: destination)
        #endif
    }

    @ViewBuilder
    func compatDefaultScrollAnchor(_ anchor: UnitPoint?) -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { self.defaultScrollAnchor(anchor) } else { self }
        #else
        self.defaultScrollAnchor(anchor)
        #endif
    }

    @ViewBuilder
    func compatScrollBounceBehavior() -> some View {
        #if os(macOS)
        if #available(macOS 13.3, *) { self.scrollBounceBehavior(.basedOnSize) } else { self }
        #else
        self.scrollBounceBehavior(.basedOnSize)
        #endif
    }

    @ViewBuilder
    func compatOnScrollViewFrame(_ action: @escaping (CGRect) -> Void) -> some View {
        #if os(macOS)
        if #available(macOS 14, *) {
            self.onGeometryChange(for: CGRect.self, of: { $0.frame(in: .scrollView) }, action: action)
        } else {
            self
        }
        #else
        self.onGeometryChange(for: CGRect.self, of: { $0.frame(in: .scrollView) }, action: action)
        #endif
    }

    @ViewBuilder
    func compatBlurReplaceTransition() -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { self.transition(.blurReplace) } else { self.transition(.opacity) }
        #else
        self.transition(.blurReplace)
        #endif
    }

    @ViewBuilder
    func compatSymbolEffectReplace() -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { self.compatSymbolReplaceTransition() } else { self }
        #else
        self.compatSymbolReplaceTransition()
        #endif
    }

    @ViewBuilder
    func compatCapsuleButtonBorder() -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { self.buttonBorderShape(.capsule) } else { self }
        #else
        self.buttonBorderShape(.capsule)
        #endif
    }

    @ViewBuilder
    func compatAllowedDynamicRangeHigh() -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { self.allowedDynamicRange(.high) } else { self }
        #else
        self.allowedDynamicRange(.high)
        #endif
    }

    @ViewBuilder
    func compatPresentationBackgroundInteractionEnabledUpThroughMedium() -> some View {
        #if os(macOS)
        if #available(macOS 13.3, *) {
            self.presentationBackgroundInteraction(.enabled(upThrough: .medium))
        } else {
            self
        }
        #else
        self.presentationBackgroundInteraction(.enabled(upThrough: .medium))
        #endif
    }

    @ViewBuilder
    func compatPresentationCompactAdaptationPopover() -> some View {
        #if os(macOS)
        if #available(macOS 13.3, *) { self.presentationCompactAdaptation(.popover) } else { self }
        #else
        self.presentationCompactAdaptation(.popover)
        #endif
    }

    @ViewBuilder
    func compatInspector<Content: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { self.inspector(isPresented: isPresented, content: content) }
        else { self.sheet(isPresented: isPresented, content: content) }
        #else
        self
        #endif
    }

    @ViewBuilder
    func compatInspectorColumnWidth(min: CGFloat, ideal: CGFloat, max: CGFloat) -> some View {
        #if os(macOS)
        if #available(macOS 14, *) { self.inspectorColumnWidth(min: min, ideal: ideal, max: max) }
        else { self.frame(minWidth: min, idealWidth: ideal, maxWidth: max) }
        #else
        self
        #endif
    }

    /// macOS 13 的 AppKit 手勢：捨棄新版 WindowDragGesture，保留原視圖。
    @ViewBuilder
    func compatWindowDrag() -> some View {
        #if os(macOS)
        if #available(macOS 15, *) { self.gesture(WindowDragGesture()) } else { self }
        #else
        self
        #endif
    }
}

#if os(macOS)
extension Scene {
    /// macOS 13 無 .plain 視窗樣式與浮動層級：迷你播放器視窗退回一般視窗。
    func compatWindowStylePlain() -> some Scene {
        #if MACOS13 || os(tvOS)
        self
        #else
        self.windowStyle(.plain)
        #endif
    }

    func compatWindowLevelFloating() -> some Scene {
        #if MACOS13 || os(tvOS)
        self
        #else
        self.windowLevel(.floating)
        #endif
    }

    func compatRestorationBehaviorDisabled() -> some Scene {
        #if MACOS13 || os(tvOS)
        self
        #else
        self.restorationBehavior(.disabled)
        #endif
    }
}
#endif

extension Color {
    /// macOS 13 沒有 `Color.resolve(in:)`：以 `NSColor` 轉換（不解析自訂環境值）。
    func compatCGColor(in environment: EnvironmentValues) -> CGColor {
        #if os(macOS)
        if #available(macOS 14, *) { return resolve(in: environment).cgColor }
        return NSColor(self).cgColor
        #else
        return resolve(in: environment).cgColor
        #endif
    }
}

extension View {
    @ViewBuilder func compatDismissWindow(id: String) -> some View {
        self
    }
}

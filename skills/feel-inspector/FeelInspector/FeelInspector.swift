#if (DEBUG || FEEL_INSPECTOR) && !FEEL_INSPECTOR_OFF
import SwiftUI
import UIKit

/// Shake the iPhone to tune controls by hand, and shake again to leave. In the simulator it's Device, Shake.
/// While it's on, the screen's edge glows and controls marked `.tunable` get an outline.
/// Tap one for its values, then press it for real to feel them.
/// It sits in a window of its own, so it works over sheets and the camera too.
@MainActor enum FeelInspector {
    private static var window: FeelWindow?

    static func toggle() { window == nil ? open() : close() }

    static func close() {
        window?.overlay.stop()
        window?.isHidden = true
        window = nil
    }

    private static func open() {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) else { return }
        let window = FeelWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.overrideUserInterfaceStyle = .dark
        window.rootViewController = window.overlay
        window.overlay.onClose = { close() }
        // Shown, but never the key window, so the app keeps the keyboard and the next shake.
        window.isHidden = false
        Self.window = window
    }
}

extension UIWindow {
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        if motion == .motionShake { FeelInspector.toggle() }
        super.motionEnded(motion, with: event)
    }
}

/// Marks where a control is. Asking UIKit gives its place on screen even inside a sheet.
struct FeelProbe: UIViewRepresentable {
    let entry: FeelEntry

    func makeUIView(context: Context) -> ProbeView { ProbeView(entry: entry) }
    func updateUIView(_ view: ProbeView, context: Context) { view.entry = entry }

    final class ProbeView: UIView {
        static let all = NSHashTable<ProbeView>.weakObjects()

        var entry: FeelEntry

        init(entry: FeelEntry) {
            self.entry = entry
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            Self.all.add(self)
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        /// Its place in the window, or nothing while it can't be seen.
        var place: CGRect? {
            guard let window, bounds.width > 0, bounds.height > 0 else { return nil }
            var view: UIView? = self
            while let current = view {
                if current.isHidden || current.alpha < 0.02 || current.layer.opacity < 0.02 { return nil }
                view = current.superview
            }
            // A page under a sheet or the camera can still be there, but it can't be touched.
            var top = window.rootViewController
            while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
            if let top, top !== window.rootViewController, !isDescendant(of: top.view) { return nil }
            let place = convert(bounds, to: nil)
            return window.bounds.intersects(place) ? place : nil
        }
    }
}

private final class FeelWindow: UIWindow {
    let overlay = FeelOverlay()

    override var canBecomeKey: Bool { false }

    /// The panel gets its own touches, and so does the selected control underneath. Any other touch only selects.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if !overlay.panel.view.isHidden, overlay.panel.view.frame.contains(point) { return super.hitTest(point, with: event) ?? overlay.panel.view }
        if overlay.selectedPlace?.contains(point) == true { return nil }
        return overlay.catcher
    }
}

private final class FeelOverlay: UIViewController {
    let catcher = UIView()
    let panel = UIHostingController(rootView: FeelPanel(entry: nil) {})
    var onClose: () -> Void = {}

    private let outlines = CAShapeLayer()
    private let selectedOutline = CAShapeLayer()
    private var link: CADisplayLink?
    private weak var selected: FeelProbe.ProbeView?
    private var entry: FeelEntry?
    private let glow = CAShapeLayer()
    private let toast = UILabel()
    private let toastBack = UIVisualEffectView(effect: UIBlurEffect(style: .systemThickMaterialDark))
    private var toastNumber = 0

    var selectedPlace: CGRect? { selected?.place }

    /// It would come back on a screen that hides it, like a camera.
    override var prefersStatusBarHidden: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        catcher.frame = view.bounds
        catcher.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        catcher.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        view.addSubview(catcher)

        for outline in [outlines, selectedOutline] {
            outline.fillColor = nil
            outline.strokeColor = UIColor.white.cgColor
            catcher.layer.addSublayer(outline)
        }
        outlines.lineWidth = 1
        outlines.lineDashPattern = [4, 4]
        outlines.opacity = 0.6
        selectedOutline.lineWidth = 2

        // The whole edge glows for as long as this is on, so it's never mistaken for the app as it ships.
        glow.fillColor = nil
        glow.strokeColor = UIColor.white.withAlphaComponent(0.7).cgColor
        glow.lineWidth = 3
        glow.shadowColor = UIColor.white.cgColor
        glow.shadowRadius = 12
        glow.shadowOpacity = 1
        glow.shadowOffset = .zero
        catcher.layer.addSublayer(glow)

        toast.font = .preferredFont(forTextStyle: .subheadline)
        toast.textColor = .white
        toast.textAlignment = .center
        toast.numberOfLines = 2
        toast.adjustsFontForContentSizeCategory = true
        toastBack.clipsToBounds = true
        toastBack.isUserInteractionEnabled = false
        toastBack.alpha = 0
        toastBack.contentView.addSubview(toast)
        view.addSubview(toastBack)

        panel.view.backgroundColor = .clear
        panel.safeAreaRegions = []
        addChild(panel)
        view.addSubview(panel.view)
        panel.didMove(toParent: self)
        show()
        say("Tuning. Tap a control.\nShake again to leave.")

        // Controls move while they're pressed and pages change, so the outlines follow.
        let link = CADisplayLink(target: self, selector: #selector(follow))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        glow.path = UIBezierPath(roundedRect: view.bounds.insetBy(dx: 1.5, dy: 1.5), cornerRadius: 54).cgPath
        placePanel()
        placeToast()
    }

    /// A few words that go away by themselves.
    private func say(_ words: String) {
        toast.text = words
        toastNumber += 1
        let number = toastNumber
        placeToast()
        let quick = UISpringTimingParameters(dampingRatio: 1)
        let appear = UIViewPropertyAnimator(duration: 0.3, timingParameters: quick)
        appear.addAnimations { self.toastBack.alpha = 1 }
        appear.startAnimation()
        UIAccessibility.post(notification: .announcement, argument: words)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { [weak self] in
            guard let self, toastNumber == number else { return }
            let leave = UIViewPropertyAnimator(duration: 0.4, timingParameters: quick)
            leave.addAnimations { self.toastBack.alpha = 0 }
            leave.startAnimation()
        }
    }

    private func placeToast() {
        let area = view.bounds.inset(by: view.safeAreaInsets)
        guard area.width > 0 else { return }
        let size = toast.sizeThatFits(CGSize(width: area.width - 80, height: 200))
        let width = size.width + 36, height = size.height + 20
        // Under the panel when that's at the top.
        let top = !panel.view.isHidden && panel.view.frame.midY < area.midY ? panel.view.frame.maxY + 10 : area.minY + 8
        toastBack.frame = CGRect(x: area.midX - width / 2, y: top, width: width, height: height)
        toastBack.layer.cornerRadius = min(height / 2, 22)
        toastBack.layer.cornerCurve = .continuous
        toast.frame = toastBack.bounds
    }

    /// The display link holds on to this until it's stopped.
    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func tapped(_ tap: UITapGestureRecognizer) {
        let point = tap.location(in: view)
        // The smallest one wins when one control sits on another. A little room around it helps a thumb.
        let hit = places.filter { $0.place.insetBy(dx: -8, dy: -8).contains(point) }.min { $0.place.width * $0.place.height < $1.place.width * $1.place.height }
        guard let hit else {
            say(places.isEmpty ? "Nothing here is hooked up yet." : "That isn't hooked up yet.\nTry one with an outline.")
            return
        }
        selected = hit.probe
        entry = hit.probe.entry
        show()
    }

    private var places: [(probe: FeelProbe.ProbeView, place: CGRect)] {
        FeelProbe.ProbeView.all.allObjects.compactMap { probe in
            guard probe.window?.windowScene === view.window?.windowScene else { return nil }
            return probe.place.map { (probe, $0) }
        }
    }

    @objc private func follow() {
        let places = self.places
        // A page can make its controls again, so the selected one is found by its name.
        if selectedPlace == nil, let entry, let same = places.first(where: { $0.probe.entry.name == entry.name }) {
            selected = same.probe
            placePanel()
        }
        let others = UIBezierPath()
        for place in places where place.probe !== selected { others.append(Self.outline(around: place.place)) }
        outlines.path = others.cgPath
        selectedOutline.path = selectedPlace.map { Self.outline(around: $0).cgPath }
    }

    private static func outline(around place: CGRect) -> UIBezierPath {
        UIBezierPath(roundedRect: place.insetBy(dx: -4, dy: -4), cornerRadius: 10)
    }

    private func show() {
        // Its X puts the panel away. Leaving is a shake.
        panel.rootView = FeelPanel(entry: entry) { [weak self] in
            self?.selected = nil
            self?.entry = nil
            self?.show()
        }
        panel.view.isHidden = entry == nil
        placePanel()
    }

    /// Over or under the selected control, whichever side has more room, so it never covers what's being pressed.
    private func placePanel() {
        let area = view.bounds.inset(by: view.safeAreaInsets).insetBy(dx: 12, dy: 8)
        guard area.width > 0, area.height > 0 else { return }
        let width = min(area.width, 420), x = area.midX - width / 2
        guard let entry else {
            panel.view.frame = CGRect(x: x, y: area.minY, width: width, height: 56)
            return
        }
        let place = selectedPlace ?? CGRect(x: area.midX, y: area.maxY, width: 0, height: 0)
        let above = place.minY - 12 - area.minY, below = area.maxY - place.maxY - 12
        let height = min(entry.height, max(above, below, 160))
        let y = above >= below ? area.minY : area.maxY - height
        panel.view.frame = CGRect(x: x, y: y, width: width, height: height)
    }
}
#endif

import SwiftUI
import AppKit

/// Design tokens ported from the Next.js app's `globals.css` (Tailwind
/// slate palette + sky-blue accent, dark-only there). The old app has no
/// light mode — these light-mode values are derived (same Tailwind color
/// families, shifted to darker/lighter shades for contrast on a light
/// background), not literally ported, since the source only ever had one.
enum Theme {
    // MARK: - Layout
    static let cornerRadiusCard: CGFloat = 12
    static let cornerRadiusButton: CGFloat = 8
    static let cornerRadiusModal: CGFloat = 16
    static let spacingCard: CGFloat = 20
    static let spacingModal: CGFloat = 24
    static let spacingStatCard: CGFloat = 16
    static let spacingPageHeader: CGFloat = 24
    static let spacingSection: CGFloat = 12
    /// Consistent centered-content width used across every page, matching
    /// the old app's page container rather than letting content stretch
    /// edge-to-edge on a wide window.
    static let contentMaxWidth: CGFloat = 1000

    // MARK: - Colors
    static let background = dynamicColor(light: "#F8FAFC", dark: "#0F172A")
    static let surface = dynamicColor(light: "#FFFFFF", dark: "#1E293B")
    static let border = dynamicColor(light: "#E2E8F0", dark: "#334155")
    static let borderSubtle = dynamicColor(light: "#F1F5F9", dark: "#1E293B")
    /// The reference's Notes card gets a distinct, muted blue-tinted border
    /// (`style={{ borderColor: '#1e3a5f' }}`, confirmed live via
    /// getComputedStyle — not the plain `.card` gray) instead of `Theme.border`.
    /// Light-mode value derived (same sky-tinted-vs-plain-gray relationship,
    /// not literally ported — the reference has no light mode).
    static let notesBorder = dynamicColor(light: "#BAE6FD", dark: "#1E3A5F")

    static let textPrimary = dynamicColor(light: "#1E293B", dark: "#E2E8F0")
    static let textHeading = dynamicColor(light: "#0F172A", dark: "#F1F5F9")
    static let textSecondary = dynamicColor(light: "#64748B", dark: "#94A3B8")
    static let textMuted = dynamicColor(light: "#94A3B8", dark: "#64748B")
    /// The reference's `.rich-text` body color (`#cbd5e1`, confirmed live) —
    /// distinctly lighter/more prominent than `textSecondary`. Used for
    /// notes/description body content specifically, not general secondary UI
    /// text. Light-mode value derived, positioned between `textPrimary` and
    /// `textSecondary`'s light-mode values the same way slate-300 sits
    /// between slate-200 and slate-400 on the dark side.
    static let richText = dynamicColor(light: "#334155", dark: "#CBD5E1")
    /// The reference uses `text-slate-600` (dark: `#475569`) for its most
    /// de-emphasized meta lines — an item's "Installed {date}" line, a
    /// service's "👷 {contractor}" line — one step more muted than
    /// `textMuted`'s slate-500. Light-mode value derived the same direction
    /// as `textMuted`'s own light value (lighter, i.e. closer to the light
    /// background, mirroring how slate-600 sits closer to the dark
    /// background than slate-500 does).
    static let textTertiary = dynamicColor(light: "#CBD5E1", dark: "#475569")

    static let accent = dynamicColor(light: "#0284C7", dark: "#38BDF8")
    static let accentDim = dynamicColor(light: "#0369A1", dark: "#0EA5E9")
    static let danger = dynamicColor(light: "#DC2626", dark: "#F87171")
    static let warning = dynamicColor(light: "#D97706", dark: "#FBBF24")
    static let success = dynamicColor(light: "#059669", dark: "#34D399")
    /// Reference's Spending page badge color for Purchase-type entries
    /// (`#a78bfa`, violet-400, on dark) — no other page uses this color, so
    /// it wasn't needed until now. Light-mode value follows the same
    /// 600-for-light/400-for-dark pairing as every other token here.
    static let purple = dynamicColor(light: "#7C3AED", dark: "#A78BFA")

    private static func dynamicColor(light: String, dark: String) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light) ?? .textColor
        })
    }
}

private extension NSColor {
    convenience init?(hex: String) {
        let value = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard value.count == 6, let rgb = UInt32(value, radix: 16) else { return nil }
        self.init(
            calibratedRed: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}

// MARK: - Reusable styles

/// Matches the old app's `.card` class: surface fill, 1pt border, 12pt
/// corners, 20pt padding.
struct CardStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(Theme.spacingCard)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cornerRadiusCard))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerRadiusCard)
                    .stroke(Theme.border, lineWidth: 1)
            )
    }
}

extension View {
    func cardStyle() -> some View { modifier(CardStyle()) }
}

/// Matches the old app's clickable-card pattern (`className="card
/// hover:border-sky-500 transition-colors block"`, confirmed against
/// `app/globals.css` and the running reference rather than guessed) — used
/// for whole-row cards that navigate somewhere on tap (Items list rows,
/// System grid cards, Records list rows). Not the same as a card containing
/// a clickable link inside otherwise-static content (e.g. Task rows, where
/// only the title hovers) — don't apply this to those.
struct HoverableCardStyle: ViewModifier {
    @State private var isHovering = false

    func body(content: Content) -> some View {
        content
            .padding(Theme.spacingCard)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cornerRadiusCard))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerRadiusCard)
                    .stroke(isHovering ? Theme.accent : Theme.border, lineWidth: 1)
            )
            .animation(.easeInOut(duration: 0.15), value: isHovering)
            .onHover { isHovering = $0 }
            .pointerCursor()
    }
}

extension View {
    func hoverableCardStyle() -> some View { modifier(HoverableCardStyle()) }
}

/// Matches the old app's `.badge-*` classes: color at 15% opacity fill,
/// full-color text, pill shape.
struct BadgeStyle: ViewModifier {
    let color: Color

    func body(content: Content) -> some View {
        content
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
    }
}

extension View {
    func badgeStyle(_ color: Color) -> some View { modifier(BadgeStyle(color: color)) }
}

/// Matches the old app's `.section-title` class: small, bold, uppercase,
/// wide tracking, muted color.
struct SectionTitleStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.subheadline.weight(.semibold))
            .tracking(0.6)
            .textCase(.uppercase)
            .foregroundStyle(Theme.textMuted)
    }
}

/// Centers content at `Theme.contentMaxWidth` rather than letting it stretch
/// to the full window width — apply to the outermost VStack of a page's
/// scrollable content.
struct PageContentWidth: ViewModifier {
    func body(content: Content) -> some View {
        content
            .frame(maxWidth: Theme.contentMaxWidth)
            .frame(maxWidth: .infinity)
    }
}

extension View {
    func pageContentWidth() -> some View { modifier(PageContentWidth()) }
}

extension View {
    /// SwiftUI's built-in Button styles don't switch the cursor to a
    /// pointing hand on hover the way a web `<button>`/`<a>` does — every
    /// clickable control (buttons, tappable cards, nav rows) opts in
    /// explicitly with this instead of leaving the default arrow.
    func pointerCursor() -> some View {
        onHover { isHovering in
            if isHovering {
                NSCursor.pointingHand.set()
            } else {
                NSCursor.arrow.set()
            }
        }
    }
}

extension View {
    func sectionTitleStyle() -> some View { modifier(SectionTitleStyle()) }
}

// MARK: - Button styles

/// Matches the old app's `.btn` base class + one of `.btn-primary`/
/// `.btn-secondary`/`.btn-ghost` exactly (padding, radius, colors,
/// hover-dims-to-0.85-opacity, pointing-hand cursor) — see `app/globals.css`.
/// SwiftUI's built-in styles (`.borderedProminent`, `.bordered`, ...) render
/// with system/accent chrome that doesn't match these flat pill buttons, so
/// every button in the app should use one of the four static presets below
/// instead (`.oldAppPrimary`, `.oldAppSecondary`, `.oldAppGhost`,
/// `.oldAppGhostDanger`) rather than reaching for a native style.
struct OldAppButtonStyle: ButtonStyle {
    let background: Color
    let foreground: Color
    var border: Color?
    /// Reference's base `.btn` is 14px, but a few specific buttons (Item
    /// detail header's Edit/Delete) add Tailwind's `text-xs` on top,
    /// rendering at 12px instead — everything else about `.btn` (padding,
    /// radius, hover behavior) stays the same. Use `.compact()` at the call
    /// site for those, rather than a new preset, since it's a one-off
    /// override of an otherwise-standard style, not a new variant.
    var isCompact = false

    func makeBody(configuration: Configuration) -> some View {
        OldAppButtonLabel(
            configuration: configuration, background: background, foreground: foreground, border: border,
            isCompact: isCompact
        )
    }

    /// Wrapped in its own `View` (rather than putting `@State` directly on
    /// the `ButtonStyle`) since that's the reliable way to get per-instance
    /// hover state — same technique as `EditPillButtonStyle` below. Without
    /// it, `.btn:hover { opacity: 0.85 }` (confirmed live against the
    /// reference — this one isn't the broken `hover:border-*` cascade-layer
    /// bug, plain CSS hover rules do work there) had no Swift equivalent at
    /// all: only `configuration.isPressed` was checked, so every button
    /// using this style had no hover feedback, just a press-flash.
    private struct OldAppButtonLabel: View {
        let configuration: Configuration
        let background: Color
        let foreground: Color
        let border: Color?
        let isCompact: Bool
        @State private var isHovering = false

        var body: some View {
            configuration.label
                .font(.system(size: isCompact ? 11 : 13, weight: .medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(background, in: RoundedRectangle(cornerRadius: Theme.cornerRadiusButton))
                .overlay {
                    if let border {
                        RoundedRectangle(cornerRadius: Theme.cornerRadiusButton).stroke(border, lineWidth: 1)
                    }
                }
                .foregroundStyle(foreground)
                .opacity((configuration.isPressed || isHovering) ? 0.85 : 1)
                .onHover { isHovering = $0 }
                .pointerCursor()
        }
    }
}

extension ButtonStyle where Self == OldAppButtonStyle {
    /// `.btn-primary { background: accent; color: #0f172a }` — the
    /// reference hardcodes dark-navy text since it's dark-mode-only; white
    /// reads correctly against `Theme.accent` in both of this app's themes,
    /// so it's used here instead of chasing that exact (dark-only) value.
    static var oldAppPrimary: OldAppButtonStyle { OldAppButtonStyle(background: Theme.accent, foreground: .white) }
    /// `.btn-secondary { background: #334155; color: #e2e8f0 }`
    static var oldAppSecondary: OldAppButtonStyle { OldAppButtonStyle(background: Theme.border, foreground: Theme.textPrimary) }
    /// `.btn-ghost { background: transparent; color: #94a3b8; border: 1px solid #334155 }`
    static var oldAppGhost: OldAppButtonStyle {
        OldAppButtonStyle(background: .clear, foreground: Theme.textSecondary, border: Theme.border)
    }
    /// Same as `.oldAppGhost` but with the inline `style={{color:'#f87171'}}`
    /// override the reference applies to its destructive ghost buttons
    /// (Delete on System/Contractor headers).
    static var oldAppGhostDanger: OldAppButtonStyle {
        OldAppButtonStyle(background: .clear, foreground: Theme.danger, border: Theme.border)
    }
}

extension OldAppButtonStyle {
    func compact() -> OldAppButtonStyle {
        var copy = self
        copy.isCompact = true
        return copy
    }
}

/// Matches the old app's small inline row "Edit" pill (used on Task/Item/
/// Service list rows): `text-slate-500 hover:text-sky-400 text-xs px-2 py-1
/// rounded` on an `rgba(148,163,184,0.1)` background. Wrapped in its own
/// `View` (rather than putting `@State` directly on the `ButtonStyle`) since
/// that's the reliable way to get per-instance hover state in a ButtonStyle.
struct EditPillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        EditPillLabel(configuration: configuration)
    }

    private struct EditPillLabel: View {
        let configuration: Configuration
        @State private var isHovering = false

        var body: some View {
            configuration.label
                .font(.caption)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Theme.textMuted.opacity(0.1), in: RoundedRectangle(cornerRadius: 4))
                .foregroundStyle(isHovering ? Theme.accent : Theme.textSecondary)
                .onHover { isHovering = $0 }
                .pointerCursor()
        }
    }
}

extension ButtonStyle where Self == EditPillButtonStyle {
    static var oldAppEditPill: EditPillButtonStyle { EditPillButtonStyle() }
}

/// Matches the old app's task-filter chips (Upcoming/All/Overdue/Done): a
/// `.btn-ghost` that gets an inline `rgba(56,189,248,0.1)` background +
/// accent text/border override when selected.
struct FilterChipButtonStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        FilterChipLabel(configuration: configuration, isSelected: isSelected)
    }

    /// These chips are `.btn.btn-ghost` in the reference too, so they get
    /// the same `.btn:hover { opacity: 0.85 }` — see the wrapper-view note
    /// on `OldAppButtonStyle` above for why this needs its own `View`.
    private struct FilterChipLabel: View {
        let configuration: Configuration
        let isSelected: Bool
        @State private var isHovering = false

        var body: some View {
            configuration.label
                .font(.caption.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    isSelected ? Theme.accent.opacity(0.1) : Color.clear,
                    in: RoundedRectangle(cornerRadius: Theme.cornerRadiusButton)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.cornerRadiusButton)
                        .stroke(isSelected ? Theme.accent : Theme.border, lineWidth: 1)
                )
                .foregroundStyle(isSelected ? Theme.accent : Theme.textSecondary)
                .opacity((configuration.isPressed || isHovering) ? 0.85 : 1)
                .onHover { isHovering = $0 }
                .pointerCursor()
        }
    }
}

extension ButtonStyle where Self == FilterChipButtonStyle {
    static func oldAppFilterChip(isSelected: Bool) -> FilterChipButtonStyle {
        FilterChipButtonStyle(isSelected: isSelected)
    }
}

// MARK: - Task checkbox

/// Matches the reference's task-completion control everywhere it appears
/// (Dashboard's Overdue/Due-in-30-days rows, System/Item Tasks tabs, the
/// global Tasks page): a *rounded square* outline — `w-5 h-5 rounded
/// border-2`, not a circle — red when overdue, plain border otherwise; once
/// done, a filled green checkmark badge (`rgba(52,211,153,0.2)` background,
/// not a solid-fill circle).
struct TaskCheckbox: View {
    let isDone: Bool
    let isOverdue: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            label
                // With .plain, only drawn pixels take clicks — for the
                // unchecked outline that's just the 2pt stroke. Pad the hit
                // area to 28×28, then pull the layout back to 20×20 so the
                // checkbox looks and sits exactly as before.
                .padding(4)
                .contentShape(Rectangle())
                .padding(-4)
        }
        .buttonStyle(.plain)
        .pointerCursor()
    }

    @ViewBuilder
    private var label: some View {
        if isDone {
            RoundedRectangle(cornerRadius: 4)
                .fill(Theme.success.opacity(0.2))
                .frame(width: 20, height: 20)
                .overlay {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.success)
                }
        } else {
            RoundedRectangle(cornerRadius: 4)
                .strokeBorder(isOverdue ? Theme.danger : Theme.border, lineWidth: 2)
                .frame(width: 20, height: 20)
        }
    }
}

// MARK: - Breadcrumb

/// Multi-segment breadcrumb row — a leading chevron decorates the row, and
/// each segment is independently clickable, matching the reference's
/// separate `<Link>` per crumb (e.g. on a Task/Record's System › Item
/// breadcrumb, both the System *and* the Item are navigable, not just the
/// immediate parent). Segments are joined by "›" separators.
struct BreadcrumbBar: View {
    let segments: [(label: String, action: () -> Void)]

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "chevron.left")
                .font(.caption)
                .foregroundStyle(Theme.textMuted)
            ForEach(segments.indices, id: \.self) { index in
                if index > 0 {
                    Text("›")
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                }
                Button(action: segments[index].action) {
                    Text(segments[index].label)
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                }
                .buttonStyle(.plain)
                .pointerCursor()
            }
        }
        .padding(.bottom, 10)
    }
}

// MARK: - Empty states

/// Matches the old app's plain, low-key empty state used inside a tab's own
/// content (Tasks/Items/Services/Records tabs on System and Item detail
/// pages: `<div className="card text-center py-8-10 text-slate-500
/// text-sm">…</div>`, optionally with a button below the message on pages
/// that show one there). This is deliberately much smaller/quieter than
/// `ContentUnavailableView` — reserve that for genuine page-level "nothing
/// exists in this whole section yet" empty states (Systems grid, Contractors,
/// the global Tasks/Items pages), which the reference renders more richly;
/// this one is for the common case of an empty list living inside a tab
/// that already has its own persistent "+Add" button above it.
struct CompactEmptyState<Actions: View>: View {
    let message: String
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        VStack(spacing: 10) {
            Text(message)
                .font(.callout)
                .foregroundStyle(Theme.textMuted)
                .multilineTextAlignment(.center)
            actions()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .cardStyle()
    }
}

extension CompactEmptyState where Actions == EmptyView {
    init(_ message: String) {
        self.message = message
        self.actions = { EmptyView() }
    }
}

/// A plain accent-colored text link (`text-sky-400 hover:text-sky-300` in
/// the reference) for the rare case a link belongs inline in body text
/// rather than as a `.oldAppPrimary`/`.oldAppGhost` button — e.g. the global
/// Items page's empty state, "Add items through a system →".
struct InlineTextLink: View {
    let title: String
    let action: () -> Void

    @State private var isHovering = false

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .underline(isHovering)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.accent)
        .onHover { isHovering = $0 }
        .pointerCursor()
    }
}

extension String {
    /// Plain-text preview of a `description`/`notes` field for use in list
    /// rows. Every such field in this app is a plain `TextEditor` — no rich
    /// text is authored here — but rows imported from the old app's rich-text
    /// editor can still carry its HTML, so tags/entities are stripped for
    /// display only; the stored value and the edit form are left untouched.
    /// Returns nil for an empty/whitespace-only result.
    func strippingHTMLForPreview() -> String? {
        let stripped = replacingOccurrences(of: "<[^>]*>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ", options: .caseInsensitive)
            .replacingOccurrences(of: "&amp;", with: "&", options: .caseInsensitive)
            .replacingOccurrences(of: "&lt;", with: "<", options: .caseInsensitive)
            .replacingOccurrences(of: "&gt;", with: ">", options: .caseInsensitive)
            .replacingOccurrences(of: "&quot;", with: "\"", options: .caseInsensitive)
            .replacingOccurrences(of: "&#39;", with: "'", options: .caseInsensitive)
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return stripped.isEmpty ? nil : stripped
    }
}

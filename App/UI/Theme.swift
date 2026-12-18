import SwiftUI
import UIKit

/// True black for the OLED screen, one warm accent.
enum Theme {
    static let bg = Color.black
    static let card = Color(red: 0.067, green: 0.067, blue: 0.078)
    static let raised = Color(red: 0.11, green: 0.11, blue: 0.125)
    static let line = Color.white.opacity(0.08)
    static let dim = Color(white: 0.64)
    static let faint = Color(white: 0.45)
    static let ember = Color(red: 1.0, green: 0.45, blue: 0.36)
    static let rose = Color(red: 1.0, green: 0.25, blue: 0.47)
    static let gold = Color(red: 1.0, green: 0.78, blue: 0.38)
    static let mint = Color(red: 0.36, green: 0.86, blue: 0.66)
    static let sky = Color(red: 0.45, green: 0.70, blue: 1.0)
    static let grad = LinearGradient(colors: [ember, rose], startPoint: .topLeading, endPoint: .bottomTrailing)

    static func temp(_ t: String) -> (color: Color, icon: String, label: String) {
        switch t {
        case "warm": return (ember, "flame.fill", "Warm")
        case "cool": return (sky, "snowflake", "Cooling")
        default: return (gold, "circle.lefthalf.filled", "Neutral")
        }
    }
}

extension View {
    func card(_ padding: CGFloat = 16, fill: Color = Theme.card) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
    }

    func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

struct Chip: View {
    let text: String
    var color: Color = Theme.dim
    var icon: String?

    var body: some View {
        HStack(spacing: 4) {
            if let icon = icon { Image(systemName: icon).font(.system(size: 10, weight: .bold)) }
            Text(text).font(.system(size: 12, weight: .semibold))
        }
        .foregroundColor(color)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Capsule().fill(color.opacity(0.14)))
    }
}

struct SectionTitle: View {
    let text: String
    var note: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).font(.system(size: 22, weight: .bold, design: .rounded))
            Spacer()
            if let note = note { Text(note).font(.footnote).foregroundColor(Theme.faint) }
        }
        .padding(.top, 6)
    }
}

/// The main call to action.
struct GradientButton: View {
    let title: String
    var icon: String?
    var busy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if busy { ProgressView().tint(.white) } else if let icon = icon { Image(systemName: icon) }
                Text(title).lineLimit(1).minimumScaleFactor(0.8)
            }
            .font(.system(size: 17, weight: .semibold))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.grad))
            .opacity(busy ? 0.7 : 1)
        }
        .buttonStyle(.plain)
        .disabled(busy)
    }
}

struct QuietButton: View {
    let title: String
    var icon: String?
    var color: Color = .white
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon = icon { Image(systemName: icon) }
                Text(title).lineLimit(1).minimumScaleFactor(0.8)
            }
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(color)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.raised))
        }
        .buttonStyle(.plain)
    }
}

/// A small pill button under a line: Copy, I sent it.
struct PillButton: View {
    let title: String
    let icon: String
    var color: Color = .white
    var filled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 12, weight: .bold))
                Text(title).font(.system(size: 14, weight: .semibold))
            }
            .foregroundColor(filled ? .white : color)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Capsule().fill(filled ? AnyShapeStyle(Theme.grad) : AnyShapeStyle(Theme.raised)))
        }
        .buttonStyle(.plain)
    }
}

/// Wraps chips onto as many rows as they need.
struct Flow: Layout {
    var spacing: CGFloat = 8

    private func rows(_ width: CGFloat, _ subviews: Subviews) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return (frames, CGSize(width: widest, height: y + rowHeight))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 10_000
        let r = rows(width, subviews)
        return CGSize(width: proposal.width ?? r.size.width, height: r.size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let r = rows(bounds.width, subviews)
        for (i, s) in subviews.enumerated() {
            let f = r.frames[i]
            s.place(at: CGPoint(x: bounds.minX + f.minX, y: bounds.minY + f.minY), anchor: .topLeading,
                    proposal: ProposedViewSize(width: f.width, height: f.height))
        }
    }
}

struct TypingDots: View {
    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(Theme.grad).frame(width: 9, height: 9)
                        .offset(y: CGFloat(-5 * abs(sin(t * 3.2 - Double(i) * 0.55))))
                }
            }
            .frame(height: 16)
        }
    }
}

/// Shown while Claude writes: what is happening, and for how long.
struct ThinkingCard: View {
    let since: Date
    let task: CoachTask
    var shots = 0

    private func status(_ elapsed: Int) -> String {
        if task == .flow {
            if elapsed < 5 { return "Reading the situation…" }
            if elapsed < 15 { return "Working out how the conversation should open…" }
            if elapsed < 35 { return "Plotting the half hour, minute by minute…" }
            if elapsed < 70 { return "Writing what to say at each turn…" }
            return "Almost there. A full flow takes about a minute…"
        }
        if task == .situation {
            if elapsed < 5 { return "Reading what happened…" }
            if elapsed < 14 { return "Seeing it from her side…" }
            if elapsed < 40 { return "Writing your way back in…" }
            return "Almost there. Good judgement takes a moment…"
        }
        if elapsed < 4 { return shots > 0 ? "Reading your screenshot\(shots == 1 ? "" : "s")…" : "Reading the chat…" }
        if elapsed < 10 { return task == .opener ? "Looking for the detail worth opening with…" : "Thinking about what she said…" }
        if elapsed < 24 { return task == .screenplay || task == .more ? "Plotting where this can go…" : "Writing lines that sound like you…" }
        if elapsed < 50 { return "Still writing. Good lines take a moment…" }
        return "Almost there. A web lookup can add a little time…"
    }

    var body: some View {
        TimelineView(.periodic(from: since, by: 1)) { context in
            let elapsed = max(0, Int(context.date.timeIntervalSince(since)))
            HStack(spacing: 14) {
                TypingDots()
                VStack(alignment: .leading, spacing: 2) {
                    Text(status(elapsed)).font(.system(size: 15, weight: .semibold))
                    Text("\(elapsed)s · you can switch apps, it keeps going for a bit").font(.caption).foregroundColor(Theme.faint)
                }
                Spacer(minLength: 0)
            }
            .card(fill: Theme.raised)
        }
    }
}

struct ToastView: View {
    let toast: Toast
    @EnvironmentObject var store: Store

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill").foregroundColor(Theme.mint)
            Text(toast.text).font(.system(size: 15, weight: .semibold))
            if let app = toast.app {
                Button {
                    DatingApp.open(app)
                    store.toast = nil
                } label: {
                    Text("Open \(app)").font(.system(size: 14, weight: .bold)).foregroundColor(.white)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Capsule().fill(Theme.grad))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(Capsule().fill(Color(white: 0.16)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 12, y: 4)
    }
}

struct ErrorBanner: View {
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(Theme.gold)
            Text(text).font(.footnote).foregroundColor(.white).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .card(12, fill: Theme.gold.opacity(0.12))
    }
}

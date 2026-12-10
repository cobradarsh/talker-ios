import SwiftUI

/// A line he can send. Tap the text or Copy; "I sent it" adds it to the chat log.
struct SayLine: View {
    let text: String
    var size: CGFloat = 18
    let onCopy: () -> Void

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .medium))
            .foregroundColor(.white)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture(perform: onCopy)
    }
}

struct ReadCard: View {
    let read: Reading

    var body: some View {
        let t = Theme.temp(read.temp)
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: t.icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(t.color)
                .frame(width: 36, height: 36)
                .background(Circle().fill(t.color.opacity(0.15)))
            VStack(alignment: .leading, spacing: 3) {
                Text(t.label).font(.system(size: 13, weight: .bold)).foregroundColor(t.color)
                Text(read.note).font(.system(size: 15)).foregroundColor(.white.opacity(0.92))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .card(14)
    }
}

struct ReplyCard: View {
    let reply: ReplyOption
    let onCopy: () -> Void
    var onSent: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                if !reply.tone.isEmpty { Chip(text: reply.tone, color: Theme.ember) }
                Spacer()
                if reply.used { Chip(text: "Sent", color: Theme.mint, icon: "checkmark") }
            }
            SayLine(text: reply.text, onCopy: onCopy)
            if !reply.why.isEmpty {
                Text(reply.why).font(.footnote).foregroundColor(Theme.faint).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                PillButton(title: "Copy", icon: "doc.on.doc.fill", filled: true, action: onCopy)
                if let onSent = onSent, !reply.used {
                    PillButton(title: "I sent it", icon: "paperplane.fill", color: Theme.dim, action: onSent)
                }
                Spacer()
            }
        }
        .card()
    }
}

/// One beat: the line, why it works, and what to say to each way she might answer.
struct BeatCard: View {
    let beat: Beat
    var number: Int?
    var startOpen = false
    let onCopy: (String) -> Void
    var onSent: (() -> Void)?
    var favourite: Bool?
    var onFavourite: (() -> Void)?

    @State var open = false
    @EnvironmentObject var router: Router

    private var showBranches: Bool { open || startOpen || router.expandAll }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if let n = number {
                    Text("\(n)").font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundColor(.black)
                        .frame(width: 22, height: 22).background(Circle().fill(Theme.gold))
                }
                if !beat.title.isEmpty {
                    Text(beat.title).font(.system(size: 14, weight: .bold)).foregroundColor(Theme.gold).lineLimit(2)
                }
                Spacer()
                if beat.used { Chip(text: "Sent", color: Theme.mint, icon: "checkmark") }
                if let fav = favourite, let onFavourite = onFavourite {
                    Button(action: onFavourite) {
                        Image(systemName: fav ? "bookmark.fill" : "bookmark").foregroundColor(fav ? Theme.ember : Theme.faint)
                    }
                    .buttonStyle(.plain)
                }
            }
            SayLine(text: beat.say) { onCopy(beat.say) }
            if !beat.why.isEmpty {
                Text(beat.why).font(.footnote).foregroundColor(Theme.faint).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                PillButton(title: "Copy", icon: "doc.on.doc.fill", filled: true) { onCopy(beat.say) }
                if let onSent = onSent, !beat.used {
                    PillButton(title: "I sent it", icon: "paperplane.fill", color: Theme.dim, action: onSent)
                }
                Spacer()
                if !beat.branches.isEmpty || !beat.share.isEmpty {
                    Button {
                        withAnimation(.easeOut(duration: 0.2)) { open.toggle() }
                    } label: {
                        HStack(spacing: 4) {
                            Text("If she…").font(.system(size: 14, weight: .semibold))
                            Image(systemName: showBranches ? "chevron.up" : "chevron.down").font(.system(size: 11, weight: .bold))
                        }
                        .foregroundColor(Theme.sky)
                    }
                    .buttonStyle(.plain)
                }
            }
            if showBranches {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(beat.branches.enumerated()), id: \.offset) { _, b in
                        BranchRow(label: b.ifShe, line: b.then) { onCopy(b.then) }
                    }
                    if !beat.share.isEmpty {
                        BranchRow(label: "Your turn", line: beat.share, color: Theme.mint) { onCopy(beat.share) }
                    }
                }
                .padding(.top, 2)
            }
        }
        .card()
    }
}

struct BranchRow: View {
    let label: String
    let line: String
    var color: Color = Theme.sky
    let onCopy: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(color.opacity(0.7)).frame(width: 3)
            VStack(alignment: .leading, spacing: 4) {
                if !label.isEmpty {
                    Text(label.uppercased()).font(.system(size: 11, weight: .bold)).foregroundColor(color).tracking(0.4)
                        .fixedSize(horizontal: false, vertical: true)
                }
                SayLine(text: line, size: 16, onCopy: onCopy)
            }
            Button(action: onCopy) {
                Image(systemName: "doc.on.doc").font(.system(size: 14)).foregroundColor(Theme.dim)
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.raised))
    }
}

/// A plain list of lines with a Copy button each (games, rescues, plans).
struct LineList: View {
    let lines: [String]
    let onCopy: (String) -> Void

    var body: some View {
        VStack(spacing: 10) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                HStack(alignment: .top, spacing: 10) {
                    SayLine(text: line, size: 17) { onCopy(line) }
                    Button { onCopy(line) } label: {
                        Image(systemName: "doc.on.doc.fill").font(.system(size: 14)).foregroundColor(.white)
                            .frame(width: 34, height: 34).background(Circle().fill(Theme.raised))
                    }
                    .buttonStyle(.plain)
                }
                .card(14)
            }
        }
    }
}

struct SourcesView: View {
    let sources: [Source]

    var body: some View {
        if !sources.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("LOOKED UP").font(.system(size: 11, weight: .bold)).foregroundColor(Theme.faint).tracking(0.5)
                ForEach(sources, id: \.self) { s in
                    if let url = URL(string: s.url) {
                        Link(destination: url) {
                            HStack(spacing: 6) {
                                Image(systemName: "globe").font(.system(size: 12))
                                Text(s.title.isEmpty ? (url.host ?? s.url) : s.title).font(.footnote).lineLimit(1)
                            }
                            .foregroundColor(Theme.sky)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
        }
    }
}

struct NextMoveCard: View {
    let text: String
    var label = "WHERE TO STEER"
    var icon = "arrow.turn.down.right"
    var color = Theme.mint

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).foregroundColor(color).font(.system(size: 15, weight: .bold))
            VStack(alignment: .leading, spacing: 3) {
                Text(label).font(.system(size: 11, weight: .bold)).foregroundColor(color).tracking(0.5)
                Text(text).font(.system(size: 15)).foregroundColor(.white.opacity(0.92)).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .card(14)
    }
}

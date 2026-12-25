import SwiftUI
import TrackerCore

/// One message in the Plan chat, with the changes Claude proposes.
struct PlanMessageView: View {
    @Environment(AppModel.self) private var model
    let message: PlanChatMessage
    let photo: UIImage?
    let retry: (() -> Void)?
    let apply: () -> Void
    let dismiss: () -> Void
    @State private var expanded = false

    var body: some View {
        switch message.role {
        case .user: userMessage
        case .assistant: answer
        case .notice:
            Label(message.text, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(Theme.amber)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contextMenu { copyButton }
        }
    }

    private var copyButton: some View {
        Button { UIPasteboard.general.string = message.text; Haptics.tick() } label: { Label("Copy", systemImage: "doc.on.doc") }
    }

    // MARK: you

    private var userMessage: some View {
        HStack {
            Spacer(minLength: 56)
            VStack(alignment: .trailing, spacing: 8) {
                if let photo {
                    Image(uiImage: photo).resizable().scaledToFit().frame(maxWidth: 220, maxHeight: 260)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .accessibilityLabel("Your photo")
                }
                Text(message.text).font(.callout).padding(.horizontal, 15).padding(.vertical, 11)
                    .background(Color.white.opacity(0.13), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .contextMenu { copyButton }
                if message.hadPhoto && photo == nil {
                    Label("Sent with a photo, which isn't kept", systemImage: "camera").font(.caption).foregroundStyle(Theme.dim)
                }
                if let failure = message.failure { failed(failure) }
            }
        }
    }

    private func failed(_ reason: String) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(reason).font(.footnote).foregroundStyle(Theme.amber).multilineTextAlignment(.trailing)
            if message.hadPhoto && retry == nil {
                Text("To try again, add the photo and send it again.").font(.footnote).foregroundStyle(Theme.dim)
            }
            HStack(spacing: 22) {
                copyButton
                if let retry { Button(action: retry) { Label("Retry", systemImage: "arrow.clockwise") } }
            }
            .font(.subheadline.weight(.semibold)).buttonStyle(.borderless).frame(minHeight: 44)
        }
    }

    // MARK: Claude

    private var answer: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !message.text.isEmpty {
                Text(message.text).font(.callout).lineSpacing(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .contextMenu { copyButton }
            }
            if !message.ops.isEmpty { proposal }
        }
    }

    @ViewBuilder private var proposal: some View {
        switch message.outcome {
        case .pending:
            card {
                HStack(spacing: 6) {
                    Button { apply() } label: { Text("Apply \(message.ops.count) change\(message.ops.count == 1 ? "" : "s")") }
                        .buttonStyle(PrimaryButtonStyle())
                    Button(action: dismiss) { Text("Dismiss").font(.callout.weight(.medium)).foregroundStyle(Theme.dim).frame(width: 88, height: 50) }
                        .buttonStyle(PressableStyle())
                }
                .padding(12)
            }
        case .applying:
            card { HStack(spacing: 8) { ProgressView(); Text("Applying…").font(.subheadline).foregroundStyle(Theme.dim) }.frame(height: 50) }
        case .applied(let results):
            let failed = results.filter { !$0.ok }.count
            if failed > 0 {
                folded("exclamationmark.circle.fill", Theme.amber, "\(results.count - failed) applied, \(failed) failed", open: true)
            } else {
                folded("checkmark", Theme.green, "Applied", open: results.contains { $0.note != nil })
            }
        case .dismissed:
            folded("xmark", Theme.dim, "Dismissed")
        case .expired:
            folded("clock.arrow.circlepath", Theme.dim, "Not applied", note: "The app was closed since. Ask again if you still want this.")
        case .unknown:
            folded("questionmark.circle", Theme.amber, "Maybe applied", note: "The app closed while applying this. Check your plan to see whether it was saved.", open: true)
        }
    }

    /// Finished changes take one line; tapping it shows them again. `open` keeps them in view when there is something to read.
    private func folded(_ icon: String, _ color: Color, _ status: String, note: String? = nil, open: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation { expanded.toggle() } } label: {
                HStack(spacing: 8) {
                    Image(systemName: icon).font(.footnote.weight(.bold)).foregroundStyle(color)
                    Text(status).font(.subheadline.weight(.semibold)).foregroundStyle(color)
                    if !open {
                        Text(PlanChatHistory.shortList(message.rows)).font(.subheadline).foregroundStyle(Theme.dim).lineLimit(1)
                        Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.caption2.weight(.bold)).foregroundStyle(Theme.dim)
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 32)
            }
            .buttonStyle(PressableStyle())
            .disabled(open)
            if let note { Text(note).font(.footnote).foregroundStyle(Theme.dim) }
            if open || expanded { card { EmptyView() } }
        }
    }

    // MARK: changes

    private func card<Footer: View>(@ViewBuilder footer: () -> Footer) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(message.rows.enumerated()), id: \.offset) { index, row in
                if index > 0 { Divider().overlay(Theme.line) }
                change(index, row)
            }
            footer()
        }
        .frame(maxWidth: .infinity)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.line))
    }

    private func change(_ index: Int, _ row: PlanOpRow) -> some View {
        HStack(alignment: .center, spacing: 12) {
            EmojiTile(emoji: row.emoji, size: 38)
            VStack(alignment: .leading, spacing: 3) {
                Text(row.title).font(.subheadline.weight(.semibold))
                if let old = row.old, let new = row.new {
                    (Text(old).strikethrough().foregroundStyle(Theme.dim) + Text("  →  ").foregroundStyle(Theme.dim) + Text(new).fontWeight(.semibold).foregroundStyle(Theme.accent))
                        .font(.subheadline)
                        .accessibilityLabel("from \(old) to \(new)")
                }
                if let detail = row.detail { Text(detail).font(.subheadline).foregroundStyle(Theme.dim) }
                if let day = otherDay(index) { Text(day).font(.caption).foregroundStyle(Theme.dim) }
                if let result = result(index) {
                    if let error = result.error, !result.ok { Text(error).font(.caption).foregroundStyle(Theme.red) }
                    if let note = result.note { Text(note).font(.caption).foregroundStyle(Theme.amber) }
                }
            }
            Spacer(minLength: 0)
            if let result = result(index) {
                Image(systemName: result.ok ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundStyle(result.ok ? Theme.green : Theme.red)
                    .accessibilityLabel(result.ok ? "Applied" : "Failed")
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
    }

    private func result(_ index: Int) -> OpResult? {
        guard case .applied(let results) = message.outcome else { return nil }
        return results.first { $0.index == index }
    }

    /// The day a change is for, unless that is today.
    private func otherDay(_ index: Int) -> String? {
        guard message.ops.indices.contains(index), let key = message.ops[index].date, key != model.today, let day = DateKey.date(from: key) else { return nil }
        return day.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
    }
}

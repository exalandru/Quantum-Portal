import SwiftUI
import PortalCore
import QuantumUI

/// Renders `MarkdownParser` blocks with Theme tokens (decision D-e).
struct MarkdownView: View {
    let blocks: [MarkdownBlock]
    init(_ source: String) { blocks = MarkdownParser.parse(source) }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.s2) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in blockView(block) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tint(Theme.accent)
    }

    @ViewBuilder func blockView(_ block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            Text(MarkdownInline.attributed(text))
                .font(level == 1 ? Theme.fontLG(.semibold) : level == 2 ? Theme.fontMD(.semibold) : Theme.fontSM(.semibold))
                .foregroundStyle(Theme.text)
                .padding(.top, level == 1 ? Theme.s2 : Theme.s1)
        case .paragraph(let text):
            Text(MarkdownInline.attributed(text)).font(Theme.fontSM()).foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        case .list(let items):
            VStack(alignment: .leading, spacing: Theme.s1) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    itemView(item, index: index, nested: false)
                }
            }
        case .code(_, let text):
            Text(text).font(Theme.monoSM).foregroundStyle(Theme.text).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Theme.s3).padding(.vertical, Theme.s2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: Theme.radius).fill(Theme.sunken))
                .overlay(RoundedRectangle(cornerRadius: Theme.radius).strokeBorder(Theme.lineSoft, lineWidth: 1))
        case .quote(let text):
            HStack(alignment: .top, spacing: Theme.s2) {
                Rectangle().fill(Theme.line).frame(width: 2)
                Text(MarkdownInline.attributed(text)).font(Theme.fontSM()).foregroundStyle(Theme.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .rule:
            Rectangle().fill(Theme.lineSoft).frame(height: 1).padding(.vertical, Theme.s1)
        }
    }

    func itemView(_ item: MarkdownListItem, index: Int, nested: Bool) -> AnyView {
        AnyView(
            VStack(alignment: .leading, spacing: Theme.s1) {
                HStack(alignment: .firstTextBaseline, spacing: Theme.s2) {
                    Text(item.ordered ? "\(item.number ?? index + 1)." : (nested ? "\u{25E6}" : "\u{2022}"))
                        .font(Theme.fontSM()).foregroundStyle(Theme.faint)
                        .frame(minWidth: 14, alignment: .trailing)
                    Text(MarkdownInline.attributed(item.text)).font(Theme.fontSM()).foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !item.children.isEmpty {
                    VStack(alignment: .leading, spacing: Theme.s1) {
                        ForEach(Array(item.children.enumerated()), id: \.offset) { i, child in itemView(child, index: i, nested: true) }
                    }
                    .padding(.leading, Theme.s4)
                }
            }
        )
    }
}

struct CappedHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// Clips `content` to `maxHeight` and fades the bottom edge when it is taller; reports whether it was cut.
struct CappedHeight<Content: View>: View {
    let maxHeight: CGFloat
    @ViewBuilder var content: Content
    @State private var natural: CGFloat = 0

    var body: some View {
        content
            .fixedSize(horizontal: false, vertical: true)
            .background(GeometryReader { Color.clear.preference(key: CappedHeightKey.self, value: $0.size.height) })
            .onPreferenceChange(CappedHeightKey.self) { natural = $0 }
            .frame(height: natural > 0 ? min(natural, maxHeight) : nil, alignment: .top)
            .clipped()
            .mask(
                LinearGradient(stops: natural > maxHeight
                               ? [.init(color: .black, location: 0.8), .init(color: .clear, location: 1)]
                               : [.init(color: .black, location: 1), .init(color: .black, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            )
    }
}

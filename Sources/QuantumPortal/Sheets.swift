import SwiftUI
import AppKit
import PortalCore
import QuantumStore
import QuantumUI

/// Scrim + the sheet that is currently requested (license acceptance, remove confirmation, license viewer).
struct SheetHost: View {
    @Environment(PortalModel.self) private var portal

    var body: some View {
        ZStack(alignment: .top) {
            if let request = portal.ops.licenseRequests.first {
                scrim
                LicenseSheet(content: request.content, iconAppId: portal.iconApp(for: request.content.modelId),
                             onDecline: { portal.ops.resolveLicense(request.id, accepted: false) },
                             onAccept: { portal.ops.resolveLicense(request.id, accepted: true) })
                    .id(request.id)
            } else if let quit = portal.quitRequest {
                scrim
                QuitSheet(request: quit, onCancel: { portal.quitRequest = nil }, onQuit: { portal.confirmQuit() })
            } else if let id = portal.changelogAppId {
                scrim
                ChangelogSheet(appId: id)
            } else if let move = portal.moveRequest {
                scrim
                MoveStoreSheet(request: move, current: portal.blobRoot, onCancel: { portal.moveRequest = nil },
                               onMove: { portal.confirmMove() })
            } else if portal.showSettings {
                scrim
                SettingsSheet(onClose: { portal.showSettings = false })
            } else if let remove = portal.removeRequest {
                scrim
                RemoveSheet(request: remove, onCancel: { portal.removeRequest = nil }, onRemove: { portal.confirmRemove() })
            } else if let info = portal.licenseInfo {
                scrim
                LicenseSheet(content: info, iconAppId: portal.iconApp(for: info.modelId),
                             onDecline: { portal.licenseInfo = nil }, onAccept: { portal.licenseInfo = nil })
            }
        }
        .animation(nil, value: portal.removeRequest?.id)
        .animation(nil, value: portal.showSettings)
    }

    var scrim: some View { Theme.sheetBackdrop.ignoresSafeArea().contentShape(Rectangle()).onTapGesture {} }
}

struct SheetFrame<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        let shape = UnevenRoundedRectangle(bottomLeadingRadius: Theme.radiusXl, bottomTrailingRadius: Theme.radiusXl)
        VStack(spacing: 0) { content }
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: PortalMetrics.sheetWidth)
            .background(shape.fill(Theme.panel))
            .overlay(shape.strokeBorder(Theme.line, lineWidth: 1))
            .shadow(color: Theme.shade, radius: Theme.s4, y: Theme.s2)
    }
}

struct SheetHead<Tags: View>: View {
    let iconAppId: String?
    let title: String
    @ViewBuilder var tags: Tags
    @Environment(PortalModel.self) private var portal

    var body: some View {
        HStack(spacing: Theme.s3) {
            if let id = iconAppId {
                AppIconView(appId: id, size: PortalMetrics.sheetIcon)
            }
            VStack(alignment: .leading, spacing: Theme.s1) {
                Text(title).font(Theme.fontLG(.semibold)).foregroundStyle(Theme.text)
                HStack(spacing: Theme.s1) { tags }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.s4).padding(.top, Theme.s4).padding(.bottom, Theme.s3)
    }
}

struct SheetFoot<Buttons: View>: View {
    let note: String
    @ViewBuilder var buttons: Buttons
    var body: some View {
        HStack(spacing: Theme.s2) {
            Text(note).font(Theme.fontXS()).foregroundStyle(Theme.faint).frame(maxWidth: .infinity, alignment: .leading)
            buttons
        }
        .padding(.horizontal, Theme.s4).padding(.vertical, Theme.s3)
        .overlay(alignment: .top) { Rectangle().fill(Theme.lineSoft).frame(height: 1) }
    }
}

// MARK: - License

struct LicenseSheet: View {
    let content: LicenseSheetContent
    let iconAppId: String?
    let onDecline: () -> Void
    let onAccept: () -> Void
    @State private var accepted = false
    @Environment(PortalModel.self) private var portal

    var body: some View {
        SheetFrame {
            SheetHead(iconAppId: iconAppId, title: content.title) {
                QTag(content.licenseName, style: content.converted ? .down : .warn, icon: "doc.text")
                if content.converted { QTag("Converted on this Mac", style: .warn) }
                else if !content.reviewOnly { QTag("Published by Quantum Suite \u{00B7} quantized") }
                QTag(content.variant.rawValue, mono: true)
            }
            do {
                VStack(alignment: .leading, spacing: Theme.s3) {
                    banner
                    if content.converted {
                        QBanner(style: .info) {
                            Text("Its license does not allow us to publish a ready-to-use version. The app downloads the original weights from the publisher and converts them here.")
                        }
                    }
                    licenseBox
                    if !content.reviewOnly { acceptRow }
                }
                .padding(.horizontal, Theme.s4).padding(.bottom, Theme.s3)
            }
            SheetFoot(note: content.reviewOnly ? "The license is saved with the model." : "The full license is saved with the model and stays readable in Models.") {
                if content.reviewOnly {
                    Button(content.acceptTitle) { onAccept() }.buttonStyle(QButtonStyle(kind: .primary))
                } else {
                    Button("Decline") { onDecline() }.buttonStyle(QButtonStyle(kind: .ghost))
                    Button(content.acceptTitle) { onAccept() }.buttonStyle(QButtonStyle(kind: .primary)).disabled(!accepted)
                }
            }
        }
    }

    @ViewBuilder var banner: some View {
        QBanner(style: content.converted ? .down : .warn) {
            VStack(alignment: .leading, spacing: Theme.s1) {
                Text(content.label ?? content.licenseName).fontWeight(.semibold).foregroundStyle(Theme.text)
                if content.restrictions.isEmpty {
                    Text("This model is published under the \(content.licenseName).")
                } else {
                    ForEach(content.restrictions, id: \.self) { Text($0) }
                }
            }
        }
    }

    var licenseBox: some View {
        VStack(alignment: .leading, spacing: Theme.s2) {
            Text(content.licenseName).font(Theme.mono).foregroundStyle(Theme.text)
            Text(content.reviewOnly
                 ? "The full text is stored with the model files in the model repository."
                 : "The full text is not available before the download. It is saved with the model and can be read in Models afterwards; you can also read it first on Hugging Face.")
                .font(Theme.mono).foregroundStyle(Theme.muted)
            if let url = content.licenseURL {
                Button { NSWorkspace.shared.open(url) } label: { QButtonLabel(symbol: "arrow.up.right.square", title: "Open license on Hugging Face") }
                    .buttonStyle(QButtonStyle())
            }
        }
        .padding(.horizontal, Theme.s3).padding(.vertical, Theme.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.radiusLg).fill(Theme.sunken))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusLg).strokeBorder(Theme.line, lineWidth: 1))
    }

    var acceptRow: some View {
        Button { accepted.toggle() } label: {
            HStack(alignment: .top, spacing: Theme.s2) {
                RoundedRectangle(cornerRadius: PortalMetrics.checkboxRadius)
                    .strokeBorder(accepted ? Theme.accent : Theme.faint, lineWidth: 1.5)
                    .background(RoundedRectangle(cornerRadius: PortalMetrics.checkboxRadius).fill(accepted ? Theme.accent : .clear))
                    .frame(width: PortalMetrics.checkbox, height: PortalMetrics.checkbox)
                    .overlay { if accepted { Image(systemName: "checkmark").font(Theme.icon(Theme.iconS, .bold)).foregroundStyle(Theme.onAccent) } }
                Text(content.checkboxText).font(Theme.fontSM()).foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Remove

struct RemoveSheet: View {
    let request: RemoveRequest
    let onCancel: () -> Void
    let onRemove: () -> Void

    var body: some View {
        let plan = request.plan
        SheetFrame {
            SheetHead(iconAppId: request.iconAppId, title: "Remove \(request.displayName)?") {
                QTag(plan.variants.map(\.rawValue).sorted().joined(separator: " + "), mono: true)
                QTag("Frees \(Library.formatBytes(plan.bytesFreed))", style: .live, mono: true, icon: "externaldrive")
            }
            VStack(alignment: .leading, spacing: Theme.s3) {
                QBanner(style: plan.appNames.isEmpty ? .info : .warn) {
                    VStack(alignment: .leading, spacing: Theme.s1) {
                        Text(plan.usageSentence).fontWeight(.semibold).foregroundStyle(Theme.text)
                        Text((plan.appNames.isEmpty ? "" : (plan.appNames.count == 1 ? "\(plan.appNames[0]) will offer to download it again when you use it. " : "\(plan.appNames.dropLast().joined(separator: ", ")) and \(plan.appNames.last!) will offer to download it again when you use it. ")) + "Files that other installed models share are kept.")
                    }
                }
                HStack(spacing: Theme.s2) {
                    Text("Disk space freed").font(Theme.fontSM()).foregroundStyle(Theme.muted)
                    Spacer(minLength: 0)
                    Text(Library.formatBytes(plan.bytesFreed)).font(Theme.monoSM).foregroundStyle(Theme.text)
                }
            }
            .padding(.horizontal, Theme.s4).padding(.bottom, Theme.s3)
            SheetFoot(note: "Nothing is deleted until you press Remove.") {
                Button("Cancel") { onCancel() }.buttonStyle(QButtonStyle(kind: .ghost))
                Button { onRemove() } label: { QButtonLabel(symbol: "trash", title: "Remove") }
                    .buttonStyle(QButtonStyle(kind: .danger))
            }
        }
    }
}

/// Transient notice strip below the toolbar (remove result, errors).
struct NoticeBar: View {
    let notice: Notice
    let onClose: () -> Void
    @Environment(PortalModel.self) private var portal
    var body: some View {
        HStack(spacing: Theme.s2) {
            QBanner(style: notice.style == .info ? .info : notice.style == .warn ? .warn : .down) { Text(notice.text) }
            if let id = notice.openAppId {
                Button { portal.openApp(id: id) } label: { QButtonLabel(symbol: "play.fill", title: "Open \(portal.appName(id))") }
                    .buttonStyle(QButtonStyle())
            }
            QIconButton(symbol: "xmark", kind: .row, help: "Dismiss", action: onClose)
        }
        .padding(.horizontal, Theme.s3).padding(.vertical, Theme.s2)
    }
}

// MARK: - Quit to update

struct QuitSheet: View {
    let request: QuitRequest
    let onCancel: () -> Void
    let onQuit: () -> Void

    var body: some View {
        let app = request.job.app
        SheetFrame {
            SheetHead(iconAppId: app.appId, title: "Quit \(app.displayName) to update") {
                QTag("v\(AppVersion.label(request.job.release.version))", style: request.job.release.isPrerelease ? .acc : .plain, mono: true)
            }
            VStack(alignment: .leading, spacing: Theme.s3) {
                QBanner(style: .info) {
                    Text("\(app.displayName) is running. Quit & Update closes it, then installs version \(AppVersion.label(request.job.release.version)). Unsaved work in the app may ask you to save first; if it does not quit within 15 seconds the update stops and nothing changes.")
                }
            }
            .padding(.horizontal, Theme.s4).padding(.bottom, Theme.s3)
            SheetFoot(note: "The old version goes to the Trash.") {
                Button("Cancel") { onCancel() }.buttonStyle(QButtonStyle(kind: .ghost))
                Button("Quit & Update") { onQuit() }.buttonStyle(QButtonStyle(kind: .primary))
            }
        }
    }
}

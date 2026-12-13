import SwiftUI
import AppKit
import PortalCore
import QuantumStore
import QuantumUI

// MARK: - Settings

struct SettingsSheet: View {
    @Environment(PortalModel.self) private var portal
    let onClose: () -> Void
    @State private var token = ""

    var body: some View {
        SheetFrame {
            SheetHead(iconAppId: nil, title: "Settings") {
                QTag("Quantum Portal \(StatusBar.version)", mono: true)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.s3) {
                    storeSection
                    updatesSection
                    huggingFaceSection
                    catalogueSection
                    aboutSection
                }
                .padding(.horizontal, Theme.s4).padding(.bottom, Theme.s3)
            }
            .frame(height: PortalMetrics.settingsBodyHeight)
            SheetFoot(note: "Settings apply immediately.") {
                Button("Done") { onClose() }.buttonStyle(QButtonStyle(kind: .primary))
            }
        }
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: Theme.s2) {
            QHeaderLabel(title)
            VStack(alignment: .leading, spacing: Theme.s2) { content() }
                .padding(Theme.s3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: Theme.radiusLg).fill(Theme.sunken))
                .overlay(RoundedRectangle(cornerRadius: Theme.radiusLg).strokeBorder(Theme.line, lineWidth: 1))
        }
    }

    private func line(_ label: String, _ value: String, mono: Bool = true) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.s2) {
            Text(label).font(Theme.fontSM()).foregroundStyle(Theme.muted).frame(width: PortalMetrics.settingsLabel, alignment: .leading)
            Text(value).font(mono ? Theme.monoSM : Theme.fontSM()).foregroundStyle(Theme.text)
                .lineLimit(2).truncationMode(.middle).textSelection(.enabled)
            Spacer(minLength: 0)
        }
    }

    var storeSection: some View {
        section("Store") {
            line("Metadata", portal.metadataRoot.path)
            line("Model files", portal.blobRoot.path)
            line("Volume", "\(portal.volume.name ?? "\u{2014}") \u{00B7} \(portal.volume.freeBytes.map { Library.formatBytes($0) } ?? "?") free")
            HStack {
                Text("Used by models: \(Library.formatBytes(portal.breakdown.totalBytes))").font(Theme.fontXS()).foregroundStyle(Theme.faint)
                Spacer(minLength: 0)
                Button { portal.requestMoveStore() } label: { QButtonLabel(symbol: "externaldrive", title: "Move Store\u{2026}") }
                    .buttonStyle(QButtonStyle()).disabled(portal.moving != nil)
            }
        }
    }

    var huggingFaceSection: some View {
        section("Hugging Face") {
            HStack(spacing: Theme.s2) {
                Text("Access token").font(Theme.fontSM()).foregroundStyle(Theme.muted)
                Spacer(minLength: 0)
                QTag(portal.hasToken ? "Signed in" : "No token", style: portal.hasToken ? .live : .plain, icon: portal.hasToken ? "checkmark" : nil)
            }
            HStack(spacing: Theme.s2) {
                SecureField("", text: $token, prompt: Text(portal.hasToken ? "Stored in the Keychain" : "hf_\u{2026}").foregroundStyle(Theme.faint))
                    .textFieldStyle(.plain).font(Theme.monoSM).foregroundStyle(Theme.text)
                    .padding(.horizontal, Theme.s2).frame(height: Theme.hL)
                    .background(RoundedRectangle(cornerRadius: Theme.radius).fill(Theme.panel))
                    .overlay(RoundedRectangle(cornerRadius: Theme.radius).strokeBorder(Theme.line, lineWidth: 1))
                    .onSubmit(save)
                Button { save() } label: { QButtonLabel(symbol: "key", title: "Save") }
                    .buttonStyle(QButtonStyle(kind: .primary)).disabled(token.trimmingCharacters(in: .whitespaces).isEmpty)
                Button { portal.removeToken(); token = "" } label: { QButtonLabel(symbol: "trash", title: "Remove") }
                    .buttonStyle(QButtonStyle(kind: .danger)).disabled(!portal.hasToken)
            }
            if let e = portal.tokenError { QTag(e, style: .down, icon: "exclamationmark.triangle") }
            Text("Only needed for gated repositories. Kept in the macOS Keychain and sent to huggingface.co only.")
                .font(Theme.fontXS()).foregroundStyle(Theme.faint)
        }
    }

    private func save() {
        portal.saveToken(token)
        if portal.tokenError == nil { token = "" }
    }

    var catalogueSection: some View {
        section("Catalogue") {
            line("Last refresh", portal.lastChecked.map { $0.formatted(date: .abbreviated, time: .standard) } ?? "Not yet this session (cached copy in use)", mono: false)
            line("Sequence", portal.catalogue.map { "\($0.sequence)" } ?? "\u{2014}")
            HStack {
                if let failure = portal.catalogueFailure { QTag(failure.tagText, style: .warn, icon: failure == .offline ? "wifi.slash" : "exclamationmark.triangle").help(failure.sentence ?? failure.tagText) }
                Spacer(minLength: 0)
                Button { Task { await portal.refresh() } } label: { QButtonLabel(symbol: "arrow.clockwise", title: "Refresh now") }
                    .buttonStyle(QButtonStyle()).disabled(portal.refreshing)
            }
        }
    }

    var updatesSection: some View {
        @Bindable var portal = portal
        return section("Updates") {
            HStack(alignment: .firstTextBaseline, spacing: Theme.s2) {
                VStack(alignment: .leading, spacing: Theme.s1) {
                    Text("Test versions").font(Theme.fontSM(.semibold)).foregroundStyle(Theme.text)
                    Text(portal.testVersions
                         ? "Offers the newest release of each app, including release candidates (1.1.0 RC 1)."
                         : "Offers final releases only. A release candidate you installed is updated to the final when it ships.")
                        .font(Theme.fontXS()).foregroundStyle(Theme.faint).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                QTag(portal.testVersions ? "On" : "Off", style: portal.testVersions ? .acc : .plain)
                Toggle("Test versions", isOn: $portal.testVersions).labelsHidden().toggleStyle(.switch)
            }
        }
    }

    var aboutSection: some View {
        section("About") {
            line("Portal", StatusBar.version)
            line("Store schema", StoreInfo.schemaIdentifier)
            line("Activity schema", ActivityStore.schema)
        }
    }
}

// MARK: - Move Store confirmation

struct MoveStoreSheet: View {
    let request: MoveRequest
    let current: URL
    let onCancel: () -> Void
    let onMove: () -> Void

    var body: some View {
        SheetFrame {
            SheetHead(iconAppId: nil, title: "Move the model files?") {
                QTag("\(Library.formatBytes(request.bytes)) to copy", style: .live, mono: true, icon: "externaldrive")
                if request.check.allowed == false { QTag("Not possible", style: .down) }
            }
            VStack(alignment: .leading, spacing: Theme.s3) {
                if let refusal = request.check.refusal() {
                    QBanner(style: .down) { Text(refusal).fontWeight(.semibold).foregroundStyle(Theme.text) }
                } else {
                    QBanner(style: .info) {
                        VStack(alignment: .leading, spacing: Theme.s1) {
                            Text("The files are copied and checked first; the old copy is deleted only afterwards. Quit the apps that use the models before you start.")
                            Text(MoveStoreCheck.confirmationNotes.joined(separator: " "))
                        }
                    }
                }
                VStack(alignment: .leading, spacing: Theme.s2) {
                    row("From", current.path)
                    row("To", request.target.path)
                    row("To copy", Library.formatBytes(request.bytes))
                    row("Free there", "\(request.volume.name.map { $0 + " \u{00B7} " } ?? "")\(request.volume.freeBytes.map { Library.formatBytes($0) } ?? "unknown")")
                }
            }
            .padding(.horizontal, Theme.s4).padding(.bottom, Theme.s3)
            SheetFoot(note: "The Activity tab shows it while it runs.") {
                Button("Cancel") { onCancel() }.buttonStyle(QButtonStyle(kind: .ghost))
                Button { onMove() } label: { QButtonLabel(symbol: "arrow.right.circle", title: "Move") }
                    .buttonStyle(QButtonStyle(kind: .primary)).disabled(!request.check.allowed)
            }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.s2) {
            Text(label).font(Theme.fontSM()).foregroundStyle(Theme.muted).frame(width: PortalMetrics.settingsLabel, alignment: .leading)
            Text(value).font(Theme.monoSM).foregroundStyle(Theme.text).lineLimit(2).truncationMode(.middle)
            Spacer(minLength: 0)
        }
    }
}

import SwiftUI
import PortalCore
import QuantumUI

struct PortalWindow: View {
    @Environment(PortalModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            PortalToolbar()
            Divider().overlay(Theme.line)
            if let notice = model.notice {
                NoticeBar(notice: notice) { model.notice = nil }
            }
            Group {
                switch model.section {
                case .apps: AppsView()
                case .models: ModelsView()
                case .activity: ActivityView()
                }
            }
            .overlay(alignment: .top) { SheetHost() }
            StatusBar()
        }
        .background(Theme.bg)
    }
}

struct PortalToolbar: View {
    @Environment(PortalModel.self) private var model

    var body: some View {
        HStack(spacing: Theme.s2) {
            Text("Quantum Portal").font(Theme.fontSM(.semibold)).foregroundStyle(Theme.muted)
                .padding(.leading, Theme.s5 * 2)
                .padding(.trailing, Theme.s3)
            QSegmented(items: [
                QSegItem(id: PortalSection.apps, label: "Apps"),
                QSegItem(id: PortalSection.models, label: "Models"),
                QSegItem(id: PortalSection.activity, label: "Activity", count: model.runningCount > 0 ? model.runningCount : nil),
            ], selected: model.section) { model.section = $0 }
            Spacer(minLength: 0)
            if let failure = model.catalogueFailure { QTag(failure.tagText, style: .warn, icon: failure == .offline ? "wifi.slash" : "exclamationmark.triangle") }
            QTag(model.machine, icon: "cpu")
            Button { Task { await model.refresh() } } label: {
                QButtonLabel(symbol: "arrow.clockwise", title: "Check for Updates")
            }
            .buttonStyle(QButtonStyle())
            .disabled(model.refreshing)
            QIconButton(symbol: "gearshape", help: "Settings") { model.showSettings = true }
        }
        .padding(.horizontal, Theme.s3)
        .padding(.vertical, Theme.s2)
        .background(Theme.panel)
        .background(QWindowDragArea())
    }
}

struct StatusBar: View {
    @Environment(PortalModel.self) private var model

    var body: some View {
        HStack(spacing: Theme.s3) {
            Image(systemName: "externaldrive").font(Theme.icon(Theme.iconS))
            (Text("Store ") + Text(model.storeRoot.path).foregroundStyle(Theme.muted))
            Spacer(minLength: 0)
            if let last = model.lastChecked {
                (Text("Catalogue checked ") + Text(last, style: .relative).foregroundStyle(Theme.muted) + Text(" ago"))
            } else {
                Text("Catalogue from cache")
            }
            (Text("Portal ") + Text(Self.version).foregroundStyle(Theme.muted))
        }
        .font(Theme.fontXS())
        .foregroundStyle(Theme.faint)
        .padding(.horizontal, Theme.s3)
        .padding(.vertical, Theme.s2)
        .background(Theme.panel)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
    }

    static var version: String {
        AppVersion.installedString(plist: Bundle.main.infoDictionary as NSDictionary?).map(AppVersion.label) ?? "dev"   // 1.0.0 RC 1
    }
}

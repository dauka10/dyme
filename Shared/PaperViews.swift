import SwiftUI
import DymeCore

/// Shared by the share sheet and the in-app library.
struct PaperCard: View {
    let item: InboxItem

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(item.displayTitle).font(.headline)
                    if let cite = item.verification?.paper?.shortCitation, !cite.isEmpty {
                        Text(cite).font(.subheadline).foregroundStyle(.secondary)
                    }
                    VerificationBadge(result: item.verification)
                }
                .accessibilityElement(children: .combine)
            }
            if let abstract = item.verification?.paper?.abstract {
                Section("Abstract") { Text(abstract).font(.callout) }
            }
            Section {
                if item.localFileName != nil {
                    Label("PDF saved for reading", systemImage: "doc.fill")
                } else if item.downloadablePDF != nil {
                    Label("Open-access PDF available", systemImage: "arrow.down.doc")
                } else {
                    Label("No PDF yet. Add one later from Files.", systemImage: "doc")
                }
            }
        }
    }
}

struct VerificationBadge: View {
    let result: VerificationResult?

    var body: some View {
        let (text, icon, color): (String, String, Color) = switch result?.status {
        case .verifiedByIdentifier: ("Verified scholarly work", "checkmark.seal.fill", .green)
        case .verifiedByTitle: ("Verified by title match", "checkmark.seal", .green)
        case .retracted: ("Retracted. Won't count as scholarly", "xmark.seal.fill", .red)
        case .retractionNotice: ("Retraction notice, not research", "xmark.seal", .red)
        case .notFound: ("Not found in OpenAlex. Counts at a lower rate", "questionmark.circle", .orange)
        case .unavailable: ("Couldn't check right now. Will retry", "wifi.exclamationmark", .secondary)
        case nil: ("Not checked", "circle.dashed", .secondary)
        }
        Label(text, systemImage: icon).font(.footnote).foregroundStyle(color)
    }
}

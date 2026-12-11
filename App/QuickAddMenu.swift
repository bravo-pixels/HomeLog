import SwiftUI

/// Dashboard's "+ Add New" menu, ported from the old app. Unlike the
/// per-system Add buttons elsewhere, there's no system already in context
/// here, so Task/Item/Service/Record all open with `requiresSystemPicker`
/// set — the same form sheets used everywhere else, just with an extra
/// System picker row up front. Contractor doesn't need one (not
/// system-scoped); Expense reuses the Record form with recordType defaulted
/// to "purchase", matching the old app's "Log expense" quick-add (no
/// attachment picker, confirmed from source — unlike Record itself, whose
/// quick-add *requires* picking an item or service, confirmed from the old
/// app's "Quick add service record" modal).
struct QuickAddMenu: View {
    @State private var activeKind: QuickAddKind?

    private enum QuickAddKind: Identifiable {
        case task, item, service, record, expense, contractor
        var id: Self { self }
    }

    var body: some View {
        Menu {
            Button("Task") { activeKind = .task }
            Button("Item") { activeKind = .item }
            Button("Service") { activeKind = .service }
            Button("Service record") { activeKind = .record }
            Button("Contractor") { activeKind = .contractor }
            Button("Spending") { activeKind = .expense }
        } label: {
            Label("Add New", systemImage: "plus")
        }
        .buttonStyle(.oldAppPrimary)
        .sheet(item: $activeKind) { kind in
            switch kind {
            case .task:
                TaskFormSheet(existing: nil, requiresSystemPicker: true)
            case .item:
                ItemFormSheet(existing: nil, requiresSystemPicker: true)
            case .service:
                ServiceFormSheet(existing: nil, requiresSystemPicker: true)
            case .record:
                RecordFormSheet(
                    existing: nil, requiresSystemPicker: true,
                    showsAttachmentPicker: true, requiresAttachmentPicker: true
                )
            case .expense:
                RecordFormSheet(existing: nil, requiresSystemPicker: true, initialRecordType: "purchase")
            case .contractor:
                ContractorFormSheet(existing: nil)
            }
        }
    }
}

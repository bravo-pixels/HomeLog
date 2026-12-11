import Foundation
import HomeLogCore

/// Grouped global search results, ported from the old app's `/api/search` —
/// same category grouping (Systems/Tasks/Items/Services/Records/
/// Contractors), capped per category to keep the dropdown short. Tasks,
/// Items, Services, and Records carry resolved context (system name, and
/// item/service name where relevant) since the reference's dropdown always
/// shows a breadcrumb subtitle for these — there's no implicit system to
/// resolve it from here, same reasoning as `TaskWithContext`/`ItemWithContext`
/// on the global Tasks/Items pages.
struct SearchResults: Sendable {
    var systems: [System] = []
    var tasks: [TaskSearchEntry] = []
    var items: [ItemSearchEntry] = []
    var services: [ServiceSearchEntry] = []
    var records: [RecordSearchEntry] = []
    var contractors: [Contractor] = []

    var isEmpty: Bool {
        systems.isEmpty && tasks.isEmpty && items.isEmpty && services.isEmpty && records.isEmpty && contractors.isEmpty
    }
}

struct TaskSearchEntry: Identifiable, Sendable {
    let task: MaintenanceTask
    let systemName: String
    let itemName: String?
    var id: String { task.id }
}

struct ItemSearchEntry: Identifiable, Sendable {
    let item: Item
    let systemName: String
    var id: String { item.id }
}

struct ServiceSearchEntry: Identifiable, Sendable {
    let service: Service
    let systemName: String
    var id: String { service.id }
}

struct RecordSearchEntry: Identifiable, Sendable {
    let record: ServiceRecord
    let systemName: String
    let contextName: String?
    var id: String { record.id }
}

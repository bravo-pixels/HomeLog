import Foundation

/// Top-level sidebar destinations, matching the old Next.js app's left nav
/// rail (Dashboard/Systems/Tasks/Items/Services/Spending/Records/
/// Contractors) — added alongside the existing Home -> System drill-down
/// (reachable via `.systems`), not replacing it.
enum AppDestination: String, CaseIterable, Identifiable, Hashable {
    case dashboard
    case systems
    case tasks
    case services
    case items
    case spending
    case records
    case contractors

    var id: String { rawValue }

    var label: String {
        switch self {
        case .dashboard: "Dashboard"
        case .systems: "Systems"
        case .tasks: "Tasks"
        case .services: "Services"
        case .items: "Items"
        case .spending: "Spending"
        case .records: "Records"
        case .contractors: "Contractors"
        }
    }

    var icon: String {
        switch self {
        case .dashboard: "square.grid.2x2"
        case .systems: "gearshape"
        case .tasks: "checklist"
        case .services: "wrench.and.screwdriver"
        case .items: "shippingbox"
        case .spending: "dollarsign.circle"
        case .records: "doc.text"
        case .contractors: "person.crop.circle"
        }
    }
}

import SwiftUI
import HomeLogCore

/// Contractors are shared reference data (services/tasks/records link to
/// them by contractor_id) rather than something scoped to a home or system,
/// so they don't fit the Home -> System drill-down — it's its own top-level
/// sidebar destination (see AppDestination) instead of living under Systems.
///
/// Ported as a master-detail layout, matching the reference: a filterable
/// list on the left, and (once a contractor is selected) a detail panel on
/// the right with contact links, notes, and a service-history section
/// aggregating every record logged against that contractor across every
/// system. The reference switches to a single mobile-width column that
/// shows either the list or the detail; this app always has room for both,
/// so both stay visible side by side rather than porting that breakpoint.
struct ContractorsView: View {
    @Environment(AppModel.self) private var appModel
    @State private var isAddingContractor = false
    @State private var editingContractor: Contractor?
    @State private var selectedContractorID: String?
    @State private var search = ""
    @State private var isShowingDeleteConfirmation = false
    @State private var deletionImpact: ContractorDeletionImpact?

    private var filteredContractors: [Contractor] {
        guard !search.isEmpty else { return appModel.contractors }
        return appModel.contractors.filter { contractor in
            contractor.displayName.localizedCaseInsensitiveContains(search)
                || (contractor.company ?? "").localizedCaseInsensitiveContains(search)
                || (contractor.specialty ?? "").localizedCaseInsensitiveContains(search)
        }
    }

    private var selectedContractor: Contractor? {
        guard let selectedContractorID else { return nil }
        return appModel.contractors.first { $0.id == selectedContractorID }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.spacingSection) {
                HStack {
                    Text("Contractors")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Theme.textHeading)
                    Spacer()
                    Button {
                        isAddingContractor = true
                    } label: {
                        Label("Add Contractor", systemImage: "plus")
                    }
                    .buttonStyle(.oldAppPrimary)
                }

                if !appModel.contractors.isEmpty {
                    TextField("Filter contractors…", text: $search)
                        .textFieldStyle(.roundedBorder)
                }

                HStack(alignment: .top, spacing: 16) {
                    listPanel
                    if let selectedContractor {
                        detailPanel(for: selectedContractor)
                    }
                }
            }
            .pageContentWidth()
            .padding(Theme.spacingModal)
        }
        .background(Theme.background)
        .sheet(isPresented: $isAddingContractor) {
            ContractorFormSheet(existing: nil)
        }
        .sheet(item: $editingContractor) { contractor in
            ContractorFormSheet(existing: contractor)
        }
    }

    @ViewBuilder
    private var listPanel: some View {
        if appModel.contractors.isEmpty {
            ContentUnavailableView {
                Label("No Contractors Yet", systemImage: "person.crop.circle")
            } description: {
                Text("Add plumbers, electricians, HVAC techs, or companies…")
            } actions: {
                Button("Add Contractor", action: { isAddingContractor = true })
                    .buttonStyle(.oldAppPrimary)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 40)
        } else if filteredContractors.isEmpty {
            CompactEmptyState("No contractors match “\(search)”")
                .frame(maxWidth: .infinity)
        } else {
            VStack(spacing: 8) {
                ForEach(filteredContractors) { contractor in
                    ContractorRow(
                        contractor: contractor,
                        isSelected: contractor.id == selectedContractorID,
                        onSelect: { selectedContractorID = contractor.id },
                        onEdit: {
                            editingContractor = contractor
                            selectedContractorID = contractor.id
                        }
                    )
                }
            }
            .frame(maxWidth: selectedContractor != nil ? 320 : .infinity, alignment: .leading)
        }
    }

    private func detailPanel(for contractor: Contractor) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(contractor.displayName)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Theme.textHeading)
                    if contractor.name != nil, let company = contractor.company {
                        Text(company).font(.subheadline).foregroundStyle(Theme.textSecondary)
                    }
                }
                Spacer()
                Button("Edit") {
                    editingContractor = contractor
                }
                .buttonStyle(.oldAppGhost)
                Button("Delete") {
                    deletionImpact = appModel.contractorDeletionImpact(id: contractor.id)
                    isShowingDeleteConfirmation = true
                }
                .buttonStyle(.oldAppGhostDanger)
            }

            let hasFields = (contractor.specialty?.isEmpty == false) || (contractor.phone?.isEmpty == false)
                || (contractor.email?.isEmpty == false) || (contractor.notes?.isEmpty == false)
            if hasFields {
                VStack(alignment: .leading, spacing: 12) {
                    if let specialty = contractor.specialty, !specialty.isEmpty {
                        detailField("Specialty") {
                            Text(specialty).font(.subheadline).foregroundStyle(Theme.richText)
                        }
                    }
                    if let phone = contractor.phone, !phone.isEmpty {
                        detailField("Phone") {
                            if let url = URL(string: "tel:\(phone)") {
                                Link(phone, destination: url).font(.subheadline)
                            } else {
                                Text(phone).font(.subheadline).foregroundStyle(Theme.richText)
                            }
                        }
                    }
                    if let email = contractor.email, !email.isEmpty {
                        detailField("Email") {
                            if let url = URL(string: "mailto:\(email)") {
                                Link(email, destination: url).font(.subheadline)
                            } else {
                                Text(email).font(.subheadline).foregroundStyle(Theme.richText)
                            }
                        }
                    }
                    if let notes = contractor.notes, !notes.isEmpty {
                        detailField("Notes") {
                            Text(notes).font(.subheadline).foregroundStyle(Theme.richText)
                        }
                    }
                }
            }

            let records = appModel.serviceRecords(forContractorID: contractor.id)
            if !records.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Service History (\(records.count))")
                        .sectionTitleStyle()
                    VStack(spacing: 0) {
                        ForEach(records) { entry in
                            ServiceHistoryRow(entry: entry)
                            if entry.id != records.last?.id {
                                Divider().overlay(Theme.borderSubtle)
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .cardStyle()
        .confirmationDialog(
            "Delete this contractor?",
            isPresented: $isShowingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                appModel.deleteContractor(id: contractor.id)
                selectedContractorID = nil
            }
        } message: {
            // The reference only asks "Delete this contractor?"; the
            // extra line says what keeps the history (deviation #12).
            if let message = deletionImpact?.message {
                Text(message)
            }
        }
    }

    private func detailField(_ label: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label.uppercased())
                .font(.caption2.weight(.medium))
                .tracking(0.6)
                .foregroundStyle(Theme.textSecondary)
            content()
        }
    }
}

private struct ContractorRow: View {
    let contractor: Contractor
    let isSelected: Bool
    let onSelect: () -> Void
    let onEdit: () -> Void

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(contractor.displayName)
                    .font(.headline)
                    .foregroundStyle(Theme.textHeading)
                if contractor.name != nil, let company = contractor.company {
                    Text(company).font(.caption).foregroundStyle(Theme.textSecondary)
                }
                if let specialty = contractor.specialty, !specialty.isEmpty {
                    Text(specialty).font(.caption).foregroundStyle(Theme.textMuted)
                }
            }
            Spacer()
            Button("Edit", action: onEdit)
                .buttonStyle(.oldAppEditPill)
        }
        .padding(Theme.spacingCard)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cornerRadiusCard))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cornerRadiusCard)
                .stroke(isSelected ? Theme.accent : Theme.border, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .pointerCursor()
    }
}

private struct ServiceHistoryRow: View {
    let entry: ContractorServiceRecordEntry

    private var datePerformed: Date? {
        Recurrence.parseDueDate(entry.record.datePerformed)
    }

    private var breadcrumb: String {
        if let contextName = entry.contextName { return "\(entry.systemName) › \(contextName)" }
        return entry.systemName
    }

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.record.title).font(.subheadline).foregroundStyle(Theme.richText)
                Text(breadcrumb).font(.caption).foregroundStyle(Theme.textMuted)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if let cost = entry.record.cost {
                    Text(cost, format: .currency(code: "USD"))
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                if let datePerformed {
                    Text(datePerformed, style: .date)
                        .font(.caption)
                        .foregroundStyle(Theme.textMuted)
                }
            }
        }
        .padding(.vertical, 8)
    }
}

struct ContractorFormSheet: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    let existing: Contractor?

    @State private var name: String
    @State private var company: String
    @State private var phone: String
    @State private var email: String
    @State private var specialty: String
    @State private var notes: String

    init(existing: Contractor?) {
        self.existing = existing
        _name = State(initialValue: existing?.name ?? "")
        _company = State(initialValue: existing?.company ?? "")
        _phone = State(initialValue: existing?.phone ?? "")
        _email = State(initialValue: existing?.email ?? "")
        _specialty = State(initialValue: existing?.specialty ?? "")
        _notes = State(initialValue: existing?.notes ?? "")
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !company.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(existing == nil ? "New Contractor" : "Edit Contractor")
                .font(.headline)
                .foregroundStyle(Theme.textHeading)
                .padding([.horizontal, .top])
                .padding(.bottom, 4)

            Text("Provide a name, a company, or both.")
                .font(.caption)
                .foregroundStyle(Theme.textMuted)
                .padding(.horizontal)

            Form {
                Section {
                    TextField("Name", text: $name)
                    TextField("Company", text: $company)
                    TextField("Phone", text: $phone)
                    TextField("Email", text: $email)
                    TextField("Specialty", text: $specialty)
                }

                Section("Notes") {
                    TextEditor(text: $notes)
                        .frame(minHeight: 100)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.border))
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(.oldAppGhost)
                Button(existing == nil ? "Add" : "Save", action: save)
                    .buttonStyle(.oldAppPrimary)
                    .disabled(!canSave)
            }
            .padding()
        }
        .frame(width: 420, height: 500)
    }

    private func save() {
        guard canSave else { return }
        if let existing {
            appModel.updateContractor(
                id: existing.id, name: name, company: company, phone: phone, email: email,
                specialty: specialty, notes: notes
            )
        } else {
            appModel.addContractor(name: name, company: company, phone: phone, email: email, specialty: specialty, notes: notes)
        }
        dismiss()
    }
}

import GRDB

/// Calls `onChange` after every committed change to the tables Reminders
/// sync reads from — tasks and service records, plus the systems, items and
/// services whose deletes cascade into them — so the app can sync without
/// each save method having to remember to.
///
/// `onChange` runs on the database's writer queue; hop to the main actor
/// before touching app state.
public final class SyncedTablesObservation {
    private var cancellable: AnyDatabaseCancellable?

    public init(database: AppDatabase, onChange: @escaping @Sendable () -> Void) {
        let observation = DatabaseRegionObservation(
            tracking: Table("tasks"), Table("service_records"), Table("systems"), Table("items"), Table("services")
        )
        cancellable = observation.start(in: database.dbQueue, onError: { _ in }, onChange: { _ in onChange() })
    }

    public func cancel() {
        cancellable?.cancel()
        cancellable = nil
    }

    deinit {
        cancellable?.cancel()
    }
}

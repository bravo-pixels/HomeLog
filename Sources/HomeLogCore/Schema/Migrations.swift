import GRDB

/// Schema ported from the Next.js app's `lib/db.ts`, targeting the *converged*
/// shape after all of that file's incremental `ALTER TABLE` migrations —
/// there's no existing local database to carry forward, so this starts at the
/// final state directly rather than replaying history.
///
/// Deliberately excludes `push_subscriptions`: web-push has no native-app
/// equivalent (see UserNotifications-based reminders instead).
public enum Migrations {
    public static func migrator() -> DatabaseMigrator {
        var migrator = DatabaseMigrator()

        migrator.registerMigration("v1_initial_schema") { db in
            try db.execute(sql: """
                CREATE TABLE homes (
                  id TEXT PRIMARY KEY,
                  name TEXT NOT NULL,
                  address TEXT,
                  year_built INTEGER,
                  notes TEXT,
                  created_at TEXT NOT NULL DEFAULT (datetime('now')),
                  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
                );

                CREATE TABLE systems (
                  id TEXT PRIMARY KEY,
                  name TEXT NOT NULL,
                  description TEXT,
                  notes TEXT,
                  home_id TEXT NOT NULL REFERENCES homes(id) ON DELETE CASCADE,
                  created_at TEXT NOT NULL DEFAULT (datetime('now')),
                  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
                );

                CREATE TABLE items (
                  id TEXT PRIMARY KEY,
                  name TEXT NOT NULL,
                  make TEXT,
                  model TEXT,
                  serial_number TEXT,
                  install_date TEXT,
                  notes TEXT,
                  cost REAL,
                  system_id TEXT NOT NULL REFERENCES systems(id) ON DELETE CASCADE,
                  created_at TEXT NOT NULL DEFAULT (datetime('now')),
                  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
                );

                CREATE TABLE contractors (
                  id TEXT PRIMARY KEY,
                  name TEXT,
                  company TEXT,
                  phone TEXT,
                  email TEXT,
                  specialty TEXT,
                  notes TEXT,
                  created_at TEXT NOT NULL DEFAULT (datetime('now')),
                  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
                );

                CREATE TABLE services (
                  id TEXT PRIMARY KEY,
                  name TEXT NOT NULL,
                  description TEXT,
                  contractor_id TEXT REFERENCES contractors(id),
                  notes TEXT,
                  system_id TEXT NOT NULL REFERENCES systems(id) ON DELETE CASCADE,
                  created_at TEXT NOT NULL DEFAULT (datetime('now')),
                  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
                );

                CREATE TABLE service_records (
                  id TEXT PRIMARY KEY,
                  title TEXT NOT NULL,
                  description TEXT,
                  date_performed TEXT NOT NULL,
                  cost REAL,
                  contractor_id TEXT REFERENCES contractors(id),
                  item_id TEXT REFERENCES items(id) ON DELETE CASCADE,
                  system_id TEXT REFERENCES systems(id),
                  service_id TEXT REFERENCES services(id) ON DELETE CASCADE,
                  next_due_date TEXT,
                  repeat_interval TEXT,
                  record_type TEXT NOT NULL DEFAULT 'service',
                  created_at TEXT NOT NULL DEFAULT (datetime('now')),
                  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
                );

                CREATE TABLE tasks (
                  id TEXT PRIMARY KEY,
                  title TEXT NOT NULL,
                  description TEXT,
                  due_date TEXT,
                  repeat_interval TEXT,
                  repeat_anchor TEXT,
                  repeat_end TEXT,
                  status TEXT NOT NULL DEFAULT 'upcoming',
                  cost REAL,
                  contractor_id TEXT REFERENCES contractors(id),
                  system_id TEXT NOT NULL REFERENCES systems(id) ON DELETE CASCADE,
                  item_id TEXT REFERENCES items(id) ON DELETE CASCADE,
                  service_id TEXT REFERENCES services(id) ON DELETE CASCADE,
                  reminder_sent INTEGER NOT NULL DEFAULT 0,
                  caldav_sequence INTEGER NOT NULL DEFAULT 0,
                  created_at TEXT NOT NULL DEFAULT (datetime('now')),
                  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
                );

                CREATE TABLE receipts (
                  id TEXT PRIMARY KEY,
                  filename TEXT NOT NULL,
                  original_name TEXT NOT NULL,
                  mime_type TEXT NOT NULL,
                  size INTEGER NOT NULL,
                  service_record_id TEXT REFERENCES service_records(id) ON DELETE CASCADE,
                  created_at TEXT NOT NULL DEFAULT (datetime('now'))
                );

                CREATE TABLE attachments (
                  id TEXT PRIMARY KEY,
                  receipt_id TEXT NOT NULL REFERENCES receipts(id) ON DELETE CASCADE,
                  item_id TEXT REFERENCES items(id) ON DELETE CASCADE,
                  service_record_id TEXT REFERENCES service_records(id) ON DELETE CASCADE,
                  task_id TEXT REFERENCES tasks(id) ON DELETE CASCADE,
                  service_id TEXT REFERENCES services(id) ON DELETE CASCADE,
                  created_at TEXT NOT NULL DEFAULT (datetime('now'))
                );

                CREATE TABLE settings (
                  key TEXT PRIMARY KEY,
                  value TEXT NOT NULL
                );
                """)
        }

        // Added after the initial release, so it's a separate named
        // migration rather than folded into v1 — GRDB tracks applied
        // migrations by name and only ever runs each one once per database,
        // so editing v1's SQL in place would silently no-op against any
        // database that already migrated past it (including the real one in
        // use once this ships).
        migrator.registerMigration("v2_add_system_icon") { db in
            try db.execute(sql: "ALTER TABLE systems ADD COLUMN icon TEXT")
        }

        // Adds ON DELETE rules the reference schema never had, so deleting a
        // contractor keeps history (contractor_id → NULL) and deleting a
        // system also deletes records attached only at the system level.
        // Without them both deletes fail with foreign_keys = ON.
        //
        // SQLite can't alter a foreign key in place, so each table is
        // rebuilt with GRDB's documented recreate-table sequence (create
        // new_X, copy, drop X, rename). It relies on the default
        // `.deferred` foreign key checks: GRDB turns foreign_keys OFF around
        // the migration's transaction — so dropping service_records doesn't
        // cascade into receipts/attachments — then runs checkForeignKeys()
        // before committing. `.immediate` would be wrong here. Columns are
        // listed explicitly so a mismatch fails instead of shifting data.
        // None of these tables has indexes (beyond the primary key's
        // automatic one), triggers, or views to recreate.
        migrator.registerMigration("v3_delete_rules") { db in
            try db.execute(sql: """
                CREATE TABLE new_services (
                  id TEXT PRIMARY KEY,
                  name TEXT NOT NULL,
                  description TEXT,
                  contractor_id TEXT REFERENCES contractors(id) ON DELETE SET NULL,
                  notes TEXT,
                  system_id TEXT NOT NULL REFERENCES systems(id) ON DELETE CASCADE,
                  created_at TEXT NOT NULL DEFAULT (datetime('now')),
                  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
                );
                INSERT INTO new_services
                  (id, name, description, contractor_id, notes, system_id, created_at, updated_at)
                  SELECT id, name, description, contractor_id, notes, system_id, created_at, updated_at
                  FROM services;
                DROP TABLE services;
                ALTER TABLE new_services RENAME TO services;

                CREATE TABLE new_service_records (
                  id TEXT PRIMARY KEY,
                  title TEXT NOT NULL,
                  description TEXT,
                  date_performed TEXT NOT NULL,
                  cost REAL,
                  contractor_id TEXT REFERENCES contractors(id) ON DELETE SET NULL,
                  item_id TEXT REFERENCES items(id) ON DELETE CASCADE,
                  system_id TEXT REFERENCES systems(id) ON DELETE CASCADE,
                  service_id TEXT REFERENCES services(id) ON DELETE CASCADE,
                  next_due_date TEXT,
                  repeat_interval TEXT,
                  record_type TEXT NOT NULL DEFAULT 'service',
                  created_at TEXT NOT NULL DEFAULT (datetime('now')),
                  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
                );
                INSERT INTO new_service_records
                  (id, title, description, date_performed, cost, contractor_id, item_id, system_id,
                   service_id, next_due_date, repeat_interval, record_type, created_at, updated_at)
                  SELECT id, title, description, date_performed, cost, contractor_id, item_id, system_id,
                   service_id, next_due_date, repeat_interval, record_type, created_at, updated_at
                  FROM service_records;
                DROP TABLE service_records;
                ALTER TABLE new_service_records RENAME TO service_records;

                CREATE TABLE new_tasks (
                  id TEXT PRIMARY KEY,
                  title TEXT NOT NULL,
                  description TEXT,
                  due_date TEXT,
                  repeat_interval TEXT,
                  repeat_anchor TEXT,
                  repeat_end TEXT,
                  status TEXT NOT NULL DEFAULT 'upcoming',
                  cost REAL,
                  contractor_id TEXT REFERENCES contractors(id) ON DELETE SET NULL,
                  system_id TEXT NOT NULL REFERENCES systems(id) ON DELETE CASCADE,
                  item_id TEXT REFERENCES items(id) ON DELETE CASCADE,
                  service_id TEXT REFERENCES services(id) ON DELETE CASCADE,
                  reminder_sent INTEGER NOT NULL DEFAULT 0,
                  caldav_sequence INTEGER NOT NULL DEFAULT 0,
                  created_at TEXT NOT NULL DEFAULT (datetime('now')),
                  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
                );
                INSERT INTO new_tasks
                  (id, title, description, due_date, repeat_interval, repeat_anchor, repeat_end, status,
                   cost, contractor_id, system_id, item_id, service_id, reminder_sent, caldav_sequence,
                   created_at, updated_at)
                  SELECT id, title, description, due_date, repeat_interval, repeat_anchor, repeat_end, status,
                   cost, contractor_id, system_id, item_id, service_id, reminder_sent, caldav_sequence,
                   created_at, updated_at
                  FROM tasks;
                DROP TABLE tasks;
                ALTER TABLE new_tasks RENAME TO tasks;
                """)
        }

        // CalDAV and email are retired in favor of Apple Reminders sync
        // (docs/plans/reminders-sync.md). Removes the reference's CalDAV/SMTP
        // settings — including passwords stored in plain text — keeping the
        // reminder lead time under its new key, and drops the CalDAV
        // sequence column.
        migrator.registerMigration("v4_retire_caldav") { db in
            // Zero the deleted rows' bytes in the file too, so the passwords
            // don't linger in free pages.
            try db.execute(sql: "PRAGMA secure_delete = ON")
            try db.execute(sql: """
                INSERT OR IGNORE INTO settings (key, value)
                  SELECT 'reminder_lead_days', value FROM settings WHERE key = 'caldav_reminder_days';
                DELETE FROM settings WHERE key IN (
                  'caldav_url', 'caldav_username', 'caldav_password', 'caldav_reminder_days', 'caldav_timezone',
                  'smtp_host', 'smtp_port', 'smtp_user', 'smtp_pass', 'smtp_from', 'notification_email'
                );
                ALTER TABLE tasks DROP COLUMN caldav_sequence;
                """)
        }

        return migrator
    }
}

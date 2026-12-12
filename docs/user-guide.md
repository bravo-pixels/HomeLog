# HomeLog User Guide

HomeLog keeps track of everything it takes to look after a home: the
systems it's made of, the items and services in each, the tasks that keep
them running, what was done and when, what it cost, and who did it.

Everything stays on your Mac, in a folder you choose. HomeLog makes no
network connections.

![The HomeLog Dashboard](images/dashboard.png)

<details>
<summary>▶︎ Show a 40-second tour</summary>

![A 40-second tour: checking off a task, a system and an item, search, and Spending](images/tour.gif)

</details>

## Contents

- [Getting started](#getting-started)
- [How HomeLog is organized](#how-homelog-is-organized)
- [Dashboard](#dashboard)
- [Systems](#systems)
- [Items](#items)
- [Services](#services)
- [Tasks](#tasks)
- [Repeating tasks and services](#repeating-tasks-and-services)
- [Service records](#service-records)
- [Spending](#spending)
- [Contractors](#contractors)
- [Attachments](#attachments)
- [Search and Quick Add](#search-and-quick-add)
- [Settings](#settings)
- [Using HomeLog on more than one Mac](#using-homelog-on-more-than-one-mac)
- [Backups and recovering data](#backups-and-recovering-data)

## Getting started

The first time you open HomeLog, it asks you to **Choose a Database
Folder**. HomeLog keeps its data there as a single file, `homelog.sqlite`,
plus an `attachments` folder for any files you attach.

- To use HomeLog on one Mac only, any folder will do. For example, a
  "HomeLog" folder in Documents.
- To use it on more than one Mac, pick a folder in iCloud Drive or Dropbox.
  See [Using HomeLog on more than one Mac](#using-homelog-on-more-than-one-mac).

HomeLog remembers the folder and opens it automatically from then on.

Start by adding a system, such as HVAC, Plumbing or Roof. Everything else
hangs off systems.

## How HomeLog is organized

| Thing | What it is | Example |
|---|---|---|
| **System** | A major part of the home | HVAC, Plumbing, Roof, Yard |
| **Item** | A physical thing in a system | Furnace, water heater, sump pump |
| **Service** | Recurring work done on a system | Lawn care, pest control, chimney sweep |
| **Task** | Something to do, with a due date | Replace the furnace filter |
| **Service record** | Something that was done, with a date | Water heater flushed by Acme Plumbing |
| **Contractor** | A person or company who does work | Acme Plumbing |

Items, services, tasks and records all belong to a system. Tasks and
records can also be tied to one specific item or service, or apply to the
whole system.

Use the sidebar to move between the main pages. Click anything in a list
to open its detail page. Use the breadcrumb at the top of a detail page to
go back.

## Dashboard

The Dashboard is the overview of your home:

- **Overdue** lists tasks and service records whose due date has passed.
- **Due in 30 days** lists what's coming up next.
- **Recent Records** lists the latest work that was done.
- **Spent this year** shows the year's total.
- **Systems Overview** shows each system with its number of items,
  services and open tasks.
- Two charts show **Spending by Month** and **Spending by System (This
  Year)**.

Click a tile, or its **View all**, to jump to the full list.

![The Dashboard's spending charts and recent records, in dark mode](images/dashboard-dark.png)

## Systems

The **Systems** page lists every system. Use **Add System** to create one:
give it a name, an optional description and notes, and pick an icon.

A system's detail page has four tabs:

- **Tasks**: open tasks for the system and everything in it.
- **Items**: the things in this system.
- **Services**: recurring services for this system.
- **Records**: every service record for the system, its items and its
  services.

Use **Edit** to change the system. **Delete** removes the system *and
everything under it*: its items, services, tasks and records. HomeLog
tells you how much will be deleted before you confirm. This can't be
undone, other than by [restoring a snapshot](#backups-and-recovering-data).

![A system's detail page, showing its upcoming tasks](images/system-detail.png)

## Items

An item is a physical thing in a system. It can have a make, model, serial
number, install date, purchase cost and notes. The purchase cost counts
towards [Spending](#spending).

Add items from a system's **Items** tab. The global **Items** page lists
every item across all systems.

An item's detail page shows its tasks and its service records. From there
you can **Add Task** or **Log Service** for that item directly.

![An item's detail page](images/item-detail.png)

## Services

A service is recurring work on a system, such as lawn care or pest
control. It can have a description, a contractor and notes.

Add services from a system's **Services** tab. The global **Services**
page lists them all. As with items, a service's detail page has **Add
Task** and **Log Service**.

## Tasks

A task is something that needs doing. It has a title, a due date (and an
optional time), and can have:

- a **Repeat** rule (see [Repeating tasks and
  services](#repeating-tasks-and-services)),
- a **contractor**,
- a **cost**,
- **notes**.

Attach a task to a specific item or service, or leave it system-wide.

The **Tasks** page shows every task and every upcoming service due date,
with filters for **All**, **Overdue**, **Upcoming** and **Done**.

![The Tasks page, showing upcoming tasks](images/tasks.png)

Check a task's box to **mark it complete**. If the task repeats, HomeLog
creates the next one with the next due date. Unchecking a completed task
undoes the completion, and removes the next occurrence if you haven't
changed it yet.

A completed task with a cost counts towards [Spending](#spending).

## Repeating tasks and services

Tasks and service records can repeat. The **Repeat** menu offers common
choices (daily, weekly, every 2 weeks, monthly, every 3 or 6 months,
annually, every 2 or 5 years). Choose **Custom** for more:

- **Fixed interval**: every N days, weeks, months or years.
- **Specific day of month**: such as the 15th, or the last day of the
  month.
- **Nth weekday of month**: such as the second Saturday.

Once something repeats, **End Repeat** sets when it stops: **Never**,
**After N occurrences**, or **On date**.

![Editing a task that repeats on the first Saturday of each month](images/task-edit.png)

## Service records

A service record is a log of work that was done. It has a title, the date
performed, an optional item or service, a contractor (or **None / DIY**),
a cost and notes. A record can be a **Service** or a **Purchase**.

Give a record a **Next due date**, with an optional repeat rule, and it
shows up on the Dashboard and the Tasks page when it's due. It's a handy
way to track "every year after the last inspection" style work without a
separate task.

The **Records** page lists all records and the **Total logged**. Add
records with **Add Record**, from a system's Records tab, or with **Log
Service** on an item or service.

## Spending

The **Spending** page collects every cost in one place:

- service records with a cost,
- completed tasks with a cost,
- item purchase costs.

The totals for **This Year** and **All Time** are at the top. Filter the
list by type (**All**, **Service records**, **Tasks**, **Purchases**), or
search it. **Log Expense** records a new expense.

![The Spending page](images/spending.png)

## Contractors

The **Contractors** page keeps the people and companies who work on your
home: name, company, specialty, phone, email and notes. Each contractor
needs a name, a company, or both.

Deleting a contractor keeps the history: tasks, services and records that
named them stay, without a contractor.

![The Contractors page, in dark mode](images/contractors.png)

## Attachments

Records, tasks, items and services can have attachments, such as
receipts, manuals, warranty cards or photos. Use **Add** on the
**Attachments** card of a detail page. A file attached to a record can also
be shown on its item's or service's attachments.

Attached files are copied into the `attachments` folder next to the
database, so they sync along with it.

Removing an attachment, or deleting something that had attachments, moves
the files that are no longer used to the macOS **Trash**, under their
original names. Nothing is deleted outright, so you can still put a file
back from the Trash.

## Search and Quick Add

The **Search everything…** bar at the top finds systems, items, services,
tasks and service records as you type. Click a result to open it.

The **Add New** menu adds a task, service record, item, service,
contractor or expense from anywhere in the app.

Most pages also have a **Filter…** field that narrows the list on that
page.

## Settings

Open Settings from the **HomeLog** menu, or press ⌘,.

- **Appearance**: System, Light or Dark.
- **Export data**: **Download CSV…** saves your service records, tasks
  and contractor details as one CSV file, ready to open in a spreadsheet
  or keep as a backup.
- **Apple Reminders**: see below.

<img src="images/settings.png" alt="The Settings window" width="420">

### Apple Reminders

Turn on **Sync with Reminders** to add your upcoming tasks and due
services to a "HomeLog" list in Reminders. Reminders shows them on your
iPhone, iPad and Apple Watch too.

- Choose when to be alerted: on the due date, or a number of days before.
- If you have more than one Reminders account (iCloud and another, say),
  choose which one to use. Switching accounts leaves the list in the old
  account as it is.
- **Checking off a task in Reminders marks it done in HomeLog** the next
  time HomeLog syncs. Syncing happens automatically when you change
  something, when HomeLog comes to the front, and when Reminders changes.
  **Sync Now** syncs straight away.
- Repeating tasks show a "↻" before their title and a "Repeats: …" line in
  their notes. HomeLog creates the next occurrence itself when you complete
  one.

The first time, macOS asks whether HomeLog may access Reminders. If you
said no, use **Open Privacy Settings…** to change it.

## Using HomeLog on more than one Mac

Put the database folder in iCloud Drive or Dropbox, then choose the same
folder in HomeLog on each Mac.

**Use HomeLog on one Mac at a time.** File syncing has no real locking, so
two Macs writing at the same moment can produce two versions of the file.
To help, HomeLog:

- shows **"Possibly also open on …"** when another Mac seems to have the
  database open. Quit HomeLog there first, then wait for syncing to
  finish.
- reports **conflicted copy** files that iCloud Drive or Dropbox left in
  the folder. Check which copy has the data you want before deleting
  anything.

## Backups and recovering data

Every time HomeLog opens the database, it saves a snapshot copy on this
Mac, in:

```
~/Library/Containers/com.bravopixels.homelog/Data/Library/Application Support/HomeLog/Snapshots/
```

It keeps the 5 newest snapshots, plus one per day for the last 30 days.

To go back to a snapshot:

1. Quit HomeLog.
2. Move `homelog.sqlite` out of your database folder, somewhere safe.
3. Copy the snapshot you want into the folder and rename it
   `homelog.sqlite`.
4. Open HomeLog.

For a copy you can read anywhere, use **Export data** in Settings.

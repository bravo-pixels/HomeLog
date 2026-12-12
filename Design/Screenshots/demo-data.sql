-- Demo data for README and user-guide screenshots.
--
-- Load into a database HomeLog has already created and migrated (open an
-- empty folder in HomeLog Dev, then quit it):
--
--   sqlite3 Design/Screenshots/DemoHome/homelog.sqlite < Design/Screenshots/demo-data.sql
--
-- Never run this against a real database. Dates are relative to the day it
-- runs, so the Dashboard always has something overdue, something due soon,
-- and a year of history. Everyone and everything here is made up; phone
-- numbers use 555-01xx and emails use example.com.

PRAGMA foreign_keys = ON;
BEGIN;

INSERT INTO homes (id, name) VALUES ('demo-home', 'My Home');

-- Systems --------------------------------------------------------------------
INSERT INTO systems (id, name, description, notes, icon, home_id) VALUES
  ('sys-hvac',  'HVAC',       'Heating, cooling and ventilation', 'Filters are 16x25x1. Spare filters on the shelf above the furnace.', 'wind',        'demo-home'),
  ('sys-plumb', 'Plumbing',   'Water supply, drains and water heater', 'Main shut-off is in the basement, behind the laundry sink.', 'drop.fill',   'demo-home'),
  ('sys-roof',  'Roof & Gutters', 'Asphalt shingles, installed 2015', NULL,                                                  'house.fill',  'demo-home'),
  ('sys-elec',  'Electrical', '200 A panel, garage', 'Panel directory updated last spring.',                                  'bolt.fill',   'demo-home'),
  ('sys-yard',  'Yard',       'Lawn, irrigation and trees', NULL,                                                             'leaf.fill',   'demo-home'),
  ('sys-kitch', 'Kitchen',    'Appliances', NULL,                                                                             'flame.fill',  'demo-home');

-- Contractors ------------------------------------------------------------------
INSERT INTO contractors (id, name, company, phone, email, specialty, notes) VALUES
  ('con-north', 'Dana Whitfield', 'Northside Heating & Air', '(555) 010-2231', 'service@northside.example.com', 'HVAC',       'Ask for Dana. Annual maintenance plan.'),
  ('con-pipe',  'Marco Reyes',    'Reyes Plumbing',          '(555) 010-4410', 'marco@reyesplumbing.example.com', 'Plumbing', NULL),
  ('con-green', NULL,             'Greenleaf Lawn Co.',      '(555) 010-7782', 'hello@greenleaf.example.com',   'Lawn care',  'Mows every other Thursday, April–October.'),
  ('con-spark', 'Priya Nair',     'Bright Spark Electric',   '(555) 010-3390', NULL,                            'Electrician', NULL),
  ('con-bug',   NULL,             'Shield Pest Control',     '(555) 010-5521', 'office@shieldpest.example.com', 'Pest control', NULL),
  ('con-top',   'Sam Okafor',     'Topline Roofing',         '(555) 010-6604', 'sam@topline.example.com',       'Roofing',    'Did the 2015 roof. Warranty through 2040.');

-- Items ----------------------------------------------------------------------------
INSERT INTO items (id, name, make, model, serial_number, install_date, cost, notes, system_id) VALUES
  ('item-furnace', 'Furnace',          'Carrier',    'Infinity 59TN6',  'CA2318-44721', '2019-10-14', 4850,  'Two-stage, 96% AFUE.', 'sys-hvac'),
  ('item-ac',      'Air Conditioner',  'Carrier',    'Comfort 24ACC6',  'CA2319-10388', '2019-10-14', 3900,  NULL,                   'sys-hvac'),
  ('item-humid',   'Whole-House Humidifier', 'Aprilaire', '600',        NULL,           '2021-11-02', 420,   'Water panel #35.',     'sys-hvac'),
  ('item-wh',      'Water Heater',     'Rheem',      'Performance 50 gal', 'RH1121-0093', '2016-03-08', 1150, 'Gas, 50 gallon.',     'sys-plumb'),
  ('item-softener','Water Softener',   'Culligan',   'HE 1.25',         NULL,           date('now','localtime','-140 days'), 1680, 'Salt: about one bag a month.', 'sys-plumb'),
  ('item-sump',    'Sump Pump',        'Zoeller',    'M53',             NULL,           '2018-05-21', 260,   NULL,                   'sys-plumb'),
  ('item-panel',   'Electrical Panel', 'Square D',   'QO 200A',         NULL,           '2015-06-30', NULL,  NULL,                   'sys-elec'),
  ('item-smoke',   'Smoke & CO Detectors', 'First Alert', 'SCO5CN',     NULL,           '2022-01-15', 210,   'Six units, hard-wired.', 'sys-elec'),
  ('item-sprink',  'Sprinkler Controller', 'Rain Bird', 'ESP-TM2',      NULL,           '2020-04-11', 140,   'Zones 1–6.',           'sys-yard'),
  ('item-fridge',  'Refrigerator',     'LG',         'LRMVS3006S',      'LG8841-20021', date('now','localtime','-75 days'), 2299, NULL, 'sys-kitch'),
  ('item-dish',    'Dishwasher',       'Bosch',      '500 Series',      NULL,           '2020-08-03', 849,   NULL,                   'sys-kitch');

-- Services -------------------------------------------------------------------------
INSERT INTO services (id, name, description, contractor_id, notes, system_id) VALUES
  ('svc-hvac',  'HVAC Maintenance Plan', 'Spring cooling and fall heating tune-ups', 'con-north', NULL, 'sys-hvac'),
  ('svc-lawn',  'Lawn Care',      'Mowing, fertilizing and aeration',       'con-green', NULL, 'sys-yard'),
  ('svc-pest',  'Pest Control',   'Quarterly exterior treatment',           'con-bug',   NULL, 'sys-yard'),
  ('svc-gutter','Gutter Cleaning','Spring and fall',                        'con-top',   NULL, 'sys-roof');

-- Tasks: open ------------------------------------------------------------------------
INSERT INTO tasks (id, title, description, due_date, repeat_interval, repeat_end, status, cost, contractor_id, system_id, item_id, service_id) VALUES
  ('task-filter',   'Replace furnace filter', '16x25x1 MERV 11.', date('now','localtime','-6 days'),  '3-months', NULL, 'upcoming', NULL, NULL, 'sys-hvac', 'item-furnace', NULL),
  ('task-smoke',    'Test smoke and CO detectors', NULL,        date('now','localtime','-2 days'),  '6-months', NULL, 'upcoming', NULL, NULL, 'sys-elec', 'item-smoke', NULL),
  ('task-salt',     'Add softener salt', NULL,                  date('now','localtime','+4 days'),  '1-months', NULL, 'upcoming', NULL, NULL, 'sys-plumb', 'item-softener', NULL),
  ('task-flush',    'Flush water heater', 'Drain until the water runs clear.', date('now','localtime','+12 days'), '1-years', NULL, 'upcoming', NULL, NULL, 'sys-plumb', 'item-wh', NULL),
  ('task-sump',     'Test sump pump', 'Pour a bucket of water into the pit.', date('now','localtime','+19 days'), 'monthly-nth-1-6', NULL, 'upcoming', NULL, NULL, 'sys-plumb', 'item-sump', NULL),
  ('task-coils',    'Clean refrigerator coils', NULL,           date('now','localtime','+26 days'), '6-months', NULL, 'upcoming', NULL, NULL, 'sys-kitch', 'item-fridge', NULL),
  ('task-sprinkoff','Winterize sprinklers', 'Blow out zones 1–6 before the first freeze.', date('now','localtime','+45 days') || 'T09:00', '1-years', NULL, 'upcoming', 95, 'con-green', 'sys-yard', 'item-sprink', NULL),
  ('task-roofinsp', 'Roof inspection', NULL,                    date('now','localtime','+70 days'), '2-years', NULL, 'upcoming', NULL, 'con-top', 'sys-roof', NULL, NULL),
  ('task-dishfilt', 'Clean dishwasher filter', NULL,            date('now','localtime','+9 days'),  'monthly-day-last', 'count-12', 'upcoming', NULL, NULL, 'sys-kitch', 'item-dish', NULL),
  ('task-panel',    'Label new circuits in panel', NULL,        date('now','localtime','+33 days'), NULL, NULL, 'upcoming', NULL, NULL, 'sys-elec', 'item-panel', NULL);

-- Tasks: done (these count towards Spending when they have a cost) ----------------
INSERT INTO tasks (id, title, description, due_date, repeat_interval, status, cost, contractor_id, system_id, item_id, service_id) VALUES
  ('task-filter-prev', 'Replace furnace filter', '16x25x1 MERV 11.', date('now','localtime','-98 days'), '3-months', 'done', 24,  NULL, 'sys-hvac', 'item-furnace', NULL),
  ('task-humidpad',    'Replace humidifier pad', NULL,              date('now','localtime','-40 days'), '1-years',  'done', 32,  NULL, 'sys-hvac', 'item-humid', NULL),
  ('task-outlet',      'Replace garage GFCI outlet', NULL,          date('now','localtime','-150 days'), NULL,      'done', 185, 'con-spark', 'sys-elec', NULL, NULL),
  ('task-salt-prev',   'Add softener salt', NULL,                   date('now','localtime','-26 days'), '1-months', 'done', 18,  NULL, 'sys-plumb', 'item-softener', NULL);

-- Service records ------------------------------------------------------------------
INSERT INTO service_records (id, title, description, date_performed, cost, contractor_id, item_id, system_id, service_id, next_due_date, repeat_interval, record_type) VALUES
  ('rec-fall',     'Fall heating tune-up', 'Cleaned burners, replaced igniter. System in good shape.', date('now','localtime','-21 days'),  189, 'con-north', 'item-furnace', 'sys-hvac', 'svc-hvac', date('now','localtime','+160 days'), '6-months', 'service'),
  ('rec-spring',   'Spring cooling tune-up', 'Topped up refrigerant; coil cleaned.', date('now','localtime','-200 days'), 189, 'con-north', 'item-ac', 'sys-hvac', 'svc-hvac', NULL, NULL, 'service'),
  ('rec-lawn-fall','Aeration and overseeding', NULL,                             date('now','localtime','-55 days'),  240, 'con-green', NULL, 'sys-yard', 'svc-lawn', NULL, NULL, 'service'),
  ('rec-lawn-fert','Fertilizer, round 3', NULL,                                  date('now','localtime','-110 days'), 85,  'con-green', NULL, 'sys-yard', 'svc-lawn', NULL, NULL, 'service'),
  ('rec-pest',     'Quarterly exterior treatment', NULL,                         date('now','localtime','-95 days'),  135, 'con-bug', NULL, 'sys-yard', 'svc-pest', date('now','localtime','-5 days'), '3-months', 'service'),
  ('rec-gutter',   'Gutter cleaning', 'Cleared downspout on the north side.',    date('now','localtime','-180 days'), 175, 'con-top', NULL, 'sys-roof', 'svc-gutter', date('now','localtime','+15 days'), '6-months', 'service'),
  ('rec-valve',    'Replaced water heater anode rod', NULL,                      date('now','localtime','-130 days'), 210, 'con-pipe', 'item-wh', 'sys-plumb', NULL, NULL, NULL, 'service'),
  ('rec-leak',     'Fixed leak under kitchen sink', 'New P-trap and supply lines.', date('now','localtime','-260 days'), 165, 'con-pipe', NULL, 'sys-plumb', NULL, NULL, NULL, 'service'),
  ('rec-roofrep',  'Replaced flashing around chimney', NULL,                     date('now','localtime','-300 days'), 640, 'con-top', NULL, 'sys-roof', NULL, NULL, NULL, 'service'),
  ('rec-panel',    'Added EV charger circuit', '50 A, garage.',                  date('now','localtime','-240 days'), 1150, 'con-spark', 'item-panel', 'sys-elec', NULL, NULL, NULL, 'service'),
  ('rec-hose',     'Garden hoses and nozzles', NULL,                             date('now','localtime','-170 days'), 64,  NULL, NULL, 'sys-yard', NULL, NULL, NULL, 'purchase'),
  ('rec-dishfix',  'Replaced dishwasher drain pump', 'DIY, part from the manufacturer.', date('now','localtime','-35 days'), 78, NULL, 'item-dish', 'sys-kitch', NULL, NULL, NULL, 'service');

-- Reminders lead time, as the Settings screen stores it.
INSERT OR REPLACE INTO settings (key, value) VALUES ('reminder_lead_days', '1');

COMMIT;

# Demurrage & Detention Deadline Guard

Free time on a container quietly runs out, and demurrage (port) and detention (line) charges
pile up — nobody from the line rings to say so. This offline phone app records each
container's free time per bill of lading, counts the **last free day**, warns you in
**escalating steps** before charges start (through alarms in your phone's own calendar), and
when the invoice arrives, **logs a dispute** with your own count, grounds and evidence.

Explainer site: **https://sreenivas-sadhu-prabhakara.github.io/demurrage-detention-deadline-guard/** ·
part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/), open-source tools
for micro and small businesses in India and the Philippines.

## What it does

- **Clocks per container.** Each container (BL number, container number, size/type, line,
  port/CFS, import or export) carries one or more clocks: **demurrage**, **detention**, or a
  **combined D&D** free period. The start and end events are named for the direction — an
  import's detention runs from *gated out full* to *empty returned to depot*, an export's from
  *empty picked up* to *gated in full at port*.
- **Last free day, worked out.** Free days counted from the start date or from the next day,
  skipping any weekdays and declared holidays your terms exclude, across month and year ends.
- **Escalating status.** *On track → Plan the move → Urgent → Last free day → Charging*, with
  your own warning distances (default 5 and 2 days ahead). The home list puts the loudest
  container first and shows what is running up now and what tomorrow will add.
- **Slab tariffs, exact money.** Any number of day ranges at different daily rates, in INR, PHP
  or USD, counted in integer paise/centavos/cents. Totals are kept per currency and never added
  across currencies. Days beyond the tariff you entered are reported, not guessed.
- **Phone alerts.** For each running clock: first warning, urgent warning, last free day and
  first charged day, shared as an `.ics` file with an alarm on each event, so the phone's
  calendar rings even with this app closed.
- **One event, two clocks.** Recording an import's gate-out also starts its detention clock;
  an export's gate-in also starts its port demurrage clock.
- **What-if.** Pick a date and see the bill if the box moved that day.
- **Disputes.** Log an invoice against a clock; the app shows its count beside the amount
  billed. Tick grounds, list evidence by reference (EIR, gate pass, DO, tariff, emails), keep a
  dated history, record the outcome and what it saved, and draft a plain dispute letter.
- **CSV export** of every clock (counted as of today) and every dispute.
- **ISO 6346 check digit** on container numbers, to catch a mistyped number before it lands on
  a letter.

## Who it's for

Exporters and importers in India and the Philippines who handle their own container logistics —
or who use a CHA or customs broker but want their own eye on the clock — and who have paid a
detention bill they were sure was wrong but could not prove it.

## The named rules it implements

The app ships with **no tariff and no free-time figure built in**. Every number is entered by
the user from their own documents, because they differ by line, port, box type and negotiation,
and they change. **Check current rules** before relying on any figure.

| Rule / source | What the app does with it |
| --- | --- |
| Carrier detention tariff and free time (line tariff, bill of lading, delivery order, negotiated extension) | User enters free days, whether the start day counts, excluded weekdays/holidays, and day-range rate slabs per clock. The app counts; it does not supply the figures. |
| Port / terminal / CFS demurrage (storage) — in India, major ports' scale of rates framed under the **Major Port Authorities Act, 2021**; in the Philippines, tariffs at ports under the **Philippine Ports Authority (PPA)** | Same: entered per demurrage clock from the facility's current schedule. No rates are encoded. |
| India shipping-line charge guidelines | Not encoded — guidance changes. Reflect what applies to you in the free days and slabs, and cite it under the dispute grounds and note. |
| **ISO 6346** container numbering | Check-digit validation of container numbers. |
| **RFC 5545** iCalendar | The alert file format (all-day events with a display alarm, escaped and folded text). |

## Install and run

Flutter 3.44 or newer with Dart 3.12.

```sh
flutter pub get
flutter run                 # on a connected phone or emulator

flutter test                # counting, alerts, calendar, disputes, CSV, widget flows
flutter analyze
dart format --output=none --set-exit-if-changed .

flutter build apk --release # Android
flutter build ios --release # iOS, on a Mac with Xcode
```

### How the code is laid out

```
lib/
  domain/   pure Dart, no Flutter imports (a test enforces this)
    day.dart              calendar dates without time zones
    money.dart            integer minor units, INR/PHP/USD formatting, parsing typed amounts
    free_time.dart        last free day, slab charges, what-if, validation
    container_record.dart containers, clocks, event chaining, ISO 6346
    alerts.dart           escalation levels, status headlines, alert plan
    ics.dart              RFC 5545 calendar export
    dispute.dart          disputes, evidence, assessment, letter
    register.dart         the whole register, urgency order, summary, storage format
    export.dart           CSV
  data/     shared_preferences storage and the ChangeNotifier store
  ui/       screens
test/       unit tests per domain file + widget tests of the main flows
docs/       the explainer site published with GitHub Pages
```

Dependencies: `shared_preferences` (keep the register on the device) and `share_plus` (hand the
calendar file, letters and CSVs to the user's own apps). Nothing else at runtime.

## Where the data is stored

One JSON document on the device under the key `ddguard.register.v1`, via `shared_preferences`.
No account, no server, no sync, no analytics, and the app makes no network calls of its own.
The `web/` folder exists only so the UI can be driven in a browser during development; Flutter's
web engine fetches its fallback fonts from Google's font CDN, which phone builds do not do.

## Scope and accuracy — what it does NOT do

- **No tariffs or free-time figures built in.** Results are only as right as the free days,
  exclusions and rates you enter. The app's count is a check, not the line's or the port's.
- **After free time, every calendar day is charged.** Excluded weekdays and holidays only
  stretch the free period. Terms that also exclude days from the charged period will not match.
- **End event day is charged.** A box returned on day N after free time pays for day N, and a
  box returned on the last free day pays nothing. If your line counts differently, the count
  will differ.
- **No live data.** It does not read event dates from carriers, terminals or port community
  systems; you record discharge, gate-out, return, gate-in and loading.
- **Alerts go through your calendar, not push notifications.** If a date changes, share the
  calendar file again. Some calendar apps ignore alarms in imported files and apply their own
  default reminder; Google Calendar's import may do this.
- **No GST/VAT, exchange rates, container security deposits or per-diem pooling.** Amounts in
  different currencies are shown side by side, never converted.
- **Evidence is listed by reference**, not stored; the app does not keep photos or PDFs.
- **It does not send letters or judge disputes.** It drafts a letter for you to edit and send,
  and does not predict the outcome. Not legal advice.
- **No cloud sync, no backup.** The register lives on one phone; export the CSVs now and then.
- **English-only interface.**

MIT licensed.

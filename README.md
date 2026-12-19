# Quantum Construction: free offline construction company management

A management app for construction companies and contractors on Android and Windows, for one engineer or a company with several. It runs fully offline: clients, projects, site reports, quotations and invoices stay in a database on the phone, tablet or PC.

**Website:** https://quantum-billing-company.github.io/construction-manager/ · [Privacy policy](https://quantum-billing-company.github.io/construction-manager/privacy.html)

**Languages:** English and العربية (right-to-left), for the screens and for every printout.

## Features

- **Clients**
  - Company or individual clients with an automatic client number, commercial registration, VAT number (checked), national ID (with the check digit verified), contact person, address and a default retention percent.
  - One screen per client: projects, quotations, invoices, schedule and balance, with payments received on account.
  - Search by name, phone, client number, CR or VAT number.
- **Projects**
  - Automatic project code, client, site location, type (residential, commercial, industrial, infrastructure, renovation, fit-out, other), status (planning, active, on hold, completed, cancelled), project manager, start and end dates, contract value, building permit, scope and progress.
  - A warning when the progress is behind the plan for the dates, and days left to the end date.
  - One screen per project with its site reports, quotations, invoices, purchases and expenses, inspections and schedule, and a money card: contract, billed, paid, retention held, costs and profit.
  - Progress billing: invoice a percent of the contract in one step.
- **Daily site reports**
  - Weather, workers, engineers, equipment, working hours, temperature, concrete poured and progress, with work done, materials received, issues, safety notes, tomorrow's plan and the next visit.
  - Saving a report moves the project's progress and marks the site visit as done.
- **Quotations and bills of quantities**
  - Lines with description, unit, quantity, rate and a note, picked from the company's rate book or typed, with discount, validity date and terms.
  - Draft, sent, accepted or rejected. An accepted quotation becomes an invoice or starts a project.
  - Printed on A4 with the company's header, the client's details, the BOQ table, terms and signatures.
- **Tests and inspections:** request concrete, soil, steel and other tests and inspections, print the request, record passed or failed results and print them.
- **Schedule:** site visits, meetings, inspections, deliveries and handovers by engineer, project and time, with warnings when the engineer is already booked or outside working hours, and confirmations and reminders by WhatsApp or email.
- **One engineer or several**
  - With one engineer, nothing asks for one: everything goes to the company's engineer.
  - With several, each visit, report and invoice has its engineer, and the schedule and reports filter by engineer.
  - Staff have a role (engineer, supervisor, foreman, worker, accountant), discipline, licence number, daily rate, working days and hours, and a commission.
- **Billing**
  - Materials and services with stock for materials, discount, payment by cash, card, transfer or later, A4 invoice and 80 mm or 58 mm receipts with the logo, the same as Quantum POS.
  - Retention: each invoice holds back the client's or project's retention percent from what is due now. Releasing it at handover adds it to the client's balance.
- **Project costs:** materials invoiced, purchases from suppliers and subcontractors, expenses, and labour from the workers counted in site reports at the staff's daily rates, against the contract value.
- **Printouts on A4:** quotations, site reports, inspection requests and results, and a project statement for the client or with internal costs. Each can print in English from an Arabic app, or the other way round.
- **Saudi Arabia (ZATCA)**
  - Tax invoices with the QR code.
  - Phase 2 (Fatoora): connect the device with an OTP, each invoice is signed on the device and reported, and voiding a signed invoice issues a credit note, as in Quantum POS.
- **Reports** with PDF export: projects (contract, billed, cost, profit), engineers (visits, reports, revenue, commissions), clients, schedule (no-shows by engineer), inspections, retention held by project, and the financial, sales, tax, expense, purchase, balance and stock reports.
- **Expenses, purchases, suppliers and subcontractors**, linked to projects when you choose one.
- **Backup and restore** of the whole database to a single file.

## Windows

- **Install:** `quantum-construction-setup.exe` installs for the current user, with no admin prompt.
- **Data:** the database is in `%APPDATA%\QuantumConstruction`, never in the program folder. Upgrades keep it, and uninstalling asks before it deletes it.
- **Updates:** the app checks the latest GitHub release and offers the new version.
- `QUANTUM_CONSTRUCTION_DB` set to a file path makes the app use that database file instead, for example one on a shared drive.

## License

[PolyForm Shield 1.0.0](LICENSE), Copyright (c) 2026 Quantum Billing, LLC.

Bundled fonts are under the SIL Open Font License: [Cairo](assets/fonts/Cairo-OFL.txt) for body text and [Lalezar](assets/fonts/Lalezar-OFL.txt) for Arabic headings.

You can use the app for free, including to run a company or business. You may not sell it, or use its code to provide a product that competes with it.

Need branches, accounting or more users? See [Quantum Billing](https://www.quantum-billing.com/en), from the same team.

## Building

No local Flutter install is needed. The GitHub Actions workflows handle it:

- [`.github/workflows/android.yml`](.github/workflows/android.yml) runs `flutter create`, builds the APK and AAB and uploads them as artifacts. A `v*` tag publishes to Google Play when the Play key is set.
- [`.github/workflows/windows.yml`](.github/workflows/windows.yml) builds the Windows app, the zip and the Inno Setup installer ([`installer/quantum-construction.iss`](installer/quantum-construction.iss)), then checks that an upgrade and an uninstall keep the data.
- [`.github/workflows/zatca.yml`](.github/workflows/zatca.yml) runs the tests, including a live onboarding and reporting with ZATCA's developer portal.

To build locally instead (use `--platforms windows` for Windows):

```sh
flutter create --org com.quantumbilling --project-name construction_manager --platforms android .
flutter pub get
flutter run
```

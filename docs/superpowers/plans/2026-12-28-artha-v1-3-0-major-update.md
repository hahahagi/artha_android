# Artha v1.3.0 (Export Mutasi, Transaksi Rutin, & Deteksi Notifikasi) Implementation Plan

> **For agentic workers:** Gunakan alur eksekusi task-by-task secara berurutan per Wave pada branch `feat/v1.3.0` dengan siklus TDD (Red -> Green -> Refactor -> Commit). Langkah memakai format checkbox (`- [ ]`) untuk pelacakan progres.

**Goal:** Merilis pembaruan gabungan Artha `v1.3.0+7` (DB v4) yang menambahkan ekspor mutasi fleksibel (CSV & PDF), transaksi rutin bulanan, antrean verifikasi bersama (`PendingInbox`), dan deteksi notifikasi e-wallet/m-banking berbasis verifikasi pengguna sambil mempertahankan arsitektur 100% offline.

**Architecture:** Seluruh pekerjaan dibagi menjadi 3 Wave pada branch `feat/v1.3.0` untuk satu kali rilis publik `v1.3.0+7`. Wave 1 membangun ekspor mutasi Opsi A (Ringkas) di sisi Dart murni tanpa mengubah skema DB (tetap DB v3). Wave 2 menaikkan skema Drift ke DB v4 dengan tabel `RecurringRules` (bulanan, _catch-up_ bulan berjalan) dan `PendingTransactions` yang mendukung verifikasi sebagai `income`, `expense`, maupun `transfer`. Wave 3 menambahkan `NotificationListenerService` Kotlin native dengan buffer file offline (`pending_notif_queue.jsonl`) yang diproses oleh parser Dart modular ke dalam `PendingTransactions` yang sama.

**Tech Stack:** Flutter (Android), Dart, Riverpod 3 (tanpa `legacy.dart` untuk provider baru), Drift SQLite (`schemaVersion = 3` -> `4`), Kotlin (`NotificationListenerService`, `MethodChannel`), dan paket `pdf` (cek versi stabil terbaru di pub.dev via `flutter pub add pdf`; _This needs verification_).

## Keputusan Desain & Non-Goals (Pengganti Spec Terpisah)

- **Ekspor Mutasi (Opsi A Ringkas):** Hanya ringkasan pemasukan, pengeluaran, selisih bersih, dan daftar kronologis. _Non-goal:_ tidak menghitung saldo awal/berjalan agar aman pada filter multi-dompet dan dompet arsip.
- **Transaksi Rutin:** Hanya frekuensi bulanan (`dayOfMonth` dengan clamping bulan pendek) dan _catch-up_ bulan berjalan saja. _Non-goal:_ tidak memakai background alarm/WorkManager dan tidak merapel bulan terlewat agar antrean tidak membanjir.
- **Antrean Verifikasi & Notifikasi:** Semua transaksi hasil deteksi notifikasi wajib lewat `PendingInbox` dan mendukung perubahan tipe ke `Transfer` (dengan dompet tujuan) untuk menangani notifikasi ganda saat top-up. _Non-goal:_ tidak auto-post langsung dari notifikasi ke saldo.

## Global Constraints

- Tetap 100% offline: dilarang menambah SDK analitik, cloud sync, fetch font eksternal, atau panggilan jaringan apa pun.
- Strategi rilis tunggal: angka versi di `pubspec.yaml` dan `app_info.dart` tetap `1.2.0+6` selama Wave 1 dan Wave 2, lalu dinaikkan ke `1.3.0+7` (`DB v4`) pada Task 11 di penutup Wave 3.
- Token visual wajib patuh `docs/design/DESIGN.md` (Warm Retro `#FAFCE8` & Pine Night `#141917`, font `Plus Jakarta Sans` + `FontFeature.tabularFigures()`, tanpa emoji, tanpa gradien neon, 0px overflow pada `360x800` skala `TextScaler.linear(1.6)`).
- Guard integritas v1.2.0 wajib utuh: blokir arsip dompet bersaldo non-nol, blokir overpayment utang, anti double-submit, `ArthaToast`, pinned header `Transaksi`, `SettingsScreen`, dan `Saldo Siap Pakai`.
- Kompatibilitas mundur Backup JSON: DB v4 wajib bisa me-restore file backup JSON v2 dan v3 lama tanpa error.
- Seluruh perintah `dart` dan `flutter` dijalankan dari folder `artha_android/`.
- Untuk berbagi/menyimpan file hasil ekspor, ikuti paket yang sudah tersedia di `pubspec.yaml` dan `json_backup_service.dart` agar tidak menambah dependensi duplikat.

## Review Focus

Lima kelas input dan skenario kegagalan paling berisiko yang dikunci oleh test pada masing-masing task pemiliknya:

1. **Tanggal rutin 29/30/31 pada bulan pendek, lompatan antar-bulan, & buka aplikasi berkali-kali:** Aturan tanggal 31 wajib jatuh tempo pada hari terakhir bulan pendek (28/29 Feb, 30 Apr), hanya memicu bulan berjalan saat aplikasi lama tidak dibuka, dan tidak pernah membuat entri ganda pada periode `YYYY-MM` yang sama (diuji di Task 5).
2. **Notifikasi promo, OTP, desimal `,00`, & top-up ganda (bank + e-wallet):** Promo dan OTP wajib ditolak, nominal `Rp15.000,00` wajib diparse menjadi `15000`, dan notifikasi pindah dana dapat diverifikasi sebagai `Transfer` di `PendingVerifySheet` sementara notifikasi pasangannya ditekan `Abaikan` (diuji di Task 5, Task 7, dan Task 9).
3. **Notifikasi masuk saat aplikasi tertutup (killed) atau dikirim ulang oleh OS:** Buffer native Kotlin `pending_notif_queue.jsonl` wajib menyimpan event secara persisten dan _drain_ di Dart wajib mendeduplikasi lewat `dedupKey` (diuji di Task 8 dan Task 10).
4. **Ekspor CSV/PDF pada periode kosong, catatan berkoma/kutip/newline, atau ratusan baris:** CSV wajib memakai UTF-8 BOM + _escaping_ RFC 4180 agar kolom rapi di Excel/Google Sheets, dan PDF wajib mendukung multi-halaman serta menangani periode kosong tanpa crash (diuji di Task 1 dan Task 2).
5. **Restore Backup JSON v2/v3 ke DB v4 serta pengarsipan dompet yang terikat aturan rutin:** Restore backup lama wajib lulus 100%, dan mengarsipkan dompet bersaldo nol yang masih memiliki aturan rutin aktif wajib menonaktifkan aturan tersebut secara atomik (diuji di Task 4 dan Task 6).

---

## Peta Struktur File

**Wave 1: Ekspor Mutasi Fleksibel Opsi A Ringkas (DB tetap v3)**

- Create: `artha_android/lib/data/export/statement_export_models.dart` (filter periode/dompet, ringkasan mutasi, dan baris laporan)
- Create: `artha_android/lib/data/export/csv_statement_exporter.dart` (generator CSV RFC 4180 + UTF-8 BOM murni Dart)
- Create: `artha_android/lib/data/export/pdf_statement_exporter.dart` (generator PDF bergaya mutasi m-banking dengan fallback font offline)
- Create: `artha_android/lib/features/export/statement_export_sheet.dart` (bottom sheet preset bulan/rentang tanggal, pilih dompet, dan pilih format CSV/PDF)
- Modify: `artha_android/lib/data/database/daos/transaction_dao.dart` (query mutasi berdasarkan rentang tanggal & daftar `walletIds` terurut kronologis dengan ringkasan pemasukan, pengeluaran, dan selisih bersih)
- Modify: `artha_android/lib/features/wallets/settings_section.dart` & `artha_android/lib/features/transactions/transactions_screen.dart` (titik masuk `Ekspor Mutasi`)

**Wave 2: Transaksi Rutin Bulanan & Antrean Verifikasi (Migrasi DB v4)**

- Create: `artha_android/lib/data/database/tables/recurring_rules.dart` (definisi tabel Drift `RecurringRules`)
- Create: `artha_android/lib/data/database/tables/pending_transactions.dart` (definisi tabel Drift `PendingTransactions`)
- Create: `artha_android/lib/data/database/daos/recurring_dao.dart` (CRUD aturan rutin & nonaktifkan saat dompet diarsipkan)
- Create: `artha_android/lib/data/database/daos/pending_inbox_dao.dart` (antrean verifikasi, deduplikasi, approve atomik ke `Transactions` sebagai `income`/`expense`/`transfer`, dismiss)
- Create: `artha_android/lib/domain/services/recurring_scheduler_service.dart` (kalkulasi jatuh tempo bulanan & _catch-up_ bulan berjalan)
- Create: `artha_android/lib/providers/automation_providers.dart` (Riverpod 3 providers untuk `recurringRules`, `pendingInbox`, dan jumlah antrean aktif)
- Create: `artha_android/lib/features/automation/recurring_rules_screen.dart` & `recurring_rule_form_sheet.dart`
- Create: `artha_android/lib/features/automation/pending_inbox_screen.dart` & `pending_verify_sheet.dart`
- Modify: `artha_android/lib/data/database/app_database.dart` (naik ke `schemaVersion = 4`, migrasi non-destruktif `from < 4`)
- Modify: `artha_android/lib/data/database/daos/wallet_dao.dart` (nonaktifkan aturan rutin aktif milik dompet saat dompet diarsipkan)
- Modify: `artha_android/lib/data/backup/json_backup_service.dart` (skema backup v4 + kompatibel mundur v2 & v3)
- Modify: `artha_android/lib/features/dashboard/dashboard_screen.dart` & `artha_android/lib/features/wallets/settings_section.dart` (banner `Menunggu Verifikasi` dan menu `Transaksi Rutin`)

**Wave 3: Pembaca Notifikasi E-Wallet & M-Banking (Native Kotlin + Dart Parser + Bump `v1.3.0+7`)**

- Create: `artha_android/android/app/src/main/kotlin/.../ArthaNotificationListener.kt` (`NotificationListenerService` + filter allowlist + buffer file lokal)
- Create: `artha_android/android/app/src/main/kotlin/.../NotificationBridgeHandler.kt` (`MethodChannel` izin, allowlist, dan _drain_ buffer)
- Modify: `artha_android/android/app/src/main/AndroidManifest.xml` (deklarasi service `BIND_NOTIFICATION_LISTENER_SERVICE`)
- Modify: `artha_android/android/app/src/main/kotlin/.../MainActivity.kt` (registrasi `NotificationBridgeHandler`)
- Create: `artha_android/lib/data/notifications/notification_models.dart` (`RawNotificationEvent`, `ParsedNotificationTransaction`, `AppWalletMapping`)
- Create: `artha_android/lib/data/notifications/notification_parser_engine.dart` (filter promo/OTP + rule parser modular per bank/e-wallet + generator `dedupKey`)
- Create: `artha_android/lib/data/notifications/notification_bridge_service.dart` (jembatan Flutter <-> Kotlin + sinkronisasi buffer ke `PendingInboxDao`)
- Create: `artha_android/lib/features/automation/notification_capture_screen.dart` (status izin, panduan Android 13+ _Restricted Settings_, pemetaan aplikasi ke dompet, dan `Uji Teks Notifikasi`)
- Modify: `artha_android/lib/core/constants/app_info.dart` & `artha_android/pubspec.yaml` (bump versi ke `1.3.0+7`)

---

## Wave 1: Ekspor Mutasi Fleksibel Opsi A Ringkas (CSV & PDF)

### Task 1: Model Mutasi, Query Rentang Fleksibel, & Eksportir CSV (RFC 4180)

**Files:**

- Create: `artha_android/lib/data/export/statement_export_models.dart`
- Create: `artha_android/lib/data/export/csv_statement_exporter.dart`
- Modify: `artha_android/lib/data/database/daos/transaction_dao.dart`
- Test: `artha_android/test/data/export/csv_statement_exporter_test.dart`

**Interfaces:**

- Consumes: `TransactionDao` eksisting, tabel `Transactions`, `Wallets`, `Categories`.
- Produces:
  - `class StatementFilter { final DateTime startDate; final DateTime endDate; final Set<int> walletIds; }` (kosong = semua dompet aktif; batas inklusif `00:00:00` s.d. `23:59:59.999`)
  - `class StatementRow { final DateTime occurredAt; final String type; final String walletName; final String? targetWalletName; final String categoryName; final String note; final int amount; }`
  - `class StatementReportData { final StatementFilter filter; final List<String> walletNames; final int totalIncome; final int totalExpense; final int netCashflow; final List<StatementRow> rows; }` (Opsi A Ringkas: tanpa saldo awal/saldo berjalan)
  - `Future<StatementReportData> TransactionDao.getStatementReport(StatementFilter filter)`
  - `String CsvStatementExporter.generate(StatementReportData report)`

- [ ] **Step 1: Write the failing test**

Buat `artha_android/test/data/export/csv_statement_exporter_test.dart` dengan 4 skenario:

1. Rentang tanggal fleksibel (`2026-11-15` s.d. `2026-12-10`) dan filter 1 dompet hanya mengambil transaksi yang sesuai; transaksi `transfer` tampil di `rows` tetapi tidak mengubah `totalIncome`/`totalExpense`.
2. Output CSV diawali UTF-8 BOM (`\uFEFF`), memiliki header `Tanggal,Jam,Tipe,Dompet,Kategori,Catatan,Nominal`, dan baris terurut kronologis (terlama ke terbaru).
3. Catatan mengandung koma, kutip ganda, dan baris baru (`'Makan "siang", warteg\npedas'`) di-escape sesuai RFC 4180 (`"Makan ""siang"", warteg\npedas"`).
4. Periode kosong (`rows.isEmpty`) menghasilkan header CSV valid tanpa melempar exception.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/data/export/csv_statement_exporter_test.dart`
Expected: FAIL karena file model, exporter, dan `getStatementReport` belum ada.

- [ ] **Step 3: Implement `StatementReportData`, `TransactionDao.getStatementReport`, dan `CsvStatementExporter.generate`**

Implementasikan murni di Dart tanpa dependensi baru. Hitung `netCashflow = totalIncome - totalExpense` tanpa mencampurkan `transfer`, sambil tetap menampilkan baris `transfer` pada rincian mutasi.

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/data/export/csv_statement_exporter_test.dart`
Expected: PASS (4/4 lulus).

- [ ] **Step 5: Commit**

```bash
git add artha_android/lib/data/export/ artha_android/lib/data/database/daos/transaction_dao.dart artha_android/test/data/export/csv_statement_exporter_test.dart
git commit -m "feat(export): add flexible statement query and RFC 4180 CSV exporter"
```

---

### Task 2: Eksportir PDF Bergaya Mutasi M-Banking (Multi-Halaman & Font Offline)

**Files:**

- Modify: `artha_android/pubspec.yaml` (tambahkan `pdf` via `flutter pub add pdf`)
- Create: `artha_android/lib/data/export/pdf_statement_exporter.dart`
- Test: `artha_android/test/data/export/pdf_statement_exporter_test.dart`

**Interfaces:**

- Consumes: `StatementReportData` (dari Task 1), formatter Rupiah/tanggal eksisting.
- Produces:
  - `Future<Uint8List> PdfStatementExporter.generate(StatementReportData report, {pw.Font? regularFont, pw.Font? boldFont})`

- [ ] **Step 1: Write the failing test**

Buat `artha_android/test/data/export/pdf_statement_exporter_test.dart` dengan 3 skenario:

1. Menghasilkan byte PDF valid (diawali magic header `%PDF-`) untuk laporan berisi 5 transaksi campuran (`income`, `expense`, `transfer`).
2. Menghasilkan PDF multi-halaman tanpa `TooManyPagesException` untuk dataset besar (120 baris transaksi).
3. Periode kosong (`rows.isEmpty`) menghasilkan PDF valid 1 halaman dengan teks `"Tidak ada transaksi pada periode ini."`.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/data/export/pdf_statement_exporter_test.dart`
Expected: FAIL karena `PdfStatementExporter` belum ada.

- [ ] **Step 3: Implement `PdfStatementExporter.generate`**

Cek `pubspec.yaml` apakah berkas TTF `Plus Jakarta Sans` tersedia lokal di `assets/`. Jika tersedia, muat via `rootBundle`; jika tidak ada TTF lokal, gunakan font built-in `pw.Font.helvetica()` dan `pw.Font.helveticaBold()` agar 100% offline. Gunakan `pw.MultiPage` (A4) dengan header `Laporan Mutasi Artha`, periode tanggal, daftar dompet, kartu ringkasan 3 kolom (`Pemasukan`, `Pengeluaran`, `Selisih Bersih`), tabel mutasi via `pw.TableHelper.fromTextArray` (nominal rata kanan), dan footer `Halaman X / Y`.

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/data/export/pdf_statement_exporter_test.dart`
Expected: PASS (3/3 lulus).

- [ ] **Step 5: Commit**

```bash
git add artha_android/pubspec.yaml artha_android/pubspec.lock artha_android/lib/data/export/pdf_statement_exporter.dart artha_android/test/data/export/pdf_statement_exporter_test.dart
git commit -m "feat(export): add multi-page m-banking style PDF statement exporter"
```

---

### Task 3: UI Bottom Sheet Ekspor Mutasi & Integrasi Share File

**Files:**

- Create: `artha_android/lib/features/export/statement_export_sheet.dart`
- Modify: `artha_android/lib/features/wallets/settings_section.dart`
- Modify: `artha_android/lib/features/transactions/transactions_screen.dart`
- Test: `artha_android/test/presentation/statement_export_sheet_test.dart`

**Interfaces:**

- Consumes: `TransactionDao.getStatementReport`, `CsvStatementExporter.generate`, `PdfStatementExporter.generate`, `ArthaToast`.
- Produces:
  - `Future<void> showStatementExportSheet(BuildContext context, {DateTime? initialMonth})`
  - Nama file deterministik: `artha-mutasi-YYYYMMDD-YYYYMMDD.pdf` atau `.csv`.

- [ ] **Step 1: Write the failing test**

Buat `artha_android/test/presentation/statement_export_sheet_test.dart` pada viewport `360x800` skala `TextScaler.linear(1.6)` (Light & Dark):

1. Preset periode (`Bulan Ini`, `Bulan Lalu`, `3 Bulan Terakhir`, `Pilih Rentang`), chip filter dompet, dan pilihan format (`PDF (Mutasi)` vs `CSV (Excel/Sheets)`) tampil tanpa overflow (`0px`).
2. Mengubah preset dan memilih dompet meneruskan `StatementFilter` dan format yang tepat ke handler ekspor.
3. Tombol `Ekspor & Bagikan` memiliki guard anti double-submit sehingga callback ekspor hanya terpanggil satu kali.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/presentation/statement_export_sheet_test.dart`
Expected: FAIL karena `StatementExportSheet` belum ada.

- [ ] **Step 3: Implement `StatementExportSheet` dan pasang titik masuk di `TransactionsScreen` & `SettingsSection`**

Tambahkan tombol ekspor ringkas di layar `Transaksi` tanpa memadati header ter-pin bulan & cari, serta menu `Ekspor Mutasi (PDF / CSV)` di `SettingsSection` yang terpisah jelas dari `Ekspor Backup (JSON)`. Simpan file ke direktori sementara dan bagikan mengikuti pola `JsonBackupService`.

- [ ] **Step 4: Run full Wave 1 verification**

Run: `flutter analyze && flutter test --timeout 15s`
Expected: `No issues found!` dan seluruh test lulus.

- [ ] **Step 5: Commit**

```bash
git add artha_android/lib/features/export/ artha_android/lib/features/wallets/settings_section.dart artha_android/lib/features/transactions/transactions_screen.dart artha_android/test/presentation/statement_export_sheet_test.dart
git commit -m "feat(ui): add flexible statement export sheet for PDF and CSV"
```

---

## Wave 2: Transaksi Rutin Bulanan & Antrean Verifikasi (Migrasi DB v4)

### Task 4: Migrasi Skema Drift v3 ke v4 (`RecurringRules` & `PendingTransactions`) + Backup JSON v4

**Files:**

- Create: `artha_android/lib/data/database/tables/recurring_rules.dart`
- Create: `artha_android/lib/data/database/tables/pending_transactions.dart`
- Modify: `artha_android/lib/data/database/app_database.dart` (generate ulang `app_database.g.dart` via `build_runner`)
- Modify: `artha_android/lib/data/backup/json_backup_service.dart`
- Test: `artha_android/test/data/database/database_migration_v4_test.dart`

**Interfaces:**

- Consumes: `AppDatabase` v3, `Wallets`, `Categories`, `JsonBackupService`.
- Produces:
  - `AppDatabase.schemaVersion == 4`
  - Tabel `RecurringRules` (`id`, `title`, `type`, `amount`, `walletId`, `targetWalletId`, `categoryId`, `dayOfMonth`, `isActive`, `autoPost`, `lastTriggeredPeriod`, `createdAt`, `updatedAt`)
  - Tabel `PendingTransactions` (`id`, `source`, `sourceAppPackage`, `sourceRuleId`, `dedupKey` unique, `rawText`, `type`, `amount`, `suggestedWalletId`, `suggestedCategoryId`, `note`, `occurredAt`, `status`, `createdAt`)
  - `JsonBackupService` mengekspor skema v4 (`recurring_rules` + `pending_transactions` berstatus `pending`) dan me-restore backup v2, v3, maupun v4 tanpa error.

- [ ] **Step 1: Write the failing test**

Buat `artha_android/test/data/database/database_migration_v4_test.dart` dengan 4 skenario:

1. `AppDatabase.schemaVersion == 4`.
2. Migrasi SQLite v3 nyata (`PRAGMA user_version = 3` lengkap dengan kolom `exclude_from_operational_balance`) ke v4 mempertahankan seluruh data lama dan membuat kedua tabel baru.
3. Backup JSON v4 round-trip menyimpan dan memulihkan `recurring_rules` serta item `pending_transactions` aktif.
4. Restore payload JSON v2 dan v3 lama (tanpa key `recurring_rules` / `pending_transactions`) berhasil 100% tanpa error.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/data/database/database_migration_v4_test.dart`
Expected: FAIL karena `schemaVersion` masih 3 dan tabel belum ada.

- [ ] **Step 3: Implement tabel Drift baru, cabang migrasi `if (from < 4)`, jalankan `build_runner`, dan perbarui `JsonBackupService`**

Jalankan `dart run build_runner build --delete-conflicting-outputs`. Pada cabang `from < 4`, hanya panggil `m.createTable(recurringRules)` dan `m.createTable(pendingTransactions)`.

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/data/database/database_migration_v4_test.dart test/data/backup/json_backup_service_test.dart`
Expected: PASS seluruhnya.

- [ ] **Step 5: Commit**

```bash
git add artha_android/lib/data/database/ artha_android/lib/data/backup/json_backup_service.dart artha_android/test/data/database/database_migration_v4_test.dart
git commit -m "feat(db): migrate schema to v4 with recurring_rules, pending_transactions, and backup v4"
```

---

### Task 5: DAO Transaksi Rutin, DAO Pending Inbox (Dukungan Transfer), & Scheduler Catch-Up Bulan Berjalan

**Files:**

- Create: `artha_android/lib/data/database/daos/recurring_dao.dart`
- Create: `artha_android/lib/data/database/daos/pending_inbox_dao.dart`
- Create: `artha_android/lib/domain/services/recurring_scheduler_service.dart`
- Modify: `artha_android/lib/data/database/app_database.dart` (daftarkan DAO baru + `build_runner`)
- Test: `artha_android/test/domain/recurring_scheduler_service_test.dart`

**Interfaces:**

- Consumes: `AppDatabase`, `TransactionDao` (untuk posting atomik).
- Produces:
  - `Future<bool> PendingInboxDao.insertIfNotDuplicate(PendingTransactionsCompanion entry)` (return `false` jika `dedupKey` sudah ada)
  - `Future<int> PendingInboxDao.approvePendingItem(int pendingId, {required String type, required int walletId, int? targetWalletId, int? categoryId, required int amount, required String note, required DateTime occurredAt})` (`type`: `'income' | 'expense' | 'transfer'`; `targetWalletId` wajib terisi dan berbeda dari `walletId` bila `type == 'transfer'`; atomik dalam 1 transaksi DB)
  - `Future<void> PendingInboxDao.dismissPendingItem(int pendingId)`
  - `Stream<List<PendingTransaction>> PendingInboxDao.watchPendingItems()`
  - `Future<int> RecurringSchedulerService.materializeDueRules(DateTime now)` (frekuensi bulanan, hanya memicu periode `YYYY-MM` bulan berjalan)

- [ ] **Step 1: Write the failing test**

Buat `artha_android/test/domain/recurring_scheduler_service_test.dart` dengan 6 skenario:

1. Aturan pemasukan rutin `"Gaji Bulanan"` tanggal `20`, `autoPost: false`: saat `now = 2026-12-20`, membuat tepat 1 entri `PendingTransactions` dengan `dedupKey = 'recurring:<id>:2026-12'` tanpa mengubah saldo dompet sebelum disetujui.
2. Memanggil `materializeDueRules(2026-12-20)` 3 kali berturut-turut tidak membuat entri ganda (panggilan ke-2 dan ke-3 mengembalikan `0`).
3. Aturan `dayOfMonth = 31` pada Februari non-kabisat (`2026-02-28`) jatuh tempo pada 28 Februari (clamping `min(dayOfMonth, daysInMonth)`).
4. Aturan _catch-up_ bulan berjalan saja: aturan dengan `lastTriggeredPeriod = '2026-09'` saat aplikasi baru dibuka pada `2026-12-20` hanya memicu 1 entri untuk periode `'2026-12'` (tidak merapel Oktober dan November).
5. Aturan `autoPost: true` langsung mencatat ke `Transactions`, memperbarui saldo dompet, dan mengisi `lastTriggeredPeriod = '2026-12'`.
6. `approvePendingItem` mendukung `income`/`expense` sekaligus pengubahan ke `transfer` (memindahkan saldo dari `walletId` ke `targetWalletId` secara atomik), mengeluarkan item dari `watchPendingItems()`, dan menolak approval ulang pada item yang sudah `approved`.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/domain/recurring_scheduler_service_test.dart`
Expected: FAIL karena DAO dan service belum ada.

- [ ] **Step 3: Implement `RecurringDao`, `PendingInboxDao`, dan `RecurringSchedulerService`**

Bungkus `materializeDueRules` dan `approvePendingItem` di dalam `db.transaction(...)` agar seluruh mutasi saldo, status `pending -> approved`, dan `lastTriggeredPeriod` bersifat atomik.

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/domain/recurring_scheduler_service_test.dart`
Expected: PASS (6/6 lulus).

- [ ] **Step 5: Commit**

```bash
git add artha_android/lib/data/database/ artha_android/lib/domain/services/recurring_scheduler_service.dart artha_android/test/domain/recurring_scheduler_service_test.dart
git commit -m "feat(recurring): add monthly scheduler, pending inbox DAO with transfer approval, and dedup"
```

---

### Task 6: Guard Integritas Arsip Dompet Terikat Aturan Rutin & Provider Riverpod 3

**Files:**

- Modify: `artha_android/lib/data/database/daos/wallet_dao.dart`
- Create: `artha_android/lib/providers/automation_providers.dart`
- Test: `artha_android/test/data/database/wallet_recurring_integrity_test.dart`

**Interfaces:**

- Consumes: `WalletDao`, `RecurringDao`, `PendingInboxDao`, `RecurringSchedulerService`.
- Produces:
  - `recurringRulesProvider` (`StreamProvider<List<RecurringRule>>`)
  - `pendingInboxProvider` (`StreamProvider<List<PendingTransaction>>`)
  - `pendingInboxCountProvider` (`Provider<int>`)
  - `WalletDao.archiveWallet` menonaktifkan aturan rutin aktif (`isActive = false`) yang menunjuk ke dompet tersebut secara atomik saat dompet diarsipkan.

- [ ] **Step 1: Write the failing test**

Buat `artha_android/test/data/database/wallet_recurring_integrity_test.dart` dengan 2 skenario:

1. Dompet bersaldo `0` dengan aturan rutin aktif (`isActive == true`): setelah `archiveWallet(walletId)` dipanggil, dompet menjadi `isArchived == true` dan aturan rutinnya otomatis menjadi `isActive == false` sehingga `materializeDueRules` tidak memicu transaksi ke dompet arsip.
2. Guard lama tetap utuh: dompet bersaldo non-nol ditolak diarsipkan dan aturan rutinnya tetap aktif.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/data/database/wallet_recurring_integrity_test.dart`
Expected: FAIL karena aturan rutin belum otomatis dinonaktifkan saat dompet diarsipkan.

- [ ] **Step 3: Perbarui `WalletDao.archiveWallet` dan buat `automation_providers.dart` (Riverpod 3 tanpa `legacy.dart`)**

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/data/database/wallet_recurring_integrity_test.dart test/data/database/wallet_category_dao_test.dart`
Expected: PASS seluruhnya.

- [ ] **Step 5: Commit**

```bash
git add artha_android/lib/data/database/daos/wallet_dao.dart artha_android/lib/providers/automation_providers.dart artha_android/test/data/database/wallet_recurring_integrity_test.dart
git commit -m "feat(automation): guard archived wallets against active recurring rules and add providers"
```

---

### Task 7: UI Transaksi Rutin, UI Antrean Verifikasi (`PendingVerifySheet` + Transfer), & Hook Lifecycle

**Files:**

- Create: `artha_android/lib/features/automation/recurring_rules_screen.dart`
- Create: `artha_android/lib/features/automation/recurring_rule_form_sheet.dart`
- Create: `artha_android/lib/features/automation/pending_inbox_screen.dart`
- Create: `artha_android/lib/features/automation/pending_verify_sheet.dart`
- Modify: `artha_android/lib/features/dashboard/dashboard_screen.dart` (banner ringkas `N transaksi menunggu verifikasi` hanya bila `pendingInboxCountProvider > 0`)
- Modify: `artha_android/lib/features/wallets/settings_section.dart` (menu `Transaksi Rutin` & `Antrean Verifikasi`)
- Modify: `artha_android/lib/app.dart` atau shell utama (panggil `materializeDueRules(DateTime.now())` pada startup & `AppLifecycleState.resumed`)
- Test: `artha_android/test/presentation/recurring_and_inbox_ui_test.dart`

**Interfaces:**

- Consumes: `automation_providers.dart`, `ArthaToast`, pemilih dompet dengan tampilan sisa saldo (v1.2.0).
- Produces:
  - `RecurringRulesScreen` + `RecurringRuleFormSheet` (daftar jadwal bulanan, saklar aktif/nonaktif, tambah/edit/hapus)
  - `PendingInboxScreen` + `PendingVerifySheet` (tinjau sumber, pemilih tipe `Pengeluaran | Pemasukan | Transfer`, pemilih dompet tujuan saat `Transfer` dipilih, edit nominal/dompet/kategori, tombol `Setujui & Catat` dan `Abaikan`)

- [ ] **Step 1: Write the failing test**

Buat `artha_android/test/presentation/recurring_and_inbox_ui_test.dart` pada `360x800` skala `1.6x` (Light & Dark):

1. Jika antrean kosong, Dashboard tidak menampilkan banner verifikasi.
2. Jika ada 1 item pending (`"Gaji Bulanan Rp 200.000"`), Dashboard menampilkan banner `1 transaksi menunggu verifikasi`, mengetuknya membuka `PendingInboxScreen`, dan `Setujui & Catat` mencatat ke saldo serta menampilkan `ArthaToast` tanpa overflow.
3. Di `PendingVerifySheet`, mengubah tipe item pending menjadi `Transfer` memunculkan pemilih dompet tujuan, dan menyetujuinya memindahkan saldo antar dompet secara atomik tanpa menambah total pemasukan/pengeluaran.
4. `RecurringRuleFormSheet` dapat membuat aturan pemasukan bulanan tanggal `20` dengan mode default `Minta Verifikasi Dulu` atau `Catat Otomatis`.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/presentation/recurring_and_inbox_ui_test.dart`
Expected: FAIL karena layar UI belum ada.

- [ ] **Step 3: Implement 4 file UI dan integrasi di `DashboardScreen`, `SettingsSection`, serta lifecycle app**

- [ ] **Step 4: Run full Wave 2 verification**

Run: `flutter analyze && flutter test --timeout 15s`
Expected: `No issues found!` dan seluruh test lulus.

- [ ] **Step 5: Commit**

```bash
git add artha_android/lib/features/automation/ artha_android/lib/features/dashboard/dashboard_screen.dart artha_android/lib/features/wallets/settings_section.dart artha_android/test/presentation/recurring_and_inbox_ui_test.dart
git commit -m "feat(ui): add recurring rules management and pending verification inbox with transfer support"
```

---

## Wave 3: Pembaca Notifikasi E-Wallet & M-Banking (Native Kotlin + Verifikasi User + Bump `v1.3.0+7`)

### Task 8: Native Android `NotificationListenerService` & Buffer Offline (`Kotlin`)

**Files:**

- Create: `artha_android/android/app/src/main/kotlin/.../ArthaNotificationListener.kt` _(sesuaikan exact package path dengan `MainActivity.kt` eksisting)_
- Create: `artha_android/android/app/src/main/kotlin/.../NotificationBridgeHandler.kt`
- Modify: `artha_android/android/app/src/main/kotlin/.../MainActivity.kt`
- Modify: `artha_android/android/app/src/main/AndroidManifest.xml`
- Test: `artha_android/test/data/notifications/notification_bridge_service_test.dart`

**Interfaces:**

- Consumes: Android `NotificationListenerService`, `SharedPreferences` (`artha_notif_prefs`), file buffer lokal `filesDir/pending_notif_queue.jsonl`.
- Produces (`MethodChannel('id.artha.app/notifications')`):
  - `isPermissionGranted() -> bool`
  - `openNotificationListenerSettings() -> bool`
  - `openAppDetailsSettings() -> bool` (pintasan Android 13+ _Restricted Settings_)
  - `setEnabledPackages(List<String> packages) -> bool`
  - `drainBufferedEvents() -> List>` (baca lalu kosongkan `pending_notif_queue.jsonl` secara tersinkronisasi/thread-safe)

- [ ] **Step 1: Write the failing test**

Buat `artha_android/test/data/notifications/notification_bridge_service_test.dart` memakai `TestDefaultBinaryMessengerBinding`:

1. `isPermissionGranted()` mengembalikan `false` / `true` sesuai respons `MethodChannel`.
2. `drainBufferedEvents()` mengonversi list map JSON native menjadi `List<RawNotificationEvent>` dan mengabaikan entri korup tanpa crash.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/data/notifications/notification_bridge_service_test.dart`
Expected: FAIL karena `NotificationBridgeService` dan model belum ada.

- [ ] **Step 3: Implement Kotlin `ArthaNotificationListener`, `NotificationBridgeHandler`, `AndroidManifest.xml`, dan wrapper Dart awal**

Pada `ArthaNotificationListener.onNotificationPosted(sbn)`:

1. Abaikan jika `sbn.isOngoing == true` atau paket tidak ada dalam `enabledPackages` di `SharedPreferences`.
2. Ekstrak `android.title`, `android.text`, `android.bigText`, dan `postTime`.
3. Tulis satu baris JSON ke `filesDir/pending_notif_queue.jsonl` dalam blok `synchronized` (batasi maksimal 200 baris terakhir).
4. JANGAN memproses nominal di Kotlin; seluruh logika parsing berada di Dart agar dapat diuji langsung oleh unit test Flutter.

- [ ] **Step 4: Run test dan verifikasi kompilasi Android**

Run: `flutter test test/data/notifications/notification_bridge_service_test.dart && flutter build apk --debug`
Expected: Unit test PASS dan debug APK terkompilasi tanpa error Kotlin/Manifest.

- [ ] **Step 5: Commit**

```bash
git add artha_android/android/ artha_android/lib/data/notifications/ artha_android/test/data/notifications/notification_bridge_service_test.dart
git commit -m "feat(android): add NotificationListenerService with offline JSONL buffer and MethodChannel bridge"
```

---

### Task 9: Parser Notifikasi Modular (E-Wallet & M-Banking) + Filter Promo/OTP + Deduplikasi

> **Prasyarat sebelum mulai Task 9:** Kumpulkan 5 sampai 10 contoh teks notifikasi nyata dari aplikasi e-wallet dan m-banking di HP (sensor nama pribadi/nomor rekening), lalu jadikan fixture uji pada `notification_parser_engine_test.dart` agar regex parser terkunci pada format aktual, bukan hanya kalimat simulasi.

**Files:**

- Create: `artha_android/lib/data/notifications/notification_models.dart`
- Create: `artha_android/lib/data/notifications/notification_parser_engine.dart`
- Test: `artha_android/test/data/notifications/notification_parser_engine_test.dart`

**Interfaces:**

- Consumes: `RawNotificationEvent(packageName, title, text, postedAtMillis)`.
- Produces:
  - `ParsedNotificationTransaction? NotificationParserEngine.parse(RawNotificationEvent event)`
  - `String NotificationParserEngine.buildDedupKey(RawNotificationEvent event, ParsedNotificationTransaction parsed)`
  - Registry paket bawaan (`SupportedFinancialApp`): GoPay/Gojek, DANA, OVO, ShopeePay, SeaBank, Bank Jago, BCA mobile/myBCA, Livin' by Mandiri, BRImo (rule per paket + fallback parser generik).

- [ ] **Step 1: Write the failing test**

Buat `artha_android/test/data/notifications/notification_parser_engine_test.dart` dengan minimal 10 skenario (ditambah seluruh fixture teks notifikasi asli yang sudah dikumpulkan):

1. Pengeluaran QRIS/transfer dengan desimal `,00`: `"Pembayaran QRIS sebesar Rp15.000,00 ke Warteg Jaya berhasil"` -> `type: 'expense'`, `amount: 15000`.
2. Pemasukan transfer masuk: `"Dana masuk Rp 250.000 dari BUDI SANTOSO"` -> `type: 'income'`, `amount: 250000`.
3. Nominal tanpa spasi/pemisah ribuan: `"Kamu bayar Rp8500 di Indomaret"` -> `type: 'expense'`, `amount: 8500`.
4. Format IDR: `"Transaksi debit IDR 120.500,00 berhasil"` -> `type: 'expense'`, `amount: 120500`.
5. Promo ditolak: `"Promo gajian! Cashback hingga Rp 50.000 pakai QRIS hari ini"` -> `null`.
6. Voucher/diskon ditolak: `"Klaim voucher diskon Rp25.000 sebelum jam 12"` -> `null`.
7. OTP ditolak: `"Jangan berikan kode OTP 482910 kepada siapapun"` -> `null`.
8. Notifikasi info tanpa nominal (`"Pemeliharaan sistem malam ini"`) -> `null`.
9. `buildDedupKey` menghasilkan key identik untuk 2 notifikasi sama dalam selang 2 menit (OS update notification), dan key berbeda jika terpaut 15 menit.
10. Teks panjang > 160 karakter dipotong rapi untuk `note` sambil tetap menyimpan teks utuh di `rawText`.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/data/notifications/notification_parser_engine_test.dart`
Expected: FAIL karena `NotificationParserEngine` belum ada.

- [ ] **Step 3: Implement `NotificationParserEngine` dengan pipeline 3 tahap**

1. **Stage 1 (Noise & Promo Rejector):** tolak keyword promo/OTP (`otp`, `kode verifikasi`, `jangan berikan`, `cashback hingga`, `diskon hingga`, `voucher`, `promo`, `menangkan`, `undian`, `gratis ongkir`).
2. **Stage 2 (Amount & Direction Extractor):** hapus desimal `,00` / `.00` di akhir nominal sebelum menghapus pemisah ribuan; klasifikasikan arah (`income` vs `expense`), dan kembalikan `null` bila arah ambigu.
3. **Stage 3 (Dedup Key):** `notif:<packageName>:<type>:<amount>:<epochMillis ~/ (5 * 60 * 1000)>`.

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/data/notifications/notification_parser_engine_test.dart`
Expected: PASS seluruhnya.

- [ ] **Step 5: Commit**

```bash
git add artha_android/lib/data/notifications/ artha_android/test/data/notifications/notification_parser_engine_test.dart
git commit -m "feat(notifications): add modular e-wallet/m-banking parser with promo filter and dedup"
```

---

### Task 10: Sinkronisasi Buffer Notifikasi ke `PendingInboxDao` & Pemetaan Aplikasi ke Dompet

**Files:**

- Modify: `artha_android/lib/data/notifications/notification_bridge_service.dart`
- Modify: `artha_android/lib/providers/automation_providers.dart`
- Modify: `artha_android/lib/app.dart` (panggil `syncBufferedNotifications()` saat startup & `AppLifecycleState.resumed`)
- Test: `artha_android/test/data/notifications/notification_sync_pipeline_test.dart`

**Interfaces:**

- Consumes: `NotificationBridgeService`, `NotificationParserEngine`, `PendingInboxDao`, preferensi lokal pemetaan `Map<String, int>` (`packageName -> walletId`).
- Produces:
  - `Future<int> NotificationSyncService.syncBufferedNotifications()` (mengembalikan jumlah entri baru yang masuk ke `PendingTransactions`)

- [ ] **Step 1: Write the failing test**

Buat `artha_android/test/data/notifications/notification_sync_pipeline_test.dart` dengan 3 skenario:

1. Buffer berisi 3 event (1 transaksi SeaBank valid, 1 duplikat OS dalam 1 menit, 1 promo GoPay) -> tepat 1 entri masuk `PendingTransactions` dengan `suggestedWalletId` sesuai pemetaan `SeaBank -> walletId`.
2. Jika dompet hasil pemetaan sudah berstatus `isArchived == true`, `suggestedWalletId` diset `null` agar user memilih dompet aktif saat verifikasi.
3. Tidak ada perubahan saldo dompet maupun tabel `Transactions` sampai user menyetujui lewat `PendingInboxDao.approvePendingItem`.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/data/notifications/notification_sync_pipeline_test.dart`
Expected: FAIL karena `NotificationSyncService` belum ada.

- [ ] **Step 3: Implement `NotificationSyncService` dan kaitkan ke lifecycle resume aplikasi**

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/data/notifications/notification_sync_pipeline_test.dart`
Expected: PASS (3/3 lulus).

- [ ] **Step 5: Commit**

```bash
git add artha_android/lib/data/notifications/ artha_android/lib/providers/automation_providers.dart artha_android/test/data/notifications/notification_sync_pipeline_test.dart
git commit -m "feat(notifications): wire offline buffer sync into pending verification inbox"
```

---

### Task 11: UI Pengaturan Deteksi Notifikasi (Panduan Android 13+), Uji Teks, & Bump Versi `1.3.0+7`

**Files:**

- Create: `artha_android/lib/features/automation/notification_capture_screen.dart`
- Modify: `artha_android/lib/features/wallets/settings_section.dart` (tambah menu `Deteksi Notifikasi (Beta)`)
- Modify: `artha_android/lib/core/constants/app_info.dart` & `artha_android/pubspec.yaml` (bump versi tegas ke `1.3.0+7`)
- Test: `artha_android/test/presentation/notification_capture_screen_test.dart`

**Interfaces:**

- Consumes: `NotificationBridgeService`, `NotificationSyncService`, `NotificationParserEngine`, `WalletDao`, `ArthaToast`.
- Produces:
  - `NotificationCaptureScreen` berisi:
    1. Status izin real-time + tombol `Buka Izin Notifikasi`.
    2. Kartu panduan Android 13+ _Restricted Settings_ (3 langkah ringkas + tombol `Buka Info Aplikasi`).
    3. Daftar aplikasi e-wallet/m-banking yang dapat dicentang beserta pemilih dompet tujuan (menampilkan sisa saldo `tnum`).
    4. Bagian `Uji Teks Notifikasi` untuk menempel contoh teks notifikasi dan melihat langsung hasil parse nominal serta tipenya.
  - Versi rilis terkunci di `pubspec.yaml` (`version: 1.3.0+7`) dan `SettingsScreen` menampilkan `v1.3.0 • DB v4`.

- [ ] **Step 1: Write the failing test**

Buat `artha_android/test/presentation/notification_capture_screen_test.dart` pada `360x800` skala `1.6x` (Light & Dark):

1. Saat izin belum diberikan (`isPermissionGranted == false`), tampil kartu status izin nonaktif dan panduan _Restricted Settings_ tanpa overflow.
2. Saat izin aktif, user dapat mengaktifkan paket `SeaBank` dan memetakannya ke dompet `Seabank` sambil memanggil `setEnabledPackages`.
3. `SettingsScreen` menampilkan versi `v1.3.0 • DB v4` secara konsisten dengan `pubspec.yaml` dan `AppDatabase.schemaVersion`.

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/presentation/notification_capture_screen_test.dart`
Expected: FAIL karena `NotificationCaptureScreen` belum ada dan versi masih `1.2.0+6`.

- [ ] **Step 3: Implement `NotificationCaptureScreen`, tambahkan entri di `SettingsSection`, dan naikkan versi ke `1.3.0+7`**

- [ ] **Step 4: Run full project verification**

Run: `flutter analyze && flutter test --timeout 15s && flutter build apk --release`
Expected: `No issues found!`, seluruh test lulus 100%, dan APK release `v1.3.0+7` terbangun tanpa error.

- [ ] **Step 5: Commit**

```bash
git add artha_android/lib/ artha_android/test/ artha_android/pubspec.yaml
git commit -m "feat(release): add notification capture UI and bump version to v1.3.0+7 (DB v4)"
```

---

## Catatan Risiko & Uji Perangkat Fisik Sebelum Rilis `v1.3.0+7`

1. **Ukuran APK & paket `pdf`:** Setelah `flutter build apk --release` di Task 11, catat kenaikan ukuran APK dibandingkan `v1.2.0+6` (estimasi tambahan sekitar 1 sampai 2 MB; _This needs verification_).
2. **Uji migrasi DB v3 -> v4 di HP nyata:** Ekspor Backup JSON dari `v1.2.0+6` terlebih dahulu, timpa dengan APK `v1.3.0+7` (`adb install -r`), lalu uji seluruh alur: ekspor PDF & CSV, tambah jadwal rutin, aktifkan izin _Restricted Settings_ Android 13+, terima 1 notifikasi nyata dari e-wallet/m-banking saat aplikasi tertutup, buka Artha, dan verifikasi item di `PendingInbox` (termasuk 1 skenario ubah ke `Transfer`).
3. **Finalisasi rilis publik:** Setelah uji HP lulus, merge `feat/v1.3.0` ke `main`, tag `v1.3.0`, unggah `artha-android-v1.3.0+7.apk` ke GitHub Releases `hahahagi/artha-releases`, dan perbarui landing page serta screenshot.

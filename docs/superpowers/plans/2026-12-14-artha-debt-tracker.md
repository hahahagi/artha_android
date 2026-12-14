# Implementation Plan: Artha v1.2 — Utang & Piutang Fleksibel

Spec acuan: [2026-12-14-artha-debt-tracker-design.md](../../specs/2026-12-14-artha-debt-tracker-design.md).
Prinsip: 4 tab tetap, nominal `int` Rupiah utuh, offline-first, Warm Retro & Pine Night.

## Tahap A — Data Layer (DB v2, Migrasi, DAO, Backup, Providers)

1. **Tabel & Seed (`artha_android/lib/data/database/tables/` & `seed/`)**
   - Buat `debts.dart`: `class Debts extends Table` (`id`, `direction` CHECK `'payable'|'receivable'`, `partyName`, `totalAmount > 0`, `installmentCount` NULL or `>= 1`, `dueDate` nullable, `paymentCountsAsExpense` bool default `false`, `note` nullable, `closedAt` nullable, `isArchived` bool default `false`, `createdAt`, `updatedAt`) + `@TableIndex(name: 'idx_debts_active', columns: {#isArchived, #closedAt, #direction})`.
   - Perbarui `transactions.dart`: tambah `debtId` (`Debts.id`, `KeyAction.restrict`), `debtEntryKind` (`'disbursement'|'payment'` nullable), perluas `type` ke `'income'|'expense'|'transfer'|'debt_in'|'debt_out'`, tambah `@TableIndex(name: 'idx_tx_debt', columns: {#debtId, #debtEntryKind})`, serta `customConstraints` kombinasi 5 tipe.
   - Perbarui `default_seed_data.dart`: tambah helper `installmentDebtCategoryCompanion()` untuk kategori normal `'Cicilan & Utang'` (`type: 'expense'`, `isSystem: false`) dan sertakan di `seedDefaultData(AppDatabase db)`.

2. **Database & Migrasi v1 -> v2 (`artha_android/lib/data/database/app_database.dart`)**
   - Daftarkan `Debts` dan `DebtDao` pada `@DriftDatabase`, naikkan `schemaVersion => 2`.
   - Implementasi `onUpgrade(m, from, to)` untuk `from < 2`:
     - `PRAGMA foreign_keys = OFF` -> transaksi DB: `m.createTable(debts)`, `m.alterTable(TableMigration(transactions, newColumns: [transactions.debtId, transactions.debtEntryKind]))`, `m.createIndex(idxDebtsActive)`, `m.createIndex(idxTxDebt)`, `insertOrIgnore` `'Cicilan & Utang'` -> `finally PRAGMA foreign_keys = ON` -> cek `PRAGMA foreign_key_check` wajib kosong.

3. **DAO & Akuntansi (`artha_android/lib/data/database/daos/`)**
   - Buat `debt_dao.dart` (`DebtFilter`, `DebtWithProgress`, `ActiveDebtSummary`, `DebtDao`):
     - `Future<int> createDebt({required String direction, required String partyName, required int totalAmount, int? installmentCount, int? dueDate, bool affectWalletNow = false, int? walletId, int? transactionDate, bool? paymentCountsAsExpense, String? note})`: atomik; buat `disbursement` (`debt_in`/`debt_out`) hanya jika `affectWalletNow == true`; default `paymentCountsAsExpense = (direction == 'payable' && !affectWalletNow)`.
     - `Future<int> recordDebtPayment({required int debtId, required int amount, required int walletId, int? categoryId, int? transactionDate, String? note})`: atomik; tolak jika diarsip/sudah lunas; buat `expense` (`payment_counts_as_expense == true`, default kategori `'Cicilan & Utang'`) atau `debt_out`/`debt_in` (`payment_counts_as_expense == false`).
     - `Future<void> markDebtClosed(int id)`: set `closedAt` & `updatedAt`.
     - `Future<bool> deleteOrArchiveDebt(int id)`: hapus permanen jika tanpa tx tertaut, selain itu `isArchived = true`.
     - `Stream<List<DebtWithProgress>> watchDebtsWithProgress([DebtFilter filter = const DebtFilter()])`
     - `Stream<ActiveDebtSummary> watchActiveDebtSummary()`
   - Perbarui `wallet_dao.dart`: `watchActiveWalletsWithBalance()` menghitung `debt_in` (`+amount`) dan `debt_out` (`-amount`).
   - Perbarui `transaction_dao.dart`: `TransactionDetail` tambah `Debt? debt`; `watchTransactions(TransactionFilter)` `LEFT JOIN debts` dan cari `d.party_name`; `deleteTransaction(int id)` blokir jika `debtEntryKind == 'disbursement'`; `updateSingleTransaction` blokir jika `existing.debtId != null`.
   - `budget_report_dao.dart`: tidak berubah (tetap `income`/`expense` saja).

4. **Backup JSON v2 & Providers**
   - Perbarui `artha_android/lib/data/backup/json_backup_service.dart`: `currentBackupFormatVersion = 2`; `exportToJsonString()` sertakan `debts` + `debt_id`/`debt_entry_kind` di `transactions`; `restoreFromJsonString()` dukung versi `1` (`debts = []`, kolom debt `null`, pastikan `'Cicilan & Utang'` tersedia) & `2`, validasi relasi/CHECK di memori sebelum replace-all (`transactions -> budgets -> debts -> categories -> wallets`; sisip `wallets -> categories -> debts -> budgets -> transactions`).
   - Buat `artha_android/lib/providers/debt_providers.dart`: `debtDaoProvider`, `activeDebtSummaryProvider`, `debtsWithProgressProvider` (`StreamProvider.family<List<DebtWithProgress>, DebtFilter>`).
   - Jalankan `dart run build_runner build --delete-conflicting-outputs`.

5. **Verifikasi Tahap A (`artha_android/test/data/`)**
   - `database/debt_dao_test.dart`: PayLater cicilan (`expense` + sisa dinamis), utang tunai (`debt_in`/`debt_out` netral budget), piutang, hapus payment kembalikan sisa, blokir hapus disbursement, `markDebtClosed`, `deleteOrArchiveDebt` (hard delete vs soft archive).
   - `database/app_database_test.dart`: uji migrasi DB v1 mentah (wallet + tx + transfer + budget) ke v2, cek data utuh, indeks baru, dan `PRAGMA foreign_key_check` bersih.
   - `backup/json_backup_service_test.dart`: round-trip v2, restore payload v1 backward-compatible, tolak `debt_id` yatim / `debt_entry_kind` invalid.
   - Jalankan `flutter test test/data/`.

## Tahap B — Refactor UI & Fitur Utang/Piutang

1. **Refactor Tab Dompet (`artha_android/lib/features/wallets/`)**
   - Pecah `wallets_settings_screen.dart` menjadi komponen fokus (mis. `wallet_list_section.dart`, `wallet_form_sheet.dart`, `backup_settings_section.dart`, `debt_list_section.dart`) agar tidak monolitik sebelum menambah sub-tab Utang.
   - Tambah segmented toggle pil `Dompet | Utang` di bawah header mustard pada `WalletsSettingsScreen`; ubah aksi tombol kanan header secara kontekstual (`+ Dompet` / `+ Utang`); dukung navigasi langsung ke sub-tab Utang (mis. via provider/query state saat diketuk dari Dashboard).

2. **UI Utang & Piutang (`artha_android/lib/features/wallets/` atau `features/debts/`)**
   - `debt_list_section.dart` + `debt_card.dart`: kartu ringkas `Total Utang` & `Total Piutang` dari `activeDebtSummaryProvider`, filter pil `Aktif | Lunas` terhubung ke `debtsWithProgressProvider`, daftar `DebtCard` (badge arah, progres `paidInstallments/installmentCount` untuk cicilan, sisa nominal `tnum`, jatuh tempo opsional, tombol aksi 1 ketuk `Bayar`/`Terima`, menu `Tandai Lunas` & `Hapus/Arsipkan`).
   - `debt_form_sheet.dart`: switch `Utang | Piutang`, `partyName`, `totalAmount`, chip cicilan (`Penuh 1x`, `3x`, `6x`, `12x`, manual), jatuh tempo opsional, saklar *"Pengaruhi saldo dompet sekarang?"* (default OFF untuk `payable`, ON untuk `receivable`; tampilkan pilih dompet saat ON), panggil `DebtDao.createDebt(...)`.
   - `debt_payment_sheet.dart`: 2 tombol instan `Lunasi Penuh` | `Cicil / Sebagian` (saran `ceil(remaining / remainingInstallments)`), pilih Dompet, pilih Kategori `expense` (tampil hanya saat `debt.paymentCountsAsExpense`, default `'Cicilan & Utang'`), panggil `DebtDao.recordDebtPayment(...)`.

3. **Integrasi Dashboard & Tab Transaksi (`lib/features/dashboard/`, `lib/features/transactions/`)**
   - Dashboard: tambah 1 strip ringkas Utang Aktif di bawah Sisa Budget dari `activeDebtSummaryProvider` (hanya render jika `hasActiveDebts`, ketuk -> pindah ke tab Dompet sub-tab Utang); Total Saldo Bersih tetap hanya likuid dompet aktif.
   - Tab Transaksi: tampilkan `TransactionDetail` dengan `transaction.type == 'debt_in'` / `'debt_out'` memakai badge `Utang`/`Piutang` (warna semantik transfer) & nama pihak dari `detail.debt?.partyName`; tangani error blokir hapus `disbursement` dengan SnackBar arahan ke sub-tab Utang.

4. **Verifikasi Tahap B (`artha_android/test/presentation/`)**
   - Tambah widget test untuk flow tambah utang/piutang, pembayaran cicilan, strip Dashboard kondisional, dan badge di Tab Transaksi, lalu jalankan `flutter analyze` & `flutter test`.

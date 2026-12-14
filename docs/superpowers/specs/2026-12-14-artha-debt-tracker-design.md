# Spec: Artha Android v1.2 - Utang & Piutang Fleksibel

## 1. Tujuan & Batasan
- Tambah pelacak Utang (termasuk cicilan PayLater) & Piutang (talangan/pinjaman teman) dalam satu fitur ringkas.
- Tetap 4 tab bottom nav, offline-first, nominal INTEGER 64-bit Rupiah utuh, gaya Warm Retro (Light) & Pine Night (Dark).
- Non-goals: bunga majemuk, denda otomatis, jadwal termin per tanggal, notifikasi lokal, kontak HP.

## 2. Skema DB v2 (Drift, `schemaVersion: 2`)
### Tabel Baru: `debts`
- `id` PK autoincrement
- `direction` TEXT CHECK (`'payable'`, `'receivable'`)
- `party_name` TEXT NOT NULL
- `total_amount` INT NOT NULL CHECK (> 0)
- `installment_count` INT NULL CHECK (NULL OR >= 1)
- `due_date` INT NULL (epoch ms)
- `payment_counts_as_expense` INT NOT NULL DEFAULT 0 CHECK (0, 1)
- `note` TEXT NULL
- `closed_at` INT NULL (lunas manual)
- `is_archived` INT NOT NULL DEFAULT 0 CHECK (0, 1)
- `created_at` INT NOT NULL, `updated_at` INT NOT NULL
- Index: `idx_debts_active(is_archived, closed_at, direction)`

### Perubahan `transactions`
- Tambah `debt_id` INT NULL REFERENCES `debts(id)` ON DELETE RESTRICT
- Tambah `debt_entry_kind` TEXT NULL CHECK (NULL OR IN (`'disbursement'`, `'payment'`))
- Perluas `type` CHECK: `('income', 'expense', 'transfer', 'debt_in', 'debt_out')`
- Aturan CHECK kombinasi:
  - `transfer`: `destination_wallet_id != wallet_id`, `category_id IS NULL`, `debt_id IS NULL`, `debt_entry_kind IS NULL`
  - `income`: `destination_wallet_id IS NULL`, `category_id IS NOT NULL`, `debt_id IS NULL`, `debt_entry_kind IS NULL`
  - `expense`: `destination_wallet_id IS NULL`, `category_id IS NOT NULL`, `(debt_id IS NULL AND debt_entry_kind IS NULL)` OR `(debt_id IS NOT NULL AND debt_entry_kind = 'payment')`
  - `debt_in` / `debt_out`: `destination_wallet_id IS NULL`, `category_id IS NULL`, `debt_id IS NOT NULL`, `debt_entry_kind IN ('disbursement', 'payment')`
- Index: `idx_tx_debt(debt_id, debt_entry_kind)`
- Seed kategori baru (normal, `is_system = 0`): `Cicilan & Utang` (`type: 'expense'`).

## 3. Aturan Domain & Akuntansi
- Sisa utang dihitung dinamis: `paid = SUM(tx.amount WHERE debt_id & debt_entry_kind='payment')`, `remaining = max(0, total - paid)`, `paid_installments = COUNT(...)`.
- Status lunas: `paid >= total_amount` OR `closed_at != null`.
- Soft archive: `deleteOrArchiveDebt(id)` hapus permanen jika belum punya transaksi tertaut, selain itu set `is_archived = 1`.
- Matriks pencatatan:
  1. PayLater / Talangan teman (`payable`, saldo awal OFF): `payment_counts_as_expense = 1`, tidak buat tx awal, bayar buat `expense` (default kategori `Cicilan & Utang`, bisa diganti).
  2. Utang tunai (`payable`, saldo awal ON): `payment_counts_as_expense = 0`, buat `debt_in` (`disbursement`), bayar buat `debt_out` (`payment`).
  3. Piutang/talangi teman (`receivable`, saldo awal ON): `payment_counts_as_expense = 0`, buat `debt_out` (`disbursement`), terima buat `debt_in` (`payment`).
  4. Piutang lama (`receivable`, saldo awal OFF): `payment_counts_as_expense = 0`, tanpa tx awal, terima buat `debt_in` (`payment`).
- `WalletDao`: `+amount` untuk `income`, `debt_in`, `transfer` (dest); `-amount` untuk `expense`, `transfer` (src), `debt_out`.
- `BudgetReportDao`: tetap hanya hitung `income` dan `expense` (`debt_in`/`debt_out` netral).
- `TransactionDao`: hapus `payment` boleh (otomatis kembalikan sisa utang); hapus `disbursement` langsung di Tab Transaksi diblokir dengan pesan arahan ke detail Utang.

## 4. Migrasi Drift (v1 -> v2) & Backup JSON v2
- `onUpgrade` (`from < 2`): `PRAGMA foreign_keys = OFF` -> `createTable(debts)` -> `alterTable(TableMigration(transactions))` -> buat indeks baru -> insert `Cicilan & Utang` (`insertOrIgnore`) -> `PRAGMA foreign_keys = ON` + verifikasi `PRAGMA foreign_key_check`.
- Backup JSON: ekspor `backup_format_version: 2`, `app_schema_version: 2`, tambah array `debts` + field `debt_id`, `debt_entry_kind` pada `transactions`.
- Restore wajib backward-compatible menerima versi `1` (`debts = []`, kolom debt di tx = `null`) dan `2`, validasi relasi di memori sebelum transaksi replace-all (hapus: `transactions -> budgets -> debts -> categories -> wallets`; sisip: `wallets -> categories -> debts -> budgets -> transactions` induk dulu baru child).

## 5. UI Delta (Tetap 4 Tab & FAB 3 Mode)
- Refactor `artha_android/lib/features/wallets/wallets_settings_screen.dart` menjadi beberapa widget file sebelum menambah sub-tab Utang.
- Tab Dompet: tambah segmented toggle pil `Dompet | Utang` di bawah header mustard; tombol header kanan berubah kontekstual (`+ Dompet` / `+ Utang`).
- Sub-tab Utang: kartu ringkas `Total Utang` & `Total Piutang`, filter `Aktif | Lunas`, daftar `DebtCard` (badge arah, progres `1/3` khusus cicilan, sisa `tnum`, jatuh tempo opsional, tombol 1 ketuk `Bayar`/`Terima`).
- `DebtFormSheet`: switch `Utang | Piutang`, Nama Pihak, Total Nominal, chip cicilan opsional (`Penuh 1x`, `3x`, `6x`, `12x`, manual), Jatuh Tempo opsional, saklar "Pengaruhi saldo dompet sekarang?" (default OFF untuk Utang, ON untuk Piutang; tampilkan pilih dompet hanya saat ON).
- `DebtPaymentSheet`: 2 tombol instan `Lunasi Penuh` | `Cicil / Sebagian` (saran otomatis `ceil(sisa / sisa_tenor)`), pilih Dompet, pilih Kategori (tampil hanya jika `payment_counts_as_expense == 1`).
- Dashboard: 1 strip ringkas Utang Aktif di bawah Sisa Budget, HANYA tampil jika ada utang/piutang belum lunas (ketuk -> buka sub-tab Utang). Total Saldo Bersih tetap likuid dompet aktif.
- Tab Transaksi: tampilkan `debt_in`/`debt_out` dengan badge `Utang`/`Piutang` memakai warna semantik transfer.
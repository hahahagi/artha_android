# Artha Android MVP Implementation Plan

**For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (- [ ]) syntax for tracking.

**Tujuan:** Membangun aplikasi Android offline-first untuk pencatatan cashflow pribadi dengan model Multi-Wallet, transfer antar dompet (termasuk biaya admin opsional), budgeting bulanan per kategori, dan backup/restore JSON berversi yang aman.

**Arsitektur:** Aplikasi menerapkan arsitektur feature-first dengan aliran data reaktif satu arah. SQLite lokal dikelola melalui Drift ORM (`PRAGMA foreign_keys = ON`, saldo dompet dihitung dinamis dari agregasi transaksi), diekspos sebagai Stream ke provider Riverpod manual, dan dirender dengan Flutter Material 3 di atas GoRouter (StatefulShellRoute).

**Tech Stack:**

| Komponen | Versi | Catatan |
| --- | --- | --- |
| Flutter | — | Material 3 |
| Drift | `^2.35.4` | ORM SQLite |
| drift_flutter | `^0.3.1` | Database produksi |
| drift_dev | `^2.35.3` | Generator kode |
| flutter_riverpod | `^3.5.0` | Dart SDK 3.12+; gunakan `^3.3.2` untuk Dart 3.7–3.11 |
| go_router | `^18.1.5` | Navigasi |
| fl_chart | `^1.3.2` | Grafik |
| file_picker | `^13.5.0` | Dart SDK 3.10+ |
| intl | `^0.20.2` | Format angka dan tanggal |

**Spesifikasi:** `docs/superpowers/specs/2026-12-07-artha-android-design.md` (target path dokumen desain di repositori lokal).

## Batasan Umum

- Aplikasi 100% gratis dan offline-first tanpa backend, autentikasi akun, atau biaya Play Console.
- Instalasi dan pembaruan APK pribadi wajib memakai file release keystore yang sama dan disarankan melalui `adb install -r app-release.apk` (bebas syarat _Android Developer Verification_), atau lewat akun gratis _Limited Distribution_ / _Advanced Flow_ jika menginstal file APK langsung di HP.
- Semua nominal uang disimpan sebagai INTEGER 64-bit dalam satuan Rupiah utuh (dilarang memakai REAL/double) dengan nilai selalu lebih dari 0.
- `PRAGMA foreign_keys = ON`; wajib dieksekusi di MigrationStrategy.beforeOpen pada setiap koneksi SQLite.
- Jangan menambahkan sqlite3_flutter_libs (sudah EOL); gunakan drift_flutter untuk produksi dan NativeDatabase.memory() untuk pengujian.
- Gunakan file_picker versi ^13.5.0 dengan API v12+ (FilePicker.pickFile(), PlatformFile.readAsBytes(), FilePicker.saveFile() yang mengembalikan Uri?) tanpa meminta izin storage lama.
- Saldo dompet boleh minus (tidak memblokir input transaksi) dan harus ditandai warna merah di UI.
- Dompet dan kategori yang sudah direferensikan transaksi/budget tidak boleh dihapus permanen (ON DELETE RESTRICT), melainkan dialihkan ke soft-archive (isArchived = true).

## Fokus Review

- **Transfer ke dompet yang sama atau nominal nol/negatif:** Input transfer dengan destinationWalletId == walletId, amount kurang dari atau sama dengan 0, atau adminFee kurang dari 0 harus ditolak dengan ArgumentError sebelum menyentuh SQLite (diuji pada Task 3).
- **Edit dan hapus transfer yang terikat biaya admin:** Mengubah biaya admin dari ada menjadi 0 (atau sebaliknya) pada updateTransfer wajib memperbarui atau menghapus baris expense anak secara atomik, dan menghapus transfer induk wajib menghapus baris biaya admin melalui ON DELETE CASCADE (diuji pada Task 3).
- **Pokok transfer mencemari laporan bulanan atau progres budget:** Query laporan arus kas dan budget wajib mengecualikan baris type = 'transfer', tetapi tetap menghitung baris expense biaya adminnya (diuji pada Task 4).
- **Penghapusan dompet/kategori yang sudah memiliki riwayat:** deleteOrArchiveWallet dan deleteOrArchiveCategory harus beralih ke soft-archive jika entitas sudah terpakai, dan menolak penghapusan kategori sistem Biaya Admin (diuji pada Task 2).
- **Restore file JSON korup atau referensi ID yatim:** restoreFromJsonString wajib memvalidasi versi format, nilai nominal/tipe, serta kecocokan seluruh foreign key di memori sebelum menghapus data aktif agar database tidak rusak jika file cacat (diuji pada Task 5).

## Struktur Folder

```text
artha_android/
├── pubspec.yaml
├── lib/
│   ├── main.dart
│   ├── app.dart
│   ├── core/
│   │   ├── theme/
│   │   │   └── app_theme.dart                  # Material 3 light/dark + warna semantik
│   │   ├── router/
│   │   │   └── app_router.dart                 # GoRouter StatefulShellRoute (4 tab)
│   │   └── utils/
│   │       ├── currency_formatter.dart        # Format & parse Rupiah utuh
│   │       └── month_period.dart              # Periode YYYY-MM & batas epoch lokal
│   ├── data/
│   │   ├── database/
│   │   │   ├── app_database.dart              # @DriftDatabase, foreign_keys, migrasi
│   │   │   ├── tables/
│   │   │   │   ├── wallets.dart                # Tabel dompet
│   │   │   │   ├── categories.dart             # Tabel kategori
│   │   │   │   ├── transactions.dart           # Transaksi, indeks, CHECK constraint
│   │   │   │   └── budgets.dart                # Tabel budget
│   │   │   └── daos/
│   │   │       ├── wallet_dao.dart             # CRUD, arsip, stream saldo dinamis
│   │   │       ├── category_dao.dart           # CRUD, proteksi sistem, arsip
│   │   │       ├── transaction_dao.dart        # Transaksi & biaya admin atomik
│   │   │       └── budget_report_dao.dart      # Laporan bulanan & CRUD budget
│   │   ├── seed/
│   │   │   └── default_seed_data.dart          # Dompet & kategori, termasuk Biaya Admin
│   │   └── backup/
│   │       └── json_backup_service.dart       # JSON, validasi, restore, FilePicker v13
│   ├── providers/
│   │   ├── database_providers.dart            # Database, DAO, JsonBackupService
│   │   ├── dashboard_providers.dart           # Bulan, dompet, ringkasan, breakdown
│   │   ├── transaction_providers.dart         # Filter & stream daftar transaksi
│   │   └── budget_providers.dart              # Stream progres budget bulanan
│   └── features/
│       ├── dashboard/
│       │   └── dashboard_screen.dart          # Total aset, ringkasan, donut fl_chart
│       ├── transactions/
│       │   ├── transactions_screen.dart       # Riwayat & filter dompet/tipe/pencarian
│       │   └── transaction_form_sheet.dart    # Tambah/edit pengeluaran/pemasukan/transfer
│       ├── budgets/
│       │   └── budgets_screen.dart            # Progres, edit/hapus, salin bulan lalu
│       └── wallets/
│           └── wallets_settings_screen.dart   # Dompet, mutasi, kategori, backup/restore
└── test/
    ├── data/
    │   ├── database/
    │   │   ├── app_database_test.dart
    │   │   ├── wallet_category_dao_test.dart
    │   │   ├── transaction_dao_test.dart
    │   │   └── budget_report_dao_test.dart
    │   └── backup/
    │       └── json_backup_service_test.dart
    └── presentation/
        ├── app_navigation_test.dart
        └── cashflow_flow_widget_test.dart
```

## Task 1: Project Scaffolding, Core Utilities & Database Schema

### Berkas

- Buat: `pubspec.yaml`
- Buat: `lib/core/utils/currency_formatter.dart`
- Buat: `lib/core/utils/month_period.dart`
- Buat: `lib/data/database/tables/wallets.dart`
- Buat: `lib/data/database/tables/categories.dart`
- Buat: `lib/data/database/tables/transactions.dart`
- Buat: `lib/data/database/tables/budgets.dart`
- Buat: `lib/data/seed/default_seed_data.dart`
- Buat: `lib/data/database/app_database.dart`
- Uji: `test/data/database/app_database_test.dart`

### Antarmuka

**Menghasilkan:**

- `String formatRupiah(int amount, {bool withSymbol = true})` di `lib/core/utils/currency_formatter.dart`
- `int parseRupiahInput(String raw)` di `lib/core/utils/currency_formatter.dart`
- `class MonthPeriod (final int year; final int month; String toKey(); DateTime startInclusive(); DateTime endExclusive(); MonthPeriod previous(); MonthPeriod next();)` di `lib/core/utils/month_period.dart`
- `class AppDatabase extends _$AppDatabase with AppDatabase([QueryExecutor? executor]) and int get schemaVersion => 1` di `lib/data/database/app_database.dart`

- [ ] **Step 1: Inisialisasi proyek Flutter & atur dependensi `pubspec.yaml`**

Jalankan:

```powershell
flutter create --org id.hagi.artha --platforms android artha_android
```

Tambahkan dependensi berikut ke `pubspec.yaml` proyek yang dibuat:

```yaml
dependencies:
  drift: ^2.35.4
  drift_flutter: ^0.3.1
  path_provider: ^2.1.6
  flutter_riverpod: ^3.5.0
  go_router: ^18.1.5
  fl_chart: ^1.3.2
  file_picker: ^13.5.0
  intl: ^0.20.2

dev_dependencies:
  drift_dev: ^2.35.3
  build_runner: ^2.16.2
```

Gunakan `flutter_riverpod: ^3.3.2` jika Dart SDK di bawah 3.12, sesuai catatan kompatibilitas pada Tech Stack. Jalankan perintah berikut dari folder proyek:

```powershell
flutter pub get
```

- [ ] **Step 2: Write the failing test**

Buat `test/data/database/app_database_test.dart`:

```dart
import 'package:artha_android/core/utils/currency_formatter.dart';
import 'package:artha_android/core/utils/month_period.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('formatRupiah dan MonthPeriod menghasilkan nilai akurat', () {
    expect(formatRupiah(1250000), 'Rp 1.250.000');
    expect(formatRupiah(-50000), '-Rp 50.000');
    expect(parseRupiahInput('Rp 75.500'), 75500);

    final dec2026 = MonthPeriod(2026, 12);
    expect(dec2026.toKey(), '2026-12');
    expect(dec2026.previous().toKey(), '2026-11');
    expect(dec2026.next().toKey(), '2027-01');
  });

  test('database mengaktifkan foreign_keys dan mengisi seed default', () async {
    final fkResult = await db.customSelect('PRAGMA foreign_keys;').getSingle();
    expect(fkResult.read<int>('foreign_keys'), 1);

    final categories = await db.select(db.categories).get();
    expect(
      categories.any((c) => c.name == 'Biaya Admin' && c.isSystem),
      isTrue,
    );

    final wallets = await db.select(db.wallets).get();
    expect(wallets.length, greaterThanOrEqualTo(2));
  });

  test('CHECK constraint menolak transfer tanpa destinationWalletId', () async {
    final wallet = (await db.select(db.wallets).get()).first;
    final now = DateTime(2026, 12, 7).millisecondsSinceEpoch;

    expect(
      () => db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              type: 'transfer',
              amount: 10000,
              walletId: wallet.id,
              transactionDate: now,
              createdAt: now,
              updatedAt: now,
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
  });
}
```

- [ ] **Step 3: Run test to verify it fails**

Jalankan:

```powershell
flutter test `test/data/database/app_database_test.dart`
```

**Hasil yang diharapkan:** FAIL karena file utilitas dan database belum ada.

- [ ] **Step 4: Implement utilities, Drift tables, seed data, and AppDatabase**

- Implementasikan formatRupiah dan parseRupiahInput di `lib/core/utils/currency_formatter.dart` dengan pemisah ribuan titik (id_ID), menangani tanda minus di depan simbol Rp.
- Implementasikan MonthPeriod di `lib/core/utils/month_period.dart` (tambahkan == dan hashCode agar aman dipakai sebagai state Riverpod).
- Buat tabel Drift di lib/data/database/tables/:
- **Wallets:** kolom id, name, type (CHECK (type IN ('cash', 'bank', 'ewallet', 'other'))), initialBalance, colorHex, iconName, isArchived, createdAt.
- **Categories:** kolom id, name, type (CHECK (type IN ('income', 'expense'))), colorHex, iconName, isSystem, isArchived, dengan uniqueKeys => [{name, type}].
- **Transactions:** kolom id, type, amount (CHECK (amount > 0)), walletId (ON DELETE RESTRICT), destinationWalletId (ON DELETE RESTRICT), categoryId (ON DELETE RESTRICT), parentTransferId (ON DELETE CASCADE), transactionDate, note, createdAt, updatedAt; tambahkan customConstraints untuk memvalidasi aturan eksklusif antara transfer dan income/expense, serta 4 indeks (idx_tx_date_type, idx_tx_wallet, idx_tx_dest_wallet, idx_tx_category_date).
- **Budgets:** kolom id, categoryId (ON DELETE RESTRICT), periodMonth, limitAmount (CHECK (limit_amount > 0)), createdAt, updatedAt, dengan uniqueKeys => [{categoryId, periodMonth}].
- Buat seedDefaultData(AppDatabase db) di `lib/data/seed/default_seed_data.dart` yang mengisi minimal 2 dompet (Tunai, Rekening Bank), kategori sistem Biaya Admin (type: 'expense', isSystem: true), serta kategori dasar (Makan & Minum, Transportasi, Tagihan, Belanja, Gaji, Lainnya).
- Buat AppDatabase di `lib/data/database/app_database.dart` yang membuka driftDatabase(name: 'artha_cashflow') jika executor == null, menjalankan `PRAGMA foreign_keys = ON`; di beforeOpen, dan memanggil seedDefaultData(this) di onCreate.
- Jalankan `dart run build_runner build --delete-conflicting-outputs`.

- [ ] **Step 5: Run test to verify it passes**

Jalankan:

```powershell
flutter test `test/data/database/app_database_test.dart`
```

**Hasil yang diharapkan:** PASS (3 tests passed).

- [ ] **Step 6: Commit manual (oleh pengguna)**

```powershell
git add pubspec.yaml pubspec.lock lib/core/utils lib/data/database lib/data/seed test/data/database/app_database_test.dart
git commit -m "feat: setup drift schema, constraints, utilities, and default seed data"
```

## Task 2: Wallet & Category DAO + Derived Balance Calculation

### Berkas

- Buat: `lib/data/database/daos/wallet_dao.dart`
- Buat: `lib/data/database/daos/category_dao.dart`
- Ubah: `lib/data/database/app_database.dart` (daftarkan WalletDao dan CategoryDao)
- Uji: `test/data/database/wallet_category_dao_test.dart`

### Antarmuka

**Menggunakan:** AppDatabase, Wallets, Categories, Transactions, Budgets dari Task 1.

**Menghasilkan:**

- `class WalletWithBalance (final Wallet wallet; final int currentBalance;)` di `lib/data/database/daos/wallet_dao.dart`
- `Stream<List<WalletWithBalance>> watchActiveWalletsWithBalance()` di WalletDao
- `Future<int> createWallet({required String name, required String type, required int initialBalance, required String colorHex, required String iconName})` di WalletDao
- `Future<void> updateWallet(int id, {required String name, required String type, required int initialBalance, required String colorHex, required String iconName})` di WalletDao
- `Future<bool> deleteOrArchiveWallet(int id)` (true = hapus permanen, false = soft-archive) in WalletDao
- `Stream<List<Category>> watchActiveCategories({String? type, bool includeSystem = false})` di CategoryDao
- `Future<int> createCategory({required String name, required String type, required String colorHex, required String iconName})` di CategoryDao
- `Future<bool> deleteOrArchiveCategory(int id)` (lempar StateError jika isSystem == true) in CategoryDao

- [ ] **Step 1: Write the failing test**

Buat `test/data/database/wallet_category_dao_test.dart` (mencakup saldo dinamis minus dan Fokus Review #4):

```dart
import 'package:artha_android/data/database/app_database.dart';
import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'watchActiveWalletsWithBalance menghitung saldo dinamis termasuk saldo minus',
    () async {
      final bankId = await db.walletDao.createWallet(
        name: 'BCA',
        type: 'bank',
        initialBalance: 100000,
        colorHex: '#1565C0',
        iconName: 'account_balance',
      );
      final ewalletId = await db.walletDao.createWallet(
        name: 'GoPay',
        type: 'ewallet',
        initialBalance: 20000,
        colorHex: '#00AA13',
        iconName: 'account_balance_wallet',
      );
      final expenseCat =
          (await db.categoryDao.watchActiveCategories(type: 'expense').first)
              .first;
      final now = DateTime(2026, 12, 7).millisecondsSinceEpoch;

      await db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              type: 'expense',
              amount: 150000,
              walletId: bankId,
              categoryId: Value(expenseCat.id),
              transactionDate: now,
              createdAt: now,
              updatedAt: now,
            ),
          );

      await db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              type: 'transfer',
              amount: 30000,
              walletId: bankId,
              destinationWalletId: Value(ewalletId),
              transactionDate: now,
              createdAt: now,
              updatedAt: now,
            ),
          );

      final wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
      expect(
        wallets.firstWhere((w) => w.wallet.id == bankId).currentBalance,
        -80000,
      );
      expect(
        wallets.firstWhere((w) => w.wallet.id == ewalletId).currentBalance,
        50000,
      );
    },
  );

  test(
    'deleteOrArchive menolak kategori sistem dan mengarsipkan entitas yang sudah terpakai',
    () async {
      final wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
      final walletId = wallets.first.wallet.id;
      final userCat =
          (await db.categoryDao.watchActiveCategories(type: 'expense').first)
              .first;
      final systemCat =
          (await db.categoryDao
                  .watchActiveCategories(type: 'expense', includeSystem: true)
                  .first)
              .firstWhere((c) => c.isSystem);
      final now = DateTime(2026, 12, 7).millisecondsSinceEpoch;

      await db
          .into(db.transactions)
          .insert(
            TransactionsCompanion.insert(
              type: 'expense',
              amount: 25000,
              walletId: walletId,
              categoryId: Value(userCat.id),
              transactionDate: now,
              createdAt: now,
              updatedAt: now,
            ),
          );

      expect(
        () => db.categoryDao.deleteOrArchiveCategory(systemCat.id),
        throwsStateError,
      );
      expect(await db.walletDao.deleteOrArchiveWallet(walletId), isFalse);
      expect(await db.categoryDao.deleteOrArchiveCategory(userCat.id), isFalse);
      final activeWallets = await db.walletDao
          .watchActiveWalletsWithBalance()
          .first;
      expect(activeWallets.any((w) => w.wallet.id == walletId), isFalse);
      expect((await db.select(db.transactions).get()).length, 1);
    },
  );
}
```

- [ ] **Step 2: Run test to verify it fails**

Jalankan:

```powershell
flutter test `test/data/database/wallet_category_dao_test.dart`
```

**Hasil yang diharapkan:** FAIL karena WalletDao dan CategoryDao belum didefinisikan.

- [ ] **Step 3: Implement WalletDao and CategoryDao**

- Di `lib/data/database/daos/wallet_dao.dart`: implementasikan watchActiveWalletsWithBalance() dengan customSelect(..., readsFrom: {wallets, transactions}).watch() yang menghitung saldo berikut:

```sql
w.initial_balance + COALESCE(
  SUM(
    CASE
      WHEN t.wallet_id = w.id AND t.type = 'income' THEN t.amount
      WHEN t.wallet_id = w.id AND t.type IN ('expense', 'transfer') THEN -t.amount
      WHEN t.destination_wallet_id = w.id AND t.type = 'transfer' THEN t.amount
      ELSE 0
    END
  ),
  0
)
```

- Di deleteOrArchiveWallet(int id): hitung jumlah baris pada transactions di mana walletId == id atau destinationWalletId == id; jika 0 maka delete, jika lebih dari 0 maka update isArchived = true dan return false.
- Di `lib/data/database/daos/category_dao.dart`: implementasikan watchActiveCategories({String? type, bool includeSystem = false}) dan deleteOrArchiveCategory(int id) yang mengecek isSystem, lalu mengecek keterikatan di transactions maupun budgets sebelum menentukan hapus permanen atau soft-archive.
- Daftarkan kedua DAO ke AppDatabase dan jalankan `dart run build_runner build --delete-conflicting-outputs`.

- [ ] **Step 4: Run test to verify it passes**

Jalankan:

```powershell
flutter test `test/data/database/wallet_category_dao_test.dart`
```

**Hasil yang diharapkan:** PASS.

- [ ] **Step 5: Commit manual (oleh pengguna)**

```powershell
git add lib/data/database test/data/database/wallet_category_dao_test.dart
git commit -m "feat: add WalletDao and CategoryDao with derived balances and soft-archive"
```

## Task 3: Transaction DAO (Income, Expense, Atomic Transfer Create/Update/Delete)

### Berkas

- Buat: `lib/data/database/daos/transaction_dao.dart`
- Ubah: `lib/data/database/app_database.dart` (daftarkan TransactionDao)
- Uji: `test/data/database/transaction_dao_test.dart`

### Antarmuka

**Menggunakan:** AppDatabase, Transactions, Wallets, Categories, MonthPeriod dari Task 1-2.

**Menghasilkan:**

- `class TransactionFilter (final MonthPeriod? period; final int? walletId; final String? type; final String? searchQuery;)` di `lib/data/database/daos/transaction_dao.dart`
- `class TransactionDetail (final Transaction transaction; final Wallet wallet; final Wallet? destinationWallet; final Category? category; final Transaction? linkedAdminFee;)` di `lib/data/database/daos/transaction_dao.dart`
- `Future<int> recordSingleTransaction({required String type, required int amount, required int walletId, required int categoryId, required int transactionDate, String? note})` di TransactionDao
- `Future<int> recordTransfer({required int amount, required int sourceWalletId, required int destinationWalletId, int adminFee = 0, required int transactionDate, String? note})` di TransactionDao
- `Future<void> updateSingleTransaction(int id, {required String type, required int amount, required int walletId, required int categoryId, required int transactionDate, String? note})` di TransactionDao
- `Future<void> updateTransfer(int id, {required int amount, required int sourceWalletId, required int destinationWalletId, int adminFee = 0, required int transactionDate, String? note})` di TransactionDao
- `Future<void> deleteTransaction(int id)` di TransactionDao
- `Stream<List<TransactionDetail>> watchTransactions(TransactionFilter filter)` di TransactionDao

- [ ] **Step 1: Write the failing test**

Buat `test/data/database/transaction_dao_test.dart` (mencakup Fokus Review #1 dan #2 termasuk updateTransfer):

```dart
import 'package:artha_android/core/utils/month_period.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/data/database/daos/transaction_dao.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'recordTransfer menolak dompet asal sama dengan tujuan atau nominal tidak valid',
    () async {
      final wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
      final w1 = wallets[0].wallet.id;
      final w2 = wallets[1].wallet.id;
      final now = DateTime(2026, 12, 7).millisecondsSinceEpoch;

      expect(
        () => db.transactionDao.recordTransfer(
          amount: 50000,
          sourceWalletId: w1,
          destinationWalletId: w1,
          transactionDate: now,
        ),
        throwsArgumentError,
      );

      expect(
        () => db.transactionDao.recordTransfer(
          amount: 0,
          sourceWalletId: w1,
          destinationWalletId: w2,
          transactionDate: now,
        ),
        throwsArgumentError,
      );

      expect(
        () => db.transactionDao.recordTransfer(
          amount: 50000,
          sourceWalletId: w1,
          destinationWalletId: w2,
          adminFee: -1000,
          transactionDate: now,
        ),
        throwsArgumentError,
      );
    },
  );

  test(
    'recordTransfer, updateTransfer, dan deleteTransaction menjaga sinkronisasi biaya admin atomik',
    () async {
      final srcId = await db.walletDao.createWallet(
        name: 'Mandiri',
        type: 'bank',
        initialBalance: 500000,
        colorHex: '#003D79',
        iconName: 'account_balance',
      );
      final dstId = await db.walletDao.createWallet(
        name: 'OVO',
        type: 'ewallet',
        initialBalance: 0,
        colorHex: '#4C3494',
        iconName: 'account_balance_wallet',
      );
      final now = DateTime(2026, 12, 7).millisecondsSinceEpoch;
      final transferId = await db.transactionDao.recordTransfer(
        amount: 100000,
        sourceWalletId: srcId,
        destinationWalletId: dstId,
        adminFee: 2500,
        transactionDate: now,
        note: 'Top up OVO',
      );
      var wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
      expect(
        wallets.firstWhere((w) => w.wallet.id == srcId).currentBalance,
        397500,
      );
      expect(
        wallets.firstWhere((w) => w.wallet.id == dstId).currentBalance,
        100000,
      ); // Edit transfer: ubah nominal ke 150.000 dan hapus biaya admin menjadi 0
      await db.transactionDao.updateTransfer(
        transferId,
        amount: 150000,
        sourceWalletId: srcId,
        destinationWalletId: dstId,
        adminFee: 0,
        transactionDate: now,
        note: 'Top up OVO bebas admin',
      );

      wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
      expect(
        wallets.firstWhere((w) => w.wallet.id == srcId).currentBalance,
        350000,
      );
      expect(
        wallets.firstWhere((w) => w.wallet.id == dstId).currentBalance,
        150000,
      );
      expect((await db.select(db.transactions).get()).length, 1);

      // Tambahkan lagi biaya admin 6.500 lalu hapus transfer induk -> keduanya hilang via CASCADE
      await db.transactionDao.updateTransfer(
        transferId,
        amount: 150000,
        sourceWalletId: srcId,
        destinationWalletId: dstId,
        adminFee: 6500,
        transactionDate: now,
      );

      expect((await db.select(db.transactions).get()).length, 2);

      await db.transactionDao.deleteTransaction(transferId);
      expect(await db.select(db.transactions).get(), isEmpty);

      wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
      expect(
        wallets.firstWhere((w) => w.wallet.id == srcId).currentBalance,
        500000,
      );
      expect(wallets.firstWhere((w) => w.wallet.id == dstId).currentBalance, 0);
    },
  );
}
```

- [ ] **Step 2: Run test to verify it fails**

Jalankan:

```powershell
flutter test `test/data/database/transaction_dao_test.dart`
```

**Hasil yang diharapkan:** FAIL karena TransactionDao belum ada.

- [ ] **Step 3: Implement TransactionDao**

- Buat @DriftAccessor(tables: [Transactions, Wallets, Categories]) class TransactionDao extends `DatabaseAccessor<AppDatabase>` with _$TransactionDaoMixin di `lib/data/database/daos/transaction_dao.dart`.
- Validasi parameter sebelum transaksi pada recordSingleTransaction, updateSingleTransaction, recordTransfer, dan updateTransfer (amount lebih dari 0, adminFee minimal 0, sourceWalletId != destinationWalletId).
- Di recordTransfer dan updateTransfer, bungkus semua operasi dalam transaction(() async { ... }): sinkronkan baris expense anak (parentTransferId == transferId) dengan kategori sistem 'Biaya Admin' (insert jika sebelumnya tidak ada dan adminFee lebih dari 0; update jika sudah ada dan adminFee lebih dari 0; delete jika adminFee == 0).
- Di watchTransactions(TransactionFilter filter): sembunyikan baris anak (parentTransferId != null) dari daftar utama, tetapi gabungkan sebagai linkedAdminFee pada objek TransactionDetail milik transfer induknya; dukung filter periode bulan, dompet (cocokkan walletId maupun destinationWalletId), tipe, dan pencarian teks note (case-insensitive).
- Daftarkan ke AppDatabase dan jalankan `dart run build_runner build --delete-conflicting-outputs`.

- [ ] **Step 4: Run test to verify it passes**

Jalankan:

```powershell
flutter test `test/data/database/transaction_dao_test.dart`
```

**Hasil yang diharapkan:** PASS.

- [ ] **Step 5: Commit manual (oleh pengguna)**

```powershell
git add lib/data/database test/data/database/transaction_dao_test.dart
git commit -m "feat: add TransactionDao with atomic transfer create, update, and cascade delete"
```

## Task 4: Monthly Cashflow Summary & Budgeting DAO

### Berkas

- Buat: `lib/data/database/daos/budget_report_dao.dart`
- Ubah: `lib/data/database/app_database.dart` (daftarkan BudgetReportDao)
- Uji: `test/data/database/budget_report_dao_test.dart`

### Antarmuka

**Menggunakan:** AppDatabase, Transactions, Categories, Budgets, MonthPeriod dari Task 1-3.

**Menghasilkan:**

- `class MonthlyCashflowSummary (final int totalIncome; final int totalExpense; int get netCashflow => totalIncome - totalExpense;)`
- `class CategorySpend (final Category category; final int totalAmount; final double percentage;)`
- `enum BudgetHealth { safe, warning, over }`
- `class BudgetStatus (final Budget budget; final Category category; final int spentAmount; double get ratio; int get remainingAmount; BudgetHealth get health;)`
- `Stream<MonthlyCashflowSummary> watchMonthlySummary(MonthPeriod period)`
- `Stream<List<CategorySpend>> watchMonthlyExpenseBreakdown(MonthPeriod period)`
- `Stream<List<BudgetStatus>> watchMonthlyBudgets(MonthPeriod period)`
- `Future<void> upsertBudget({required int categoryId, required MonthPeriod period, required int limitAmount})`
- `Future<void> deleteBudget(int budgetId)`
- `Future<int> copyBudgetsFromPreviousMonth(MonthPeriod targetPeriod)`

- [ ] **Step 1: Write the failing test**

Buat `test/data/database/budget_report_dao_test.dart` (mencakup Fokus Review #3, hapus budget, dan salin bulan lalu):

```dart
import 'package:artha_android/core/utils/month_period.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/data/database/daos/budget_report_dao.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'laporan bulanan & progres budget mengecualikan pokok transfer tetapi menghitung biaya admin',
    () async {
      final wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
      final w1 = wallets[0].wallet.id;
      final w2 = wallets[1].wallet.id;
      final incomeCat =
          (await db.categoryDao.watchActiveCategories(type: 'income').first)
              .first;

      final foodCat =
          (await db.categoryDao.watchActiveCategories(type: 'expense').first)
              .first;
      final period = MonthPeriod(2026, 12);
      final txDate = DateTime(2026, 12, 10).millisecondsSinceEpoch;

      await db.budgetReportDao.upsertBudget(
        categoryId: foodCat.id,
        period: period,

        limitAmount: 500000,
      );
      await db.transactionDao.recordSingleTransaction(
        type: 'income',
        amount: 3000000,
        walletId: w1,
        categoryId: incomeCat.id,
        transactionDate: txDate,
      );
      await db.transactionDao.recordSingleTransaction(
        type: 'expense',
        amount: 425000,
        walletId: w1,
        categoryId: foodCat.id,
        transactionDate: txDate,
      );
      await db.transactionDao.recordTransfer(
        amount: 1000000,
        sourceWalletId: w1,
        destinationWalletId: w2,
        adminFee: 2500,
        transactionDate: txDate,
      );
      final summary = await db.budgetReportDao
          .watchMonthlySummary(period)
          .first;
      expect(summary.totalIncome, 3000000);
      expect(summary.totalExpense, 427500);
      expect(summary.netCashflow, 2572500);
      final budgets = await db.budgetReportDao
          .watchMonthlyBudgets(period)
          .first;
      expect(budgets.length, 1);
      expect(budgets.first.spentAmount, 425000);
      expect(budgets.first.health, BudgetHealth.warning);
      await db.budgetReportDao.deleteBudget(budgets.first.budget.id);
      expect(
        await db.budgetReportDao.watchMonthlyBudgets(period).first,
        isEmpty,
      );
    },
  );

  test(
    'copyBudgetsFromPreviousMonth menyalin target tanpa menimpa kategori yang sudah ada',
    () async {
      final cats = await db.categoryDao
          .watchActiveCategories(type: 'expense')
          .first;
      final nov = MonthPeriod(2026, 11);
      final dec = MonthPeriod(2026, 12);

      await db.budgetReportDao.upsertBudget(
        categoryId: cats[0].id,
        period: nov,
        limitAmount: 300000,
      );

      await db.budgetReportDao.upsertBudget(
        categoryId: cats[1].id,
        period: nov,
        limitAmount: 200000,
      );

      await db.budgetReportDao.upsertBudget(
        categoryId: cats[0].id,
        period: dec,
        limitAmount: 450000,
      );

      final copiedCount = await db.budgetReportDao.copyBudgetsFromPreviousMonth(
        dec,
      );
      expect(copiedCount, 1);

      final decBudgets = await db.budgetReportDao
          .watchMonthlyBudgets(dec)
          .first;
      expect(
        decBudgets
            .firstWhere((b) => b.category.id == cats[0].id)
            .budget
            .limitAmount,
        450000,
      );
      expect(
        decBudgets
            .firstWhere((b) => b.category.id == cats[1].id)
            .budget
            .limitAmount,
        200000,
      );
    },
  );
}
```

- [ ] **Step 2: Run test to verify it fails**

Jalankan:

```powershell
flutter test `test/data/database/budget_report_dao_test.dart`
```

**Hasil yang diharapkan:** FAIL karena BudgetReportDao belum ada.

- [ ] **Step 3: Implement BudgetReportDao**

- Buat @DriftAccessor(tables: [Transactions, Categories, Budgets]) class BudgetReportDao extends `DatabaseAccessor<AppDatabase>` with _$BudgetReportDaoMixin di `lib/data/database/daos/budget_report_dao.dart`.
- Gunakan rentang transactionDate mulai period.startInclusive().millisecondsSinceEpoch (inklusif) hingga sebelum period.endExclusive().millisecondsSinceEpoch (eksklusif).
- Hanya agregasikan type = 'income' dan type = 'expense'.
- Aturan BudgetHealth: jika spentAmount lebih dari limitAmount maka BudgetHealth.over; jika spentAmount * 100 minimal limitAmount * 80 maka BudgetHealth.warning; sisanya BudgetHealth.safe.
- Implementasikan upsertBudget (pakai onConflict: DoUpdate pada target (categoryId, periodMonth)), deleteBudget, dan copyBudgetsFromPreviousMonth (InsertMode.insertOrIgnore dalam transaction()).
- Daftarkan ke AppDatabase dan jalankan `dart run build_runner build --delete-conflicting-outputs`.

- [ ] **Step 4: Run test to verify it passes**

Jalankan:

```powershell
flutter test `test/data/database/budget_report_dao_test.dart`
```

**Hasil yang diharapkan:** PASS.

- [ ] **Step 5: Commit manual (oleh pengguna)**

```powershell
git add lib/data/database test/data/database/budget_report_dao_test.dart
git commit -m "feat: add BudgetReportDao for monthly cashflow metrics and category budgets"
```

## Task 5: Versioned JSON Backup & Atomic Restore Service (file_picker v13 API)

### Berkas

- Buat: `lib/data/backup/json_backup_service.dart`
- Uji: `test/data/backup/json_backup_service_test.dart`

### Antarmuka

**Menggunakan:** AppDatabase, seluruh tabel dari Task 1.

**Menghasilkan:**

- `class BackupValidationException implements Exception (final String message;)`
- `class JsonBackupService`, dengan metode berikut:
  - `Future<String> exportToJsonString()`
  - `Future<void> restoreFromJsonString(String rawJson)`
  - `Future<Uri?> exportWithFilePicker()` (mengembalikan Uri? hasil FilePicker.saveFile)
  - `Future<bool> importWithFilePicker()` (memakai FilePicker.pickFile lalu file.readAsBytes())

- [ ] **Step 1: Write the failing test**

Buat `test/data/backup/json_backup_service_test.dart` (mencakup round-trip transfer dengan biaya admin dan Fokus Review #5):

```dart
import 'dart:convert';

import 'package:artha_android/core/utils/month_period.dart';
import 'package:artha_android/data/backup/json_backup_service.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:drift/native.dart';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late JsonBackupService backupService;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    backupService = JsonBackupService(db);
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'export dan restore memulihkan transaksi, transfer berbiaya admin, dan budget secara utuh',
    () async {
      final wallets = await db.walletDao.watchActiveWalletsWithBalance().first;
      final cat =
          (await db.categoryDao.watchActiveCategories(type: 'expense').first)
              .first;
      final now = DateTime(2026, 12, 7).millisecondsSinceEpoch;

      await db.transactionDao.recordTransfer(
        amount: 100000,
        sourceWalletId: wallets[0].wallet.id,
        destinationWalletId: wallets[1].wallet.id,
        adminFee: 2500,
        transactionDate: now,
        note: 'Transfer tes',
      );
      await db.budgetReportDao.upsertBudget(
        categoryId: cat.id,
        period: MonthPeriod(2026, 12),
        limitAmount: 600000,
      );

      final exportedJson = await backupService.exportToJsonString();

      await db.close();
      db = AppDatabase(NativeDatabase.memory());
      backupService = JsonBackupService(db);

      await backupService.restoreFromJsonString(exportedJson);

      final restoredTx = await db.select(db.transactions).get();

      final restoredBudgets = await db.select(db.budgets).get();
      expect(restoredTx.length, 2);
      // 1 induk transfer + 1 child biaya admin
      expect(
        restoredTx.any((t) => t.parentTransferId != null && t.amount == 2500),
        isTrue,
      );
      expect(restoredBudgets.length, 1);
      expect(restoredBudgets.first.limitAmount, 600000);
    },
  );
  test(
    'restoreFromJsonString menolak JSON dengan referensi yatim tanpa mengubah data aktif',
    () async {
      final walletsBefore = await db.select(db.wallets).get();

      final invalidPayload = jsonEncode({
        'backup_format_version': 1,
        'app_schema_version': 1,
        'exported_at': DateTime(2026, 12, 7).toIso8601String(),
        'wallets': [],
        'categories': [],
        'budgets': [],
        'transactions': [
          {
            'id': 1,
            'type': 'expense',
            'amount': 10000,
            'wallet_id': 999,
            'destination_wallet_id': null,
            'category_id': 1,
            'parent_transfer_id': null,
            'transaction_date': 1796601600000,
            'note': 'Corrupt',
            'created_at': 1796601600000,
            'updated_at': 1796601600000,
          },
        ],
      });

      await expectLater(
        backupService.restoreFromJsonString(invalidPayload),
        throwsA(isA<BackupValidationException>()),
      );
      final walletsAfter = await db.select(db.wallets).get();
      expect(walletsAfter.length, walletsBefore.length);
    },
  );
}
```

- [ ] **Step 2: Run test to verify it fails**

Jalankan:

```powershell
flutter test `test/data/backup/json_backup_service_test.dart`
```

**Hasil yang diharapkan:** FAIL karena JsonBackupService belum ada.

- [ ] **Step 3: Implement JsonBackupService using file_picker v13 API**

- Buat `lib/data/backup/json_backup_service.dart`.
- Di exportToJsonString(): baca semua tabel dalam satu transaksi baca dan keluarkan objek JSON dengan kunci backup_format_version: 1, app_schema_version, exported_at, wallets, categories, budgets, transactions.
- Di restoreFromJsonString(String rawJson):

  1. Validasi JSON di memori (versi harus 1, semua list ada, nominal lebih dari 0, seluruh wallet_id, destination_wallet_id, category_id, dan parent_transfer_id merujuk pada ID valid di payload). Lempar BackupValidationException jika gagal sebelum menyentuh SQLite.

  2. Jalankan db.transaction(() async { ... }): hapus tabel urutan anak ke induk (transactions, budgets, categories, wallets), lalu sisipkan kembali urutan induk ke anak (wallets, categories, budgets, transaksi dengan parentTransferId == null lebih dulu, kemudian transaksi dengan parentTransferId != null) sambil mempertahankan ID asli.

- Di exportWithFilePicker(): panggil FilePicker.saveFile(dialogTitle: 'Simpan Backup Artha', fileName: 'artha_backup_$timestamp.json', bytes: Uint8List.fromList(utf8.encode(json))) dan kembalikan Uri?.
- Di importWithFilePicker(): panggil final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['json']); jika file == null return false; baca byte via final bytes = await file.readAsBytes(); lalu decode UTF-8, lalu panggil restoreFromJsonString(...) dan return true.

- [ ] **Step 4: Run test to verify it passes**

Jalankan:

```powershell
flutter test `test/data/backup/json_backup_service_test.dart`
```

**Hasil yang diharapkan:** PASS.

- [ ] **Step 5: Commit manual (oleh pengguna)**

```powershell
git add lib/data/backup/json_backup_service.dart test/data/backup/json_backup_service_test.dart
git commit -m "feat: add versioned JSON backup service compatible with file_picker v13"
```

## Task 6: Riverpod Providers, Material 3 Theme & GoRouter Shell

### Berkas

- Buat: `lib/providers/database_providers.dart`
- Buat: `lib/providers/dashboard_providers.dart`
- Buat: `lib/providers/transaction_providers.dart`
- Buat: `lib/providers/budget_providers.dart`
- Buat: `lib/core/theme/app_theme.dart`
- Buat: `lib/core/router/app_router.dart`
- Buat: `lib/app.dart`
- Buat: `lib/main.dart`
- Uji: `test/presentation/app_navigation_test.dart`

### Antarmuka

**Menggunakan:** AppDatabase, semua DAO, JsonBackupService, dan MonthPeriod dari Task 1-5.

**Menghasilkan:**

- appDatabaseProvider, jsonBackupServiceProvider in `lib/providers/database_providers.dart`
- selectedMonthProvider, activeWalletsProvider, monthlySummaryProvider, monthlyBreakdownProvider in `lib/providers/dashboard_providers.dart`
- transactionFilterProvider, filteredTransactionsProvider in `lib/providers/transaction_providers.dart`
- monthlyBudgetsProvider in `lib/providers/budget_providers.dart`
- `class ArthaApp extends ConsumerWidget` di `lib/app.dart`

- [ ] **Step 1: Write the failing test**

Buat `test/presentation/app_navigation_test.dart`:

```dart
import 'package:artha_android/app.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/providers/database_providers.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'ArthaApp merender 4 tab navigasi dan membuka form transaksi dari FAB',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() async => await db.close());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const ArthaApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Dashboard'), findsWidgets);
      expect(find.text('Transaksi'), findsWidgets);
      expect(find.text('Budget'), findsWidgets);
      expect(find.text('Dompet'), findsWidgets);
      await tester.tap(find.text('Budget').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('Budget Bulan'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      expect(find.text('Catat Transaksi'), findsOneWidget);
    },
  );
}
```

- [ ] **Step 2: Run test to verify it fails**

Jalankan:

```powershell
flutter test `test/presentation/app_navigation_test.dart`
```

**Hasil yang diharapkan:** FAIL karena provider, router, dan ArthaApp belum ada.

- [ ] **Step 3: Implement providers, theme, GoRouter shell, app.dart, and main.dart**

- Daftarkan provider manual Riverpod (Provider, NotifierProvider, StreamProvider) di lib/providers/; pastikan appDatabaseProvider memanggil ref.onDispose(db.close).
- Buat AppTheme di `lib/core/theme/app_theme.dart` dengan Material 3 light/dark theme dan ThemeExtension untuk warna semantik (pemasukan hijau, pengeluaran/saldo minus merah, peringatan budget amber).
- Buat AppRouter di `lib/core/router/app_router.dart` dengan StatefulShellRoute.indexedStack (4 cabang: Dashboard, Transaksi, Budget, Dompet) dan FloatingActionButton yang membuka TransactionFormSheet.
- Buat kerangka awal 4 layar fitur dan TransactionFormSheet yang akan dilengkapi penuh pada Task 7.

- [ ] **Step 4: Run test to verify it passes**

Jalankan:

```powershell
flutter test `test/presentation/app_navigation_test.dart`
```

**Hasil yang diharapkan:** PASS.

- [ ] **Step 5: Commit manual (oleh pengguna)**

```powershell
git add lib/main.dart lib/app.dart lib/core lib/providers lib/features test/presentation/app_navigation_test.dart
git commit -m "feat: configure Riverpod providers, Material 3 theme, and GoRouter navigation shell"
```

## Task 7: Complete MVP Feature Screens & End-to-End Cashflow Widget Tests

### Berkas

- Buat: `lib/features/dashboard/dashboard_screen.dart`
- Buat: `lib/features/transactions/transactions_screen.dart`
- Buat: `lib/features/transactions/transaction_form_sheet.dart`
- Buat: `lib/features/budgets/budgets_screen.dart`
- Buat: `lib/features/wallets/wallets_settings_screen.dart`
- Uji: `test/presentation/cashflow_flow_widget_test.dart`

### Antarmuka

**Menggunakan:** seluruh provider dari Task 6 dan formatter dari Task 1.

**Menghasilkan:** UI lengkap MVP (4 tab utama, modal create/edit transaksi 3 mode, dialog dompet/kategori/budget, dan pemicu backup/restore JSON).

- [ ] **Step 1: Write the failing test**

Buat `test/presentation/cashflow_flow_widget_test.dart`:

```dart
import 'package:artha_android/app.dart';
import 'package:artha_android/data/database/app_database.dart';
import 'package:artha_android/providers/database_providers.dart';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'alur input pengeluaran memperbarui ringkasan dashboard dan daftar transaksi',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() async => await db.close());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
          child: const ArthaApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('tx_amount_field')), '50000');
      await tester.enterText(
        find.byKey(const Key('tx_note_field')),
        'Kopi & makan',
      );
      await tester.tap(find.byKey(const Key('tx_save_button')));
      await tester.pumpAndSettle();

      expect(find.text('Kopi & makan'), findsOneWidget);
      expect(find.textContaining('50.000'), findsWidgets);

      await tester.tap(find.text('Transaksi').last);
      await tester.pumpAndSettle();
      expect(find.text('Kopi & makan'), findsOneWidget);
    },
  );
}
```

- [ ] **Step 2: Run test to verify it fails**

Jalankan:

```powershell
flutter test `test/presentation/cashflow_flow_widget_test.dart`
```

**Hasil yang diharapkan:** FAIL karena form input dan layar fitur belum diimplementasikan penuh.

- [ ] **Step 3: Implement all 4 feature screens and TransactionFormSheet**

#### TransactionFormSheet (`lib/features/transactions/transaction_form_sheet.dart`)

- Menerima TransactionDetail? existing opsional untuk mendukung mode tambah dan mode edit (baik transaksi tunggal maupun transfer).
- `SegmentedButton<String>` untuk mode expense, income, dan transfer.
- Field nominal (Key('tx_amount_field')), pemilih dompet asal, pemilih dompet tujuan + biaya admin opsional (khusus mode transfer), pemilih kategori (khusus expense/income), pemilih tanggal (showDatePicker), catatan (Key('tx_note_field')), dan tombol simpan (Key('tx_save_button')).

#### DashboardScreen (`lib/features/dashboard/dashboard_screen.dart`)

- Pemilih bulan aktif (tombol bulan sebelumnya, label bulan tahun, tombol bulan berikutnya).
- Kartu Total Saldo Bersih (merah jika kurang dari 0), kartu Pemasukan/Pengeluaran/Arus Kas Bersih, donut PieChart (fl_chart) untuk breakdown pengeluaran per kategori, dan 5 transaksi terbaru.

#### TransactionsScreen (`lib/features/transactions/transactions_screen.dart`)

- Filter bulan, dompet, tipe transaksi, dan kolom pencarian catatan.
- Pengelompokan riwayat per tanggal; ketuk item untuk membuka modal detail dengan tombol Edit (membuka TransactionFormSheet(existing: item)) dan Hapus (dengan dialog konfirmasi).

#### BudgetsScreen (`lib/features/budgets/budgets_screen.dart`)

- Ringkasan total budget vs total terpakai bulan aktif.
- Daftar kartu kategori dengan LinearProgressIndicator berwarna dinamis sesuai BudgetHealth, tombol tambah/ubah/hapus budget, dan tombol **"Salin budget bulan lalu"** saat daftar bulan aktif kosong.

#### WalletsSettingsScreen (`lib/features/wallets/wallets_settings_screen.dart`)

- Daftar dompet aktif beserta saldo dinamis (merah jika minus), aksi tambah/edit/arsip, serta bottom sheet mutasi khusus per dompet.
- Menu kelola kategori custom, tombol **Ekspor Backup (JSON)**, dan **Pulihkan Backup (JSON)** dengan dialog konfirmasi replace-all sebelum memanggil importWithFilePicker().

- [ ] **Step 4: Run full analysis and test suite**

Jalankan:

```powershell
flutter analyze
flutter test
```

**Hasil yang diharapkan:** 0 analyzer issues dan seluruh test suite PASS.

- [ ] **Step 5: Commit manual (oleh pengguna)**

```powershell
git add lib/features test/presentation/cashflow_flow_widget_test.dart
git commit -m "feat: implement dashboard, transactions, budgets, wallets, and backup screens"
```

## Pemeriksaan Akhir

1. **Spec coverage:** Seluruh poin desain terpenuhi termasuk skema 4 tabel + foreign key + soft-archive (Task 1-2), multi-wallet derived balance + transfer atomik create/update/delete beserta biaya admin (Task 2-3), laporan bulanan bebas pokok transfer + budget CRUD + salin bulan lalu (Task 4), backup/restore JSON berversi dengan API file_picker v13 yang akurat (Task 5), dan 4 layar utama + form create/edit + grafik fl_chart (Task 6-7).

2. **Review Focus coverage:** Kelima skenario kegagalan paling kritis memiliki unit test otomatis di Task 2, Task 3, Task 4, dan Task 5.

3. **Type & API consistency:** Return type Uri? dan readAsBytes() pada file_picker v13, signature DAO (updateTransfer, deleteBudget), serta seluruh model domain konsisten dari awal hingga akhir.

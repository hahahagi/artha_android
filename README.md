<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./artha_android/assets/icon/splash_mark_dark.png">
  <img src="./artha_android/assets/icon/splash_mark.png" alt="Logo Artha" width="84">
</picture>

# Artha (Android)

Artha adalah aplikasi Android offline-first untuk mencatat arus kas pribadi Multi-Wallet dan mengelola anggaran bulanan langsung di perangkat. Seluruh data disimpan lokal di SQLite tanpa akun dan tanpa server backend.

**Unduh APK:** [artha-v1.0.0.apk](https://github.com/hahahagi/artha_android/releases/download/v1.0.0/artha-v1.0.0.apk) ([daftar semua rilis](https://github.com/hahahagi/artha_android/releases))

## Tampilan Aplikasi

<p align="center">
  <img src="./docs/screenshots/01-dashboard-light.jpg" alt="Layar Dashboard Artha mode terang menampilkan total saldo bersih, pemasukan, pengeluaran, dan grafik tren 6 bulan" width="19%">
  <img src="./docs/screenshots/02-transactions-light.jpg" alt="Layar Riwayat Transaksi Artha mode terang dengan filter bulan, pencarian, filter dompet, dan daftar transaksi per hari" width="19%">
  <img src="./docs/screenshots/03-budget-light.jpg" alt="Layar Budget Bulanan Artha mode terang menampilkan progres anggaran per kategori pengeluaran" width="19%">
  <img src="./docs/screenshots/04-wallets-light.jpg" alt="Layar Dompet dan Pengaturan Artha mode terang menampilkan daftar saldo dompet dan menu backup" width="19%">
  <img src="./docs/screenshots/05-input-light.jpg" alt="Lembar input transaksi Artha mode terang dengan pilihan pengeluaran, pemasukan, dan transfer" width="19%">
</p>

<details>
<summary>Lihat tampilan Dark Mode (Pine Night)</summary>

<p align="center">
  <img src="./docs/screenshots/01-dashboard-dark.jpg" alt="Layar Dashboard Artha mode gelap Pine Night" width="19%">
  <img src="./docs/screenshots/02-transactions-dark.jpg" alt="Layar Riwayat Transaksi Artha mode gelap Pine Night" width="19%">
  <img src="./docs/screenshots/03-budget-dark.jpg" alt="Layar Budget Bulanan Artha mode gelap Pine Night" width="19%">
  <img src="./docs/screenshots/04-wallets-dark.jpg" alt="Layar Dompet dan Pengaturan Artha mode gelap Pine Night" width="19%">
  <img src="./docs/screenshots/05-input-dark.jpg" alt="Lembar input transaksi Artha mode gelap Pine Night" width="19%">
</p>

</details>

## Ruang Lingkup Fitur

Aplikasi ini mencakup fungsi utama yang dibutuhkan untuk pencatatan keuangan harian di satu perangkat:

- Pengelolaan banyak dompet (`cash`, `bank`, `ewallet`, `other`) lengkap dengan kustomisasi warna, ikon, dan saldo awal. Saldo dompet diizinkan bernilai minus agar pencatatan tidak terblokir saat ada selisih catatan atau transaksi lebih dulu masuk daripada penyesuaian saldo.
- Pencatatan pemasukan, pengeluaran, serta transfer antar dompet dengan opsi biaya admin.
- Riwayat transaksi dikelompokkan per tanggal dengan filter bulan, filter dompet, filter jenis transaksi, dan pencarian berdasarkan catatan, kategori, atau nama dompet.
- Budgeting bulanan per kategori pengeluaran beserta persentase pemakaian, grafik tren pengeluaran 6 bulan, tab ringkasan kategori, dan aksi salin anggaran dari bulan sebelumnya.
- Pengelolaan kategori custom (tambah, ubah, dan arsipkan agar histori transaksi lama tidak rusak).
- Ekspor dan pulihkan seluruh data lokal melalui berkas JSON berversi menggunakan pemilih berkas bawaan Android.
- Pengaturan tema Warm Retro (terang), Pine Night (gelap), atau mengikuti pengaturan sistem.

### Yang Sengaja Tidak Dimasukkan (Non-Goals)

- Tidak ada registrasi akun atau autentikasi pengguna.
- Tidak ada sinkronisasi cloud berbayar maupun server backend.
- Tidak ada koneksi langsung ke API perbankan atau penarikan mutasi otomatis.

## Keputusan Teknis & Arsitektur

### Tech Stack

Seluruh daftar berikut mengacu langsung pada konfigurasi di [`artha_android/pubspec.yaml`](./artha_android/pubspec.yaml):

| Komponen | Paket / Versi | Peran |
| :--- | :--- | :--- |
| Framework | Flutter (Dart SDK `^3.9.0`) | UI Android dan logika aplikasi |
| Database Lokal | `drift` `^2.29.0`, `drift_flutter` `^0.2.7` | SQLite lokal dengan query type-safe (`drift_dev` `^2.29.0`) |
| State Management | `flutter_riverpod` `^3.3.2` | Provider reaktif untuk stream DAO dan state filter |
| Navigasi | `go_router` `^17.2.3` | Navigasi 4 tab persisten berbasis `StatefulShellRoute` |
| Grafik | `fl_chart` `^1.3.2` | Grafik kurva tren pengeluaran 6 bulan dan ringkasan budget |
| Berkas Backup | `file_picker` `^11.0.3`, `path_provider` `^2.1.5` | Ekspor dan impor berkas backup JSON lewat SAF Android |
| Format & Ikon | `intl` `^0.20.2`, `material_symbols_icons` `^4.2960.0` | Format mata uang Rupiah, tanggal Indonesia, dan ikon |

### Catatan Arsitektur Utama

1. **Derived Balance**: saldo dompet tidak disimpan sebagai kolom statis yang diperbarui manual. `WalletDao.watchActiveWalletsWithBalance` menghitung `current_balance` langsung dari `wallets.initial_balance` ditambah agregasi transaksi masuk, keluar, dan transfer di tabel `transactions`. Saat transaksi lama diedit atau dihapus, saldo dompet tetap akurat tanpa perlu menulis logika koreksi terpisah.
2. **Atomic Transfer & Admin Fee**: pokok transfer disimpan dengan `type = 'transfer'` sehingga dikecualikan dari total pemasukan maupun pengeluaran bulanan. Jika transfer memiliki biaya admin, `TransactionDao` mencatat biaya tersebut sebagai baris `expense` tertaut lewat `parent_transfer_id` (`ON DELETE CASCADE`) di dalam satu transaksi SQLite. Mengubah atau menghapus transfer otomatis ikut memperbarui atau menghapus biaya adminnya.
3. **Versioned JSON Backup**: fitur backup mengekspor seluruh tabel ke format JSON dengan metadata `backup_format_version` (`1`) dan `app_schema_version` (`1`). Saat restore, payload divalidasi (struktur, tipe, panjang nama, dan keutuhan relasi ID) sebelum mengganti isi tabel secara atomik. Pendekatan ini dipilih dibanding menyalin berkas `.sqlite` mentah agar terhindar dari risiko data korup pada mode WAL dan konflik migrasi skema antar versi aplikasi.

### Skema Database

```mermaid
erDiagram
    wallets {
        int id PK
        text name
        text type
        int initial_balance
        text color_hex
        text icon_name
        bool is_archived
        int created_at
    }

    categories {
        int id PK
        text name
        text type
        text color_hex
        text icon_name
        bool is_system
        bool is_archived
    }

    transactions {
        int id PK
        text type
        int amount
        int wallet_id FK
        int destination_wallet_id FK
        int category_id FK
        int parent_transfer_id FK
        int transaction_date
        text note
        int created_at
        int updated_at
    }

    budgets {
        int id PK
        int category_id FK
        text period_month
        int limit_amount
        int created_at
        int updated_at
    }

    wallets ||--o{ transactions : "wallet_id (RESTRICT)"
    wallets ||--o{ transactions : "destination_wallet_id (RESTRICT)"
    categories ||--o{ transactions : "category_id (RESTRICT)"
    categories ||--o{ budgets : "category_id (RESTRICT)"
    transactions ||--o{ transactions : "parent_transfer_id (CASCADE)"
```

## Menjalankan & Build Lokal

### Prasyarat

- Flutter SDK dengan Dart `^3.9.0` (sesuai `environment.sdk` di [`artha_android/pubspec.yaml`](./artha_android/pubspec.yaml))
- Android SDK dan JDK 11 (sesuai target kompilasi di [`artha_android/android/app/build.gradle.kts`](./artha_android/android/app/build.gradle.kts))

### Langkah Build

Kode aplikasi Flutter berada di direktori `artha_android/`:

```bash
cd artha_android
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter test
flutter build apk --release
```

Hasil build akan tersedia di `artha_android/build/app/outputs/flutter-apk/app-release.apk`. Perhatikan bahwa konfigurasi `buildTypes.release` di [`build.gradle.kts`](./artha_android/android/app/build.gradle.kts) saat ini masih memakai `signingConfigs.getByName("debug")` bawaan template Flutter; siapkan konfigurasi release keystore sendiri sebelum memasang build rilis untuk pemakaian jangka panjang.

> [!WARNING]
> Simpan berkas release keystore dan kredensial penandatanganan APK di tempat yang aman, lalu gunakan keystore yang sama setiap kali membangun versi pembaruan. Saat memperbarui APK secara langsung di perangkat, gunakan `adb install -r path/to/app-release.apk`. Mengganti tanda tangan APK memaksa Android menghapus aplikasi lama beserta seluruh database SQLite lokalnya, jadi pastikan juga rutin mengekspor backup JSON sebelum update besar.

## Catatan Desain & Lisensi

- Dokumentasi warna, tipografi, komponen, dan aturan tampilan Warm Retro (terang) serta Pine Night (gelap) tersedia di [`docs/design/DESIGN.md`](./docs/design/DESIGN.md). Berkas sumber desain antarmuka dan aset brand berada di [`artha-android-ui.figcraft`](./artha-android-ui.figcraft).
- Repositori ini belum menyertakan berkas `LICENSE`. Tambahkan berkas lisensi di root repositori jika proyek ini nantinya akan didistribusikan ke publik.

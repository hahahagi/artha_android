# DESIGN.md: Artha Android (Personal Cashflow & Budgeting)

Dokumen ini adalah sumber acuan tunggal (*single source of truth*) untuk seluruh keputusan UI/UX **Artha Android**. Seluruh frame di Figma dan implementasi kode Flutter di `lib/core/theme/app_theme.dart` wajib mengikuti token, komponen, dan batasan di bawah ini.

---

## 1. Arah Visual & Prinsip Desain (Anti-AI-Slop)

### Gaya Visual: Soft Neo-Retro Color-Blocking
- **Light Mode — *Warm Retro*:** Kanvas krem hangat (`#FAFCE8`), blok warna flat yang tegas (Coral Pink, Mustard Yellow, Pine Teal), kapsul super bulat (`20dp`–`28dp`), garis putus-putus (*dashed*) untuk kartu metrik sekunder, serta grafik kurva halus dengan tooltip pil gelap.
- **Dark Mode — *Pine Night*:** Arang kehijauan hangat (`#141917`) sebagai pengganti hitam pekat agar menyatu alami dengan kanvas teal gelap (`#193832`) dan aksen coral/mustard yang diredam saturasinya.

### Prinsip Inti
1. **Kecepatan input di atas dekorasi:** Mencatat transaksi harian harus selesai dalam 3 sampai 4 ketukan dengan satu tangan.
2. **Warna membawa makna, bukan acak:** Di aplikasi cashflow, warna blok dan semantik dikunci pada peran yang jelas (hijau = pemasukan/aman, kuning mustard = peringatan budget/dompet, coral/merah = pengeluaran/overbudget/minus, biru slate = transfer).
3. **Angka Rupiah selalu sejajar:** Setiap nominal uang dan persentase wajib memakai angka tabular (*monospaced numerals* / `tnum`) agar daftar transaksi rapi saat dipindai vertikal.
4. **Rancang kondisi nyata, bukan hanya *happy path*:** Setiap layar wajib memiliki desain *empty state*, saldo minus, teks kategori panjang (`Transportasi & Parkir`), dan nominal 8–10 digit (`Rp 12.750.000`).

### Daftar Larangan Eksplisit
- **DILARANG** memakai gradien ungu/indigo/neon, efek *glassmorphism* (`BackdropFilter` blur), atau *drop shadow* tebal pada kartu daftar. Gunakan warna flat solid, perbedaan tonal permukaan, dan garis tepi `1dp` (`border/subtle`).
- **DILARANG** menaruh teks putih kecil di atas latar `accent/coral` (`#EC6280`) atau `accent/mustard` (`#F0AE31`). Teks di atas kedua warna tersebut **wajib** memakai warna gelap (`accent/onAccent`: `#1A1D1B` di Light / `#141917` di Dark) agar lolos kontras WCAG 2.1 AA.
- **DILARANG** memakai emoji sebagai ikon kategori, dompet, atau tombol aksi.
- **DILARANG** memakai hitam murni `#000000` sebagai latar dark mode atau putih murni `#FFFFFF` sebagai teks dark mode.
- **DILARANG** menumpuk gelombang (`ClipPath`) berlapis-lapis di dalam daftar yang digulir. Gunakan maksimal **1 header wave statis** per layar dengan `shouldReclip => false`.

---

## 2. Sistem Warna (Light: Warm Retro & Dark: Pine Night)

Seluruh pasangan teks dan latar belakang berikut dirancang memenuhi standar kontras **WCAG 2.1 Level AA** (minimal **4,5:1** untuk teks normal dan **3:1** untuk teks besar serta batas elemen interaktif).

### A. Permukaan, Teks & Aksi Utama (Flutter `ColorScheme`)

| Token Figma | Role Flutter `ColorScheme` | Light (`Warm Retro`) | Dark (`Pine Night`) | Kegunaan |
| :--- | :--- | :--- | :--- | :--- |
| `bg/canvas` | `surface` | `#FAFCE8` | `#141917` | Latar utama Dashboard, Transaksi, Dompet, Modal |
| `bg/card` | `surfaceContainerLowest` (L) / `surfaceContainerLow` (D) | `#FFFFFF` | `#1D2421` | Kartu daftar transaksi, kartu dompet, bottom sheet |
| `bg/subtle` | `surfaceContainerLow` (L) / `surfaceContainer` (D) | `#EEF2D9` | `#262F2B` | Kapsul KPI lembut, chip non-aktif |
| `bg/input` | `surfaceContainer` (L) / `surfaceContainerHigh` (D) | `#E7ECDC` | `#2C3632` | Kolom input nominal, search bar, bottom nav bar |
| `border/subtle` | `outlineVariant` | `#D8DEC3` | `#36433D` | Garis tepi `1dp` kartu dan divider daftar |
| `border/strong` | `outline` | `#6C7360` | `#7E9188` | Garis putus-putus (*dashed*) kartu & border input aktif |
| `text/primary` | `onSurface` | `#1A1D1B` | `#F3F6E6` | Judul layar, angka hero saldo, teks nominal |
| `text/secondary` | `onSurfaceVariant` | `#545B54` | `#A4B0A8` | Tanggal, nama dompet, catatan, metadata |
| `action/primary` | `primary` | `#1A1D1B` | `#F3F6E6` | FAB `+`, tombol pil CTA simpan, tooltip chart, tab aktif |
| `action/onPrimary` | `onPrimary` | `#FAFCE8` | `#141917` | Teks dan ikon di atas `action/primary` |

### B. Warna Blok Brand & Semantik Keuangan (`ThemeExtension<ArthaColors>`)

| Token Figma | Properti Dart | Light (`Warm Retro`) | Dark (`Pine Night`) | Kegunaan |
| :--- | :--- | :--- | :--- | :--- |
| `surface/teal` | `tealSurface` | `#34796B` | `#193832` | Kanvas layar Budget (gaya Leaderboard) |
| `surface/tealSubtle` | `tealSubtle` | `#296357` | `#224A42` | Track progress budget, tab non-aktif di layar teal |
| `surface/onTeal` | `onTeal` | `#FAFCE8` | `#F3F6E6` | Teks utama di atas `surface/teal` |
| `accent/coral` | `coral` | `#EC6280` | `#E06B85` | Header wave Transaksi, bar overbudget, kurva chart |
| `accent/mustard` | `mustard` | `#F0AE31` | `#E5AC41` | Header wave Dompet, bar budget peringatan (80%–100%) |
| `accent/onAccent` | `onAccent` | `#1A1D1B` | `#141917` | Teks wajib di atas `coral` dan `mustard` |
| `semantic/income` | `income` / `incomeContainer` | `#1F6E58` / `#DFF2EA` | `#63D2A6` / `#1A382E` | Angka & badge Pemasukan |
| `semantic/expense` | `expense` / `expenseContainer` | `#C22E4D` / `#FCE6EB` | `#F5849B` / `#3E1F27` | Angka & badge Pengeluaran, saldo minus, overbudget |
| `semantic/warning` | `warning` / `warningContainer` | `#925B00` / `#FDF2D6` | `#F2BE59` / `#3A2D15` | Angka & badge peringatan budget |
| `semantic/transfer` | `transfer` / `transferContainer` | `#2B617A` / `#E2F0F5` | `#78C2E0` / `#19323D` | Angka & badge Transfer antar dompet |

---

## 3. Tipografi & Aturan Angka

### Pilihan Font (100% Gratis, SIL Open Font License 1.1)
- **Font Tunggal:** **Plus Jakarta Sans**.
- **Bundling Offline:** Simpan file `.ttf` statis (`Regular 400`, `Medium 500`, `SemiBold 600`, `Bold 700`) di folder `assets/fonts/` dan daftarkan di `pubspec.yaml` agar 100% offline dan fitur OpenType `tnum` tidak terpotong.

### Skala Tipografi

| Token Figma | Role Flutter `TextTheme` | Size / Line Height | Weight | Tracking | Kegunaan |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `type/amountHero` | `displaySmall` | `36sp / 42sp` | `700` | `-1.0` | Total saldo bersih di Dashboard & nominal besar di form input |
| `type/screenTitle` | `headlineSmall` | `24sp / 30sp` | `700` | `-0.3` | Judul halaman utama |
| `type/sectionTitle` | `titleMedium` | `16sp / 22sp` | `600` | `0.0` | Judul bagian ("Transaksi Terakhir", "Tren Pengeluaran") |
| `type/amountRow` | `titleSmall` | `15sp / 20sp` | `600` | `0.0` | Nominal per baris transaksi, kapsul KPI, & saldo dompet |
| `type/body` | `bodyMedium` | `14sp / 20sp` | `400` | `0.1` | Nama transaksi, catatan, teks dialog |
| `type/label` | `labelMedium` | `12sp / 16sp` | `500` | `0.2` | Tanggal, nama dompet, badge filter, label tab bawah |
| `type/caption` | `labelSmall` | `11sp / 15sp` | `500` | `0.2` | Info mikro ("Termasuk biaya admin Rp 2.500") |

### Aturan Wajib Angka Rupiah
1. **Aktifkan `tnum` pada semua angka uang dan persentase di Flutter:**
   ```dart
   const amountFontFeatures = [FontFeature.tabularFigures()];
   ```
   *(Catatan Figma: karena `openTypeFeatures` bersifat read-only di Plugin API, aktifkan **Tabular lining** secara manual di Type Settings pada `type/amountHero` dan `type/amountRow`.)*
2. **Anti-overflow pada pembesaran teks sistem:** Baris transaksi memakai `Expanded` + `maxLines: 1` + `TextOverflow.ellipsis` pada judul/catatan, sementara nominal uang tidak boleh terpotong (`softWrap: false`).
3. **Konvensi tanda:**
   - Pemasukan: `+Rp 6.500.000` (`semantic/income`).
   - Pengeluaran: `-Rp 45.000` (`semantic/expense`).
   - Transfer: `Rp 100.000` tanpa tanda plus/minus (`semantic/transfer`), dengan sub-label `BCA -> GoPay`.
   - Saldo minus: `-Rp 80.000` (`semantic/expense`).

---

## 4. Layout, Spacing, Shape & Ikonografi

### Kerangka Kanvas (`360 x 800 dp` Compact Mobile)
- **Margin horizontal layar:** `16dp` kiri & kanan (lebar konten efektif `328dp`).
- **Top App Bar:** Tinggi **`64dp`** (set `toolbarHeight: 64` di Flutter agar sinkron 1:1 dengan Figma).
- **Bottom Navigation Bar (`NavigationBar`):** Tinggi **`80dp`**, latar `bg/input`, border atas `1dp` `border/subtle`, pil indikator aktif `64 x 32dp` (`radius: 16dp`).
- **FAB `+`:** Ukuran `56 x 56dp`, `radius: 20dp`, latar `action/primary`, diposisikan `Right: 16dp`, `Bottom: 16dp` di atas Nav Bar.
- **Target sentuh minimal:** Semua tombol, panah bulan, close, swap transfer, dan baris klik minimal **`48 x 48dp`**.

### Skala Sudut (*Shape Scale*)
- `radius/xs`: `4dp` (drag handle, indikator mikro)
- `radius/md`: `16dp` (pil progress dalam budget, field tanggal/catatan)
- `radius/lg`: `20dp`–`22dp` (FAB, kartu dompet, track budget, kotak nominal, kartu dashed)
- `radius/xl`: `24dp`–`28dp` (kapsul KPI, kartu grafik, kartu grup transaksi, bottom sheet atas)
- `radius/full`: `999dp` (segmented control, tombol CTA utama, chip filter, search bar)

### Ikonografi
- **Sumber Ikon:** Material Icons bawaan Flutter (`Icons.<nama>_rounded`, serta varian `_outlined` untuk tab navigasi non-aktif), menggunakan font statis `MaterialIcons-Regular.otf` agar kompatibel penuh dengan icon tree-shaking saat release build.
- **Ukuran baku:** `24dp` untuk navigasi/AppBar/FAB, `20dp` untuk badge lingkaran kategori/dompet (`40 x 40dp`). Gunakan varian terisi (`_rounded`) pada ikon tab aktif dan `_outlined` pada tab non-aktif.

---

## 5. Blueprint 4 Layar Utama & Modal Input Cepat

### Layar 1: Dashboard (Gaya *Learning Plan* Krem)
- **Latar:** `bg/canvas` (`#FAFCE8` / `#141917`).
- **Top Bar:** Sapaan ringkas + tanggal di kiri, pil pemilih bulan `< Des >` di kanan.
- **Hero Saldo:** Label "Total Saldo Bersih" dan nominal `Rp 12.750.000` (`type/amountHero`) langsung di atas kanvas.
- **Kapsul KPI:** 2 kapsul lebar sejajar (`Comp/KpiCapsule`, lebar `158dp`) untuk **Pemasukan** dan **Pengeluaran** bulan aktif (bukan 3 kapsul sempit agar nominal Rupiah 8 digit tidak terpotong). Di bawahnya 1 kartu kapsul penuh lebar bergaris tepi putus-putus (`border/strong`) untuk **Sisa Budget Bulan Ini**.
- **Grafik Tren (`fl_chart`):** Kartu `radius: 24dp` berisi `LineChart` kurva mulus (`isCurved: true`) warna `accent/coral` dengan area fill gradasi vertikal tipis dan tooltip pil gelap (`action/primary`).
- **Transaksi Terakhir:** Kartu grup berisi 3–5 baris `Comp/TxRow` + tautan "Lihat semua".

### Layar 2: Transaksi / Riwayat (Gaya *Coral Wave Header*)
- **Header Wave (`360 x 148dp`):** Latar `accent/coral` dengan lengkungan bawah halus ke `bg/canvas`. Semua teks header memakai `accent/onAccent` (gelap). Berisi judul, pemilih bulan, dan Search Bar pil bulat (`height: 44dp`).
- **Baris Filter:** Chip horizontal `radius: 999dp` ("Semua Dompet v", "Semua", "Keluar", "Masuk", "Transfer").
- **Riwayat:** Dikelompokkan per tanggal dengan total bersih harian di kanan, dibungkus kartu `radius: 24dp` berisi `Comp/TxRow`. Baris transaksi transfer menampilkan info mikro biaya admin tertaut (`Termasuk biaya admin Rp 2.500`).

### Layar 3: Budget (Gaya *Teal Leaderboard*)
- **Latar:** Penuh `surface/teal` (`#34796B` / `#193832`).
- **Kontrol Atas:** Pemilih bulan, tombol `+` budget, dan Segmented Toggle Pil (`Bulan Ini` | `Ringkasan`).
- **Daftar Budget (`Comp/BudgetTrackPill`):** Track pil `height: 74dp` (`surface/tealSubtle`) dengan pola garis diagonal halus (digambar ringan di Flutter lewat `CustomPainter` opacity 12%). Di dalamnya:
  - **Overbudget (>100%):** Pil isi `accent/coral`, teks gelap `accent/onAccent`.
  - **Warning (80%–100%):** Pil isi `accent/mustard`, teks gelap `accent/onAccent`.
  - **Safe (<80%):** Pil isi `bg/canvas`, teks gelap `text/primary`.
  - Ujung kanan menampilkan lingkaran persentase `44 x 44dp` (misal `85%`).
- **Kartu Ringkasan Bawah:** Container `bg/canvas` (`radius: 24dp`) membungkus blok `accent/coral` berisi total terpakai bulan ini dan badge persentase.
- **Empty State Awal Bulan:** Kartu besar `bg/canvas` dengan 2 tombol penuh lebar: **"Salin budget bulan lalu"** (pil `action/primary`) dan **"Buat budget baru"** (outlined).

### Layar 4: Dompet & Pengaturan (Gaya *Mustard Wave Header*)
- **Header Wave (`360 x 116dp`):** Latar `accent/mustard` dengan teks gelap `accent/onAccent` dan tombol pil `+ Dompet`.
- **Daftar Dompet:** Kartu `Comp/WalletCard` (`height: 78dp`, `radius: 22dp`) menampilkan saldo dinamis tiap dompet. Saldo minus wajib tampil dengan warna `semantic/expense` tanpa memblokir input.
- **Data & Pengaturan:** Kartu grup `radius: 24dp` berisi baris menu `height: 54dp`: Kelola Kategori, Ekspor Backup (JSON), Pulihkan Backup (JSON) dengan dialog konfirmasi replace-all, dan Info Versi Aplikasi/DB.

### Modal Input Cepat (`TransactionFormSheet`)
- **Container:** Bottom Sheet `radius` atas `28dp`, latar `bg/canvas`, drag handle `32 x 4dp`.
- **Segmented Control:** Pil 3 mode (`Pengeluaran | Pemasukan | Transfer`) dengan tab aktif `action/primary`.
- **Input Nominal:** Kotak besar `height: 76dp`, auto-focus keyboard angka, format ribuan otomatis, font `type/amountHero` + `tnum`.
- **Mode Pengeluaran/Pemasukan:** Baris chip Dompet (default dompet terakhir, aktif `accent/mustard`) -> Grid wrap chip Kategori (aktif `accent/coral`) -> Baris Tanggal + Catatan opsional.
- **Mode Transfer:** Kotak `Dari Dompet` + tombol swap bulat (`accent/mustard`) + kotak `Ke Dompet` (validasi real-time menolak dompet sama) -> Kolom `Biaya Admin (opsional)` -> Tanggal + Catatan.
- **Sticky Footer:** Tombol pil penuh lebar (`height: 52dp`, `action/primary`) menempel di atas keyboard.

---

## 8. Delta UI v1.2 (Utang & Piutang)

- **Komponen Baru (`02 Components`):** `Comp/DebtCard` (`328 x Hug`, `radius: 22dp`, `bg/card`, border `1dp` `border/subtle`, padding `16dp`) berisi badge arah (`Utang` `semantic/expenseContainer` / `Piutang` `semantic/incomeContainer`), Nama Pihak (`15sp` SemiBold), label jatuh tempo opsional (`11sp`), sisa nominal (`16sp` Bold `tnum`), baris progres cicilan opsional (`6dp` track + `1/3 cicilan`), dan tombol pil `Bayar` / `Terima` (`36dp`, `action/primary`).
- **Dashboard (`01_Dashboard_*`):** Strip kapsul ringkas (`328 x 48dp`, `radius: 16dp`, `bg/subtle`) di bawah kartu **Sisa Budget** (`"2 Utang aktif • Sisa Rp 645.000"` + chevron kanan), tampil kondisional saat ada utang/piutang belum lunas.
- **Tab Dompet & Sub-tab Utang (`04_Dompet_Pengaturan_*`, `04B_Utang_List_*`):** Segmented toggle pil `Dompet | Utang` (`328 x 40dp`, `radius: 999dp`, `bg/input`) tepat di bawah header wave mustard dengan tombol header kontekstual (`+ Dompet` / `+ Utang`). Sub-tab Utang berisi ringkasan 2 kolom (`Total Utang` | `Total Piutang`), chip `Aktif | Lunas`, dan daftar `Comp/DebtCard`.
- **Modal Utang (`06A_ModalDebt_Form_*`, `06B_ModalDebt_Payment_*`):** BottomSheet `radius` atas `28dp` (`bg/canvas`) untuk form catat utang/piutang (switch `Utang | Piutang`, Nama Pihak, Nominal Total, chip cicilan `Penuh 1x`/`3x`/`6x`/`12x`, Jatuh Tempo opsional, saklar *"Pengaruhi saldo dompet sekarang?"*, tombol `Simpan Utang`) dan sheet pembayaran (`Lunasi Penuh` | `Cicil / Sebagian`, kotak nominal, chip Dompet, chip Kategori `Cicilan & Utang`, tombol `Catat Pembayaran`), disinkronkan pada **Warm Retro (Light)** dan **Pine Night (Dark)**.
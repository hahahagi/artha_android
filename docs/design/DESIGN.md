# DESIGN.md: Artha Android (Personal Cashflow & Budgeting)

Dokumen ini adalah sumber acuan tunggal (*single source of truth*) untuk seluruh keputusan UI/UX **Artha Android**. Seluruh frame di Figma/FigCraft (`artha-android-ui.figcraft`) dan implementasi kode Flutter di `lib/core/theme/app_theme.dart` wajib mengikuti token, komponen, dan batasan di bawah ini.

---

## 1. Arah Visual & Prinsip Desain (Anti-AI-Slop)

### Gaya Visual: Soft Neo-Retro Color-Blocking

* **Light Mode — *Warm Retro*:** Kanvas krem hangat (`#FAFCE8`), blok warna flat yang tegas (Coral Pink, Mustard Yellow, Pine Teal), kapsul super bulat (`20dp`–`28dp`), garis putus-putus (*dashed*) untuk kartu metrik sekunder, serta grafik kurva halus dengan tooltip pil gelap.
* **Dark Mode — *Pine Night*:** Arang kehijauan hangat (`#141917`) sebagai pengganti hitam pekat agar menyatu alami dengan kanvas teal gelap (`#193832`) dan aksen coral/mustard yang diredam saturasinya.

### Prinsip Inti

1. **Kecepatan input di atas dekorasi:** Mencatat transaksi harian harus selesai dalam 3 sampai 4 ketukan dengan satu tangan.
2. **Warna membawa makna, bukan acak:** Di aplikasi cashflow, warna blok dan semantik dikunci pada peran yang jelas (hijau = pemasukan/aman, kuning mustard = peringatan budget/dompet, coral/merah = pengeluaran/overbudget/minus, biru slate = transfer).
3. **Angka Rupiah selalu sejajar:** Setiap nominal uang dan persentase wajib memakai angka tabular (*monospaced numerals* / `tnum`) agar daftar transaksi rapi saat dipindai vertikal.
4. **Rancang kondisi nyata, bukan hanya *happy path*:** Setiap layar wajib memiliki desain *empty state*, saldo minus, teks kategori panjang (`Transportasi & Parkir`), dan nominal 8–10 digit (`Rp 12.750.000`).

### Daftar Larangan Eksplisit

* **DILARANG** memakai gradien ungu/indigo/neon, efek *glassmorphism* (`BackdropFilter` blur), atau *drop shadow* tebal pada kartu daftar. Gunakan warna flat solid, perbedaan tonal permukaan, dan garis tepi `1dp` (`border/subtle`).
* **DILARANG** menaruh teks putih kecil di atas latar `accent/coral` (`#EC6280`) atau `accent/mustard` (`#F0AE31`). Teks di atas kedua warna tersebut **wajib** memakai warna gelap (`accent/onAccent`: `#1A1D1B` di Light / `#141917` di Dark) agar lolos kontras WCAG 2.1 AA.
* **DILARANG** memakai emoji sebagai ikon kategori, dompet, atau tombol aksi.
* **DILARANG** memakai hitam murni `#000000` sebagai latar dark mode atau putih murni `#FFFFFF` sebagai teks dark mode.
* **DILARANG** menumpuk gelombang (`ClipPath`) berlapis-lapis di dalam daftar yang digulir. Gunakan maksimal **1 header wave statis** per layar dengan `shouldReclip => false`.

---

## 2. Sistem Warna (Light: Warm Retro & Dark: Pine Night)

Seluruh pasangan teks dan latar belakang berikut dirancang memenuhi standar kontras **WCAG 2.1 Level AA** (minimal **4,5:1** untuk teks normal dan **3:1** untuk teks besar serta batas elemen interaktif).

### A. Permukaan, Teks & Aksi Utama (Flutter `ColorScheme`)

| Token Figma | Role Flutter `ColorScheme` | Light (`Warm Retro`) | Dark (`Pine Night`) | Kegunaan |
| :--- | :--- | :--- | :--- | :--- |
| `bg/canvas` | `surface` | `#FAFCE8` | `#141917` | Latar utama Dashboard, Transaksi, Dompet, Pengaturan, Modal |
| `bg/card` | `surfaceContainerLowest` (L) / `surfaceContainerLow` (D) | `#FFFFFF` | `#1D2421` | Kartu daftar transaksi, kartu dompet, bottom sheet |
| `bg/subtle` | `surfaceContainerLow` (L) / `surfaceContainer` (D) | `#EEF2D9` | `#262F2B` | Kapsul KPI lembut, chip non-aktif, lencana `Simpanan` |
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
| `surface/teal` | `tealSurface` | `#34796B` | `#193832` | Kanvas layar Budget (gaya Leaderboard), aksen sukses `ArthaToast` |
| `surface/tealSubtle` | `tealSubtle` | `#296357` | `#224A42` | Track progress budget, tab non-aktif di layar teal |
| `surface/onTeal` | `onTeal` | `#FAFCE8` | `#F3F6E6` | Teks utama di atas `surface/teal` |
| `accent/coral` | `coral` | `#EC6280` | `#E06B85` | Header wave Transaksi, bar overbudget, kurva chart, aksen error `ArthaToast` |
| `accent/mustard` | `mustard` | `#F0AE31` | `#E5AC41` | Header wave Dompet, bar budget peringatan (80%–100%) |
| `accent/onAccent` | `onAccent` | `#1A1D1B` | `#141917` | Teks wajib di atas `coral` dan `mustard` |
| `semantic/income` | `income` / `incomeContainer` | `#1F6E58` / `#DFF2EA` | `#63D2A6` / `#1A382E` | Angka & badge Pemasukan |
| `semantic/expense` | `expense` / `expenseContainer` | `#C22E4D` / `#FCE6EB` | `#F5849B` / `#3E1F27` | Angka & badge Pengeluaran, saldo minus, overbudget |
| `semantic/warning` | `warning` / `warningContainer` | `#925B00` / `#FDF2D6` | `#F2BE59` / `#3A2D15` | Angka & badge peringatan budget, catatan inline modal dompet |
| `semantic/transfer` | `transfer` / `transferContainer` | `#2B617A` / `#E2F0F5` | `#78C2E0` / `#19323D` | Angka & badge Transfer antar dompet |

---

## 3. Tipografi & Aturan Angka

### Pilihan Font (100% Gratis, SIL Open Font License 1.1)

* **Font Tunggal:** **Plus Jakarta Sans**.
* **Bundling Offline:** Simpan file `.ttf` statis (`Regular 400`, `Medium 500`, `SemiBold 600`, `Bold 700`) di folder `assets/fonts/` dan daftarkan di `pubspec.yaml` agar 100% offline dan fitur OpenType `tnum` tidak terpotong.

### Skala Tipografi

| Token Figma | Role Flutter `TextTheme` | Size / Line Height | Weight | Tracking | Kegunaan |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `type/amountHero` | `displaySmall` | `36sp / 42sp` | `700` | `-1.0` | Saldo Siap Pakai / Total saldo di Dashboard & nominal besar di form input |
| `type/screenTitle` | `headlineSmall` | `24sp / 30sp` | `700` | `-0.3` | Judul halaman utama |
| `type/sectionTitle` | `titleMedium` | `16sp / 22sp` | `600` | `0.0` | Judul bagian ("Transaksi Terakhir", "Tren Pengeluaran") |
| `type/amountRow` | `titleSmall` | `15sp / 20sp` | `600` | `0.0` | Nominal per baris transaksi, kapsul KPI, & saldo dompet |
| `type/body` | `bodyMedium` | `14sp / 20sp` | `400` | `0.1` | Nama transaksi, catatan, teks dialog |
| `type/label` | `labelMedium` | `12sp / 16sp` | `500` | `0.2` | Tanggal, nama dompet, badge filter, label tab bawah |
| `type/caption` | `labelSmall` | `11sp / 15sp` | `500` | `0.2` | Info mikro ("Termasuk biaya admin Rp 2.500", lencana `Simpanan`) |

### Aturan Wajib Angka Rupiah

1. **Aktifkan `tnum` pada semua angka uang dan persentase di Flutter:**

   ```dart
   const amountFontFeatures = [FontFeature.tabularFigures()];
   ```

   *(Catatan Figma: karena `openTypeFeatures` bersifat read-only di Plugin API, aktifkan **Tabular lining** secara manual di Type Settings pada `type/amountHero` dan `type/amountRow`.)*
2. **Anti-overflow pada pembesaran teks sistem:** Baris transaksi memakai `Expanded` + `maxLines: 1` + `TextOverflow.ellipsis` pada judul/catatan, sementara nominal uang tidak boleh terpotong (`softWrap: false`).
3. **Konvensi tanda:**
   * Pemasukan: `+Rp 6.500.000` (`semantic/income`).
   * Pengeluaran: `-Rp 45.000` (`semantic/expense`).
   * Transfer: `Rp 100.000` tanpa tanda plus/minus (`semantic/transfer`), dengan sub-label `BCA -> GoPay`.
   * Saldo minus: `-Rp 80.000` (`semantic/expense`).

---

## 4. Layout, Spacing, Shape & Ikonografi

### Kerangka Kanvas (`360 x 800 dp` Compact Mobile)

* **Margin horizontal layar:** `16dp` kiri & kanan (lebar konten efektif `328dp`).
* **Top App Bar:** Tinggi **`64dp`** (set `toolbarHeight: 64` di Flutter agar sinkron 1:1 dengan FigCraft; bar ter-pin saat menyusut `~56dp` di bawah status bar `SafeArea`).
* **Bottom Navigation Bar (`NavigationBar`):** Tinggi **`80dp`**, latar `bg/input`, border atas `1dp` `border/subtle`, pil indikator aktif `64 x 32dp` (`radius: 16dp`).
* **FAB `+`:** Ukuran `56 x 56dp`, `radius: 20dp`, latar `action/primary`, diposisikan `Right: 16dp`, `Bottom: 16dp` di atas Nav Bar. Tampil di `Dashboard`, `Transaksi`, dan `Budget`; **disembunyikan** di tab `Dompet & Utang`.
* **Target sentuh minimal:** Semua tombol, panah bulan, ikon gerigi Pengaturan, close, swap transfer, dan baris klik minimal **`48 x 48dp`**.

### Skala Sudut (*Shape Scale*)

* `radius/xs`: `4dp` (drag handle, indikator mikro)
* `radius/md`: `16dp` (pil progress dalam budget, field tanggal/catatan, kartu toast)
* `radius/lg`: `20dp`–`22dp` (FAB, kartu dompet, track budget, kotak nominal, kartu dashed)
* `radius/xl`: `24dp`–`28dp` (kapsul KPI, kartu grafik, kartu grup transaksi, bottom sheet atas)
* `radius/full`: `999dp` (segmented control, tombol CTA utama, chip filter, search bar, lencana `Simpanan`)

### Ikonografi

* **Sumber Ikon:** Material Icons bawaan Flutter (`Icons.<nama>_rounded`, serta varian `_outlined` untuk tab navigasi non-aktif dan ikon gerigi Pengaturan), menggunakan font statis `MaterialIcons-Regular.otf` agar kompatibel penuh dengan icon tree-shaking saat release build.
* **Ukuran baku:** `24dp` untuk navigasi/AppBar/FAB, `20dp` untuk badge lingkaran kategori/dompet (`40 x 40dp`). Gunakan varian terisi (`_rounded`) pada ikon tab aktif dan `_outlined` pada tab non-aktif.

---

## 5. Blueprint 4 Layar Utama & Modal Input Cepat

### Layar 1: Dashboard (Gaya *Learning Plan* Krem)

* **Latar:** `bg/canvas` (`#FAFCE8` / `#141917`).
* **Top Bar:** Sapaan ringkas + tanggal di kiri, pil pemilih bulan `< Des >` di kanan.
* **Hero Saldo:** Lihat detail Opsi 1 pada **Bagian 9 (Delta UI v1.2.0)** untuk pemisahan *Saldo Siap Pakai* vs *Total Aset*.
* **Kapsul KPI:** 2 kapsul lebar sejajar (`Comp/KpiCapsule`, lebar `158dp`) untuk **Pemasukan** dan **Pengeluaran** bulan aktif (bukan 3 kapsul sempit agar nominal Rupiah 8 digit tidak terpotong). Di bawahnya 1 kartu kapsul penuh lebar bergaris tepi putus-putus (`border/strong`) untuk **Sisa Budget Bulan Ini**.
* **Grafik Tren (`fl_chart`):** Kartu `radius: 24dp` berisi `LineChart` kurva mulus (`isCurved: true`) warna `accent/coral` dengan area fill gradasi vertikal tipis dan tooltip pil gelap (`action/primary`).
* **Transaksi Terakhir:** Kartu grup berisi 3–5 baris `Comp/TxRow` + tautan "Lihat semua".

### Layar 2: Transaksi / Riwayat (Gaya *Coral Wave Header*)

* **Header Wave Collapsible (`360 x 148dp` -> menyusut `56dp` ter-pin):** Latar `accent/coral` dengan lengkungan bawah halus ke `bg/canvas`. Semua teks header memakai `accent/onAccent` (gelap). Berisi judul, pemilih bulan, dan Search Bar pil bulat (`height: 44dp`); saat menyusut ter-pin, mempertahankan judul/bulan + ikon cari/filter.
* **Baris Filter:** Chip horizontal `radius: 999dp` ("Semua Dompet v", "Semua", "Keluar", "Masuk", "Transfer").
* **Riwayat:** Dikelompokkan per tanggal dengan total bersih harian di kanan (termasuk mutasi kas `debt_in`/`debt_out`), dibungkus kartu `radius: 24dp` berisi `Comp/TxRow`. Baris transaksi transfer menampilkan info mikro biaya admin tertaut (`Termasuk biaya admin Rp 2.500`).

### Layar 3: Budget (Gaya *Teal Leaderboard*)

* **Latar:** Penuh `surface/teal` (`#34796B` / `#193832`).
* **Kontrol Atas:** Header ter-pin menyusut dengan pemilih bulan, tombol `+` budget, dan Segmented Toggle Pil (`Bulan Ini` | `Ringkasan`).
* **Daftar Budget (`Comp/BudgetTrackPill`):** Track pil `height: 74dp` (`surface/tealSubtle`) dengan pola garis diagonal halus (digambar ringan di Flutter lewat `CustomPainter` opacity 12%). Di dalamnya:
  * **Overbudget (>100%):** Pil isi `accent/coral`, teks gelap `accent/onAccent`.
  * **Warning (80%–100%):** Pil isi `accent/mustard`, teks gelap `accent/onAccent`.
  * **Safe (<80%):** Pil isi `bg/canvas`, teks gelap `text/primary`.
  * Ujung kanan menampilkan lingkaran persentase `44 x 44dp` (misal `85%`).
* **Kartu Ringkasan Bawah:** Container `bg/canvas` (`radius: 24dp`) membungkus blok `accent/coral` berisi total terpakai bulan ini dan badge persentase.
* **Empty State Awal Bulan:** Kartu besar `bg/canvas` dengan 2 tombol penuh lebar: **"Salin budget bulan lalu"** (pil `action/primary`) dan **"Buat budget baru"** (outlined).

### Layar 4: Dompet & Utang (Gaya *Mustard Wave Header*) & Layar Pengaturan Mandiri

* **Header Wave Collapsible (`360 x 116dp` -> menyusut `56dp` ter-pin):** Latar `accent/mustard` dengan teks gelap `accent/onAccent`, judul `Dompet & Utang`, tombol pil kontekstual (`+ Dompet` / `+ Utang`), dan ikon gerigi `Pengaturan` (`48 x 48dp`) di kanan atas.
* **Daftar Dompet:** Kartu `Comp/WalletCard` (`height: 78dp`, `radius: 22dp`) menampilkan saldo dinamis tiap dompet dan lencana `Simpanan` bila dikecualikan dari Saldo Siap Pakai. Saldo minus wajib tampil dengan warna `semantic/expense` tanpa memblokir input.
* **Halaman Pengaturan (`SettingsScreen`):** Dipisah dari bawah daftar dompet menjadi layar mandiri ber-AppBar (`Pengaturan`) berisi kartu grup `radius: 24dp` (`height: 54dp`/baris): Kelola Kategori, Ekspor Backup (JSON) + timestamp terakhir backup, Pulihkan Backup (JSON) dengan dialog konfirmasi replace-all, Tema Tampilan, dan Info Versi (`v1.2.0 • DB v3`).

### Modal Input Cepat (`TransactionFormSheet`)

* **Container:** Bottom Sheet `radius` atas `28dp`, latar `bg/canvas`, drag handle `32 x 4dp`.
* **Segmented Control:** Pil 3 mode (`Pengeluaran | Pemasukan | Transfer`) dengan tab aktif `action/primary`.
* **Input Nominal:** Kotak besar `height: 76dp`, auto-focus keyboard angka, format ribuan otomatis, font `type/amountHero` + `tnum`.
* **Mode Pengeluaran/Pemasukan:** Baris chip Dompet (menampilkan sisa saldo `Tunai • Rp 81.000`, default dompet terakhir, aktif `accent/mustard`) -> Grid wrap chip Kategori (aktif `accent/coral`) -> Baris Tanggal + Catatan opsional.
* **Mode Transfer:** Kotak `Dari Dompet` + tombol swap bulat (`accent/mustard`) + kotak `Ke Dompet` (validasi real-time menolak dompet sama) -> Kolom `Biaya Admin (opsional)` -> Tanggal + Catatan.
* **Sticky Footer:** Tombol pil penuh lebar (`height: 52dp`, `action/primary`) menempel di atas keyboard.

---

## 8. Delta UI v1.1 (Utang & Piutang)

* **Komponen Baru (`02 Components`):** `Comp/DebtCard` (`328 x Hug`, `radius: 22dp`, `bg/card`, border `1dp` `border/subtle`, padding `16dp`) berisi badge arah (`Utang` `semantic/expenseContainer` / `Piutang` `semantic/incomeContainer`), Nama Pihak (`15sp` SemiBold), label jatuh tempo opsional (`11sp`), sisa nominal (`16sp` Bold `tnum`), baris progres cicilan opsional (`6dp` track + `1/3 cicilan`), dan tombol pil `Bayar` / `Terima` (`36dp`, `action/primary`).
* **Dashboard (`01_Dashboard_*`):** Strip kapsul ringkas (`328 x 48dp`, `radius: 16dp`, `bg/subtle`) di bawah kartu **Sisa Budget** (`"2 Utang aktif • Sisa Rp 645.000"` + chevron kanan), tampil kondisional saat ada utang/piutang belum lunas.
* **Tab Dompet & Sub-tab Utang (`04_Dompet_Pengaturan_*`, `04B_Utang_List_*`):** Segmented toggle pil `Dompet | Utang` (`328 x 40dp`, `radius: 999dp`, `bg/input`) tepat di bawah header wave mustard dengan tombol header kontekstual (`+ Dompet` / `+ Utang`). Sub-tab Utang berisi ringkasan 2 kolom (`Total Utang` | `Total Piutang`), chip `Aktif | Lunas | Arsip`, dan daftar `Comp/DebtCard`.
* **Modal Utang (`06A_ModalDebt_Form_*`, `06B_ModalDebt_Payment_*`):** BottomSheet `radius` atas `28dp` (`bg/canvas`) untuk form catat utang/piutang (switch `Utang | Piutang`, Nama Pihak, Nominal Total, chip cicilan `Penuh 1x`/`3x`/`6x`/`12x`, Tanggal Catat & Jatuh Tempo opsional, saklar *"Pengaruhi saldo dompet sekarang?"*, tombol `Simpan Utang`) dan sheet pembayaran (`Lunasi Penuh` | `Cicil / Sebagian`, kotak nominal, chip Dompet ber-saldo, Tanggal Bayar, chip Kategori `Cicilan & Utang`, tombol `Catat Pembayaran`), disinkronkan pada **Warm Retro (Light)** dan **Pine Night (Dark)**.

---

## 9. Delta UI v1.2.0 (Navigasi, Pengaturan Mandiri, ArthaToast & Saldo Siap Pakai — DB v3)

### A. Dashboard Opsi 1: Fokus Saldo Siap Pakai (`01_Dashboard_*`)

* **Kondisi ada dompet simpanan (`excludedWalletCount > 0`):**
  * Label hero: `Saldo Siap Pakai` (`type/label`, `text/secondary`).
  * Angka hero: `Rp 1.114.554` (`type/amountHero`, `tnum`, `text/primary`).
  * Sub-baris interaktif tepat di bawah angka hero: `Total Aset: Rp 1.414.554 (1 simpanan)` + chevron kanan kecil (`type/label`, `text/secondary`), mengetuknya langsung berpindah ke tab `Dompet`.
* **Kondisi tidak ada dompet simpanan (`excludedWalletCount == 0`):** Tampilan tetap ringkas seperti sebelumnya tanpa sub-baris ganda.
* **Kondisi semua dompet aktif dikecualikan:** `Saldo Siap Pakai` menampilkan `Rp 0` sementara sub-baris `Total Aset` tetap menampilkan jumlah seluruh dompet aktif.

### B. Header Collapsible Ter-pin & Scroll-to-Top (`02_Transaksi_*`, `03_Budget_*`, `04_Dompet_*`)

* **Header menyusut (`SliverAppBar(pinned: true)`):** Pada posisi paling atas, header lengkung khas Artha tampil penuh; saat daftar digulir, menyusut menjadi bar ringkas `~56dp` di bawah status bar (`SafeArea`) sehingga tidak ada kartu yang terpotong kaku di bawah status bar.
* **Bar ter-pin `Transaksi` (State *Collapsed*):** Menampilkan judul/pemilih bulan ringkas (`< Des >`) di kiri/tengah dan ikon cari/filter (`48 x 48dp`) di kanan agar pengguna dapat ganti bulan atau mencari catatan tanpa menggulir balik ke atas.
* **Ketuk ulang tab aktif (*Tap-to-Top*):** Mengetuk ulang tab aktif pada `NavigationBar` meluncurkan daftar kembali ke offset `0` disertai `HapticFeedback.selectionClick()`. Tidak memakai tombol melayang "Ke atas" terpisah agar tidak bertabrakan dengan `ArthaToast` maupun FAB `+`.

### C. Pemisahan Halaman `Pengaturan` & Penghapusan Duplikasi FAB (`04_Dompet_*`, `07_Pengaturan_*`)

* **Header `Dompet & Utang`:** Judul berubah dari `Dompet & Pengaturan` menjadi `Dompet & Utang`. Pojok kanan atas berisi tombol pil kontekstual (`+ Dompet` / `+ Utang`) berdampingan dengan `IconButton` gerigi (`Icons.settings_outlined`, target sentuh `48 x 48dp`, tooltip `Pengaturan`).
* **Tanpa FAB `+` di tab `Dompet & Utang`:** Menghilangkan duplikasi tombol tambah sekaligus mencegah bentrok dengan nominal kartu dompet terbawah.
* **Halaman `07_Pengaturan_*` (`SettingsScreen`):** Layar mandiri ber-AppBar `Pengaturan` (tombol kembali di kiri) dengan latar `bg/canvas`, berisi kartu grup `radius: 24dp`:
  * `Kelola Kategori`
  * `Ekspor Backup (JSON)` dengan subteks dinamis `Terakhir backup: dd MMM, HH:mm` (atau `Belum pernah backup`)
  * `Pulihkan Backup (JSON)`
  * `Tema Tampilan` (`Warm Retro (Terang)` / `Pine Night (Gelap)`)
  * `Versi Aplikasi` (`v1.2.0 • DB v3`)

### D. Dompet Simpanan, Pencegahan Inline & Pemilih Dompet Ber-Saldo

* **Lencana `Simpanan` pada `Comp/WalletCard`:** Pil kecil `radius: 999dp`, latar `bg/subtle`, teks `text/secondary` (`type/caption`), ditampilkan di samping nama/sub-label dompet yang memiliki `excludeFromOperationalBalance = true` (contoh: `RDPU Bibit`). Header `Daftar Dompet` tetap menampilkan Total Aset keseluruhan.
* **Saklar di Form Tambah/Edit Dompet:** `SwitchListTile` dengan label `Kecualikan dari Saldo Siap Pakai` dan subteks *"Saldo tetap masuk Total Aset, tetapi dipisahkan dari kas harian di Dashboard."*
* **Pencegahan Inline di Modal Detail Dompet:** Jika dompet masih bersaldo non-nol, tampilkan banner kecil `semantic/warningContainer` (`radius: 16dp`) tepat di dekat aksi arsip (*"Kosongkan atau pindahkan saldo Rp 1.003.417 terlebih dahulu untuk mengarsipkan"*) beserta tombol pintasan **Transfer** yang langsung membuka form transfer dengan dompet asal terpilih.
* **Pemilih Dompet Ber-Saldo:** Item pemilih dompet pada `TransactionFormSheet`, `DebtPaymentSheet`, dan `DebtFormSheet` menampilkan `Nama Dompet • Rp X.XXX` (`maxLines: 1`, `TextOverflow.ellipsis` pada nama agar nominal tetap utuh di skala font `1.6x`).

### E. Komponen `Comp/ArthaToast` (Floating Top Toast)

* **Layer:** Dirender via `Overlay` (`rootOverlay: true`) di bagian atas tepat di bawah status bar (`SafeArea`), sehingga **selalu tampil di depan bottom sheet/modal** dan tidak bertumpuk dengan `NavigationBar` atau FAB `+`.
* **Varian Visual:**
  * **Sukses:** Latar/aksen `surface/teal` dengan teks `surface/onTeal` dan ikon centang (`Icons.check_circle_rounded`), disertai `HapticFeedback.lightImpact()`.
  * **Gagal / Validasi:** Latar/aksen `accent/coral` dengan teks gelap `accent/onAccent` (mematuhi larangan teks putih di atas coral) dan ikon peringatan (`Icons.warning_rounded`).
* **Interaksi:** Durasi tampil 2,5–3 detik, dapat digeser ke atas (*swipe up*) untuk menutup cepat, bebas prefix teknis (`Bad state:`), dan nominal Rupiah selalu terformat.

---

## 10. Delta UI v1.3.0 (Ekspor Mutasi, Transaksi Rutin, & Deteksi Notifikasi, DB v4)

### A. Pemisahan Grup di `SettingsScreen` (`07_Pengaturan_*`)

Agar layar `Pengaturan` tetap ringkas dan mudah dipindai saat fitur bertambah, baris menu dipecah menjadi **3 kartu grup** (`radius: 24dp`, `bg/card`, border `1dp` `border/subtle`, tinggi baris `54dp`, jarak antar grup `16dp`) dengan label seksi kecil (`type/label`, `text/secondary`) di atas tiap kartu:

* **Otomatisasi:**
  * `Transaksi Rutin` (subteks jumlah aturan aktif, mis. `2 jadwal aktif`)
  * `Antrean Verifikasi` (tampilkan badge angka kecil `semantic/warningContainer` + teks `semantic/warning` di kanan hanya jika jumlah antrean > 0)
  * `Deteksi Notifikasi (Beta)` (subteks status izin: `Aktif` atau `Belum diizinkan`)
* **Laporan & Data:**
  * `Ekspor Mutasi` (subteks `PDF atau CSV`, terpisah jelas dari backup)
  * `Kelola Kategori`
  * `Ekspor Backup (JSON)` (subteks `Terakhir backup: dd MMM, HH:mm`)
  * `Pulihkan Backup (JSON)`
* **Aplikasi:**
  * `Tema Tampilan` (`Warm Retro (Terang)` / `Pine Night (Gelap)`)
  * `Versi Aplikasi` (`v1.3.0 • DB v4`)

### B. Ekspor Mutasi (`StatementExportSheet` & Titik Masuk `Transaksi`)

* **Titik Masuk di `Transaksi`:** Cukup 1 `IconButton` sekunder (`Icons.file_download_outlined`, target sentuh `48 x 48dp`, warna `accent/onAccent`, tooltip `Ekspor Mutasi`) tepat di kiri ikon cari pada header `Transaksi`. Dilarang menambah teks tombol atau banner promosi di atas daftar transaksi.
* **Bottom Sheet `StatementExportSheet`:** Mengikuti wadah baku modal Artha (`radius` atas `28dp`, `bg/canvas`, drag handle `32 x 4dp`, tanpa subjudul panjang):
  1. Judul `Ekspor Mutasi` (`type/sectionTitle`).
  2. **Periode:** 4 chip pil cepat (`Bulan Ini`, `Bulan Lalu`, `3 Bulan`, `Pilih Tanggal`, aktif `action/primary`) + 1 kotak rentang tanggal aktif (`bg/input`, `radius: 16dp`, `tnum`) yang dapat diketuk untuk membuka *date range picker*.
  3. **Dompet:** Baris chip horizontal `Semua` + dompet aktif (mengikuti gaya chip dompet eksisting).
  4. **Format:** Segmented control 2 opsi (`PDF` | `CSV`, `radius: 999dp`, `bg/input`).
  5. **CTA Sticky:** 1 tombol pil penuh lebar (`height: 52dp`, `action/primary`) berlabel dinamis `Ekspor PDF` atau `Ekspor CSV`, dengan guard anti double-submit dan umpan balik via `ArthaToast`.
* **Gaya Dokumen PDF (`Opsi A Ringkas`):** Kertas A4 minimalis, latar putih bersih, tipografi `Plus Jakarta Sans` dari `assets/fonts/` (fallback `Helvetica`), garis tipis netral (`1px`), tanpa blok warna pekat berlebihan. Struktur: Header `Laporan Mutasi Artha` + periode + daftar dompet -> 3 kolom ringkasan (`Pemasukan`, `Pengeluaran`, `Selisih Bersih`) -> tabel kronologis dengan nominal rata kanan -> footer `Halaman X / Y`.

### C. Banner Antrean Verifikasi di `Dashboard` (`01_Dashboard_*`)

* **Tampil kondisional (`pendingCount > 0`):** Strip kapsul ringkas (`328 x 48dp`, `radius: 16dp`) tepat di bawah kartu `Sisa Budget` (dan di atas strip `Utang aktif` bila keduanya muncul).
* **Warna:** Latar `semantic/warningContainer`, ikon `Icons.pending_actions_rounded` + teks `semantic/warning` (`type/body` SemiBold, `tnum`, mis. `"2 transaksi perlu verifikasi"`), dan chevron kanan. Mengetuk strip membuka `PendingInboxScreen`.
* **Jika `pendingCount == 0`:** Strip disembunyikan total agar Dashboard tetap bersih seperti `v1.2.0`.

### D. Layar `Transaksi Rutin`, `Antrean Verifikasi`, & `PendingVerifySheet`

* **`RecurringRulesScreen`:** Layar AppBar mandiri di atas `bg/canvas` dengan tombol pil `+ Jadwal` di kanan atas (tanpa FAB ganda). Tiap aturan memakai kartu `bg/card` (`radius: 22dp`, border `1dp` `border/subtle`) menampilkan judul, label `Setiap tgl XX` (`tnum`), nominal berwarna semantik (`income`/`expense`), lencana mode (`Verifikasi` atau `Otomatis` dengan `bg/subtle`), dan saklar aktif/nonaktif.
* **`PendingInboxScreen`:** Layar AppBar mandiri di atas `bg/canvas`. Tiap item pending memakai kartu datar (`radius: 22dp`, `bg/card`) berisi badge sumber (`Rutin` atau nama aplikasi sumber), teks ringkas/catatan, waktu kejadian (`tnum`), nominal perkiraan, dan 2 aksi sebaris: tombol pil `Tinjau` (`action/primary`, tinggi `36dp`) dan tombol teks `Abaikan` (`text/secondary`).
* **`PendingVerifySheet`:** Memakai ulang tata bahasa `TransactionFormSheet` (segmented control `Pengeluaran | Pemasukan | Transfer`, kotak nominal `type/amountHero`, chip dompet ber-saldo, pemilih dompet tujuan saat `Transfer` dipilih, kategori, tanggal, catatan) ditambah 1 strip info sumber tipis (`bg/subtle`, `radius: 16dp`, maksimal 2 baris) di paling atas agar pengguna dapat mencocokkan teks asli notifikasi sebelum menekan `Setujui & Catat`.

### E. Layar `Deteksi Notifikasi (Beta)` (`NotificationCaptureScreen`)

* Layar AppBar mandiri di atas `bg/canvas` yang disusun linear maksimal 3 blok agar tidak terasa teknis:
  1. **Kartu Status Izin:** Menunjukkan status `Aktif` (`semantic/incomeContainer`) atau `Belum Aktif` (`semantic/warningContainer`) beserta tombol `Buka Izin Notifikasi`. Jika izin belum aktif, tampilkan kartu panduan ringkas Android 13+ *Restricted Settings* (3 langkah pendek + tombol `Buka Info Aplikasi`), dan sembunyikan panduan secara otomatis setelah izin aktif.
  2. **Daftar Aplikasi Sumber:** Kartu grup berisi baris tiap aplikasi e-wallet/m-banking dengan saklar aktif/nonaktif dan pemilih dompet tujuan (format `Nama Dompet • Rp X.XXX`) tepat di bawah atau sampingnya.
  3. **Uji Teks Notifikasi (Opsional, Ringkas):** 1 kolom teks standar (`bg/input`, `radius: 16dp`) + tombol `Uji` yang langsung menampilkan hasil baca (`Pengeluaran / Pemasukan • Rp X.XXX` atau `Diabaikan (Promo/OTP)`).

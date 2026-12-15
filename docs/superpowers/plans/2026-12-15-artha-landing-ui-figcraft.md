# Artha Landing Page UI (FigCraft) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Merancang sistem komponen dan 3 frame landing page khas Artha (Warm Retro Light & Pine Night Dark) di file FigCraft terpisah sebagai acuan final sebelum membangun kode web statis.

**Architecture:** Desain dibangun pada file baru `docs/design/artha-landing-ui.figcraft` dengan 2 halaman (`01 Tokens & Components` dan `02 Landing Page`). Struktur halaman menerapkan pola hibrida: kanvas tenang Editorial Base untuk Hero, Privasi, dan Footer; 1 Panggung HP Interaktif berbasis 5 pil tab + saklar tema untuk menampilkan wujud nyata layar; serta 3 kartu color-blocked beraksen lengkung organik (Coral, Teal, Mustard) untuk masalah keuangan harian.

**Tech Stack:** FigCraft MCP, Artha Design Tokens (Warm Retro Light & Pine Night Dark), Plus Jakarta Sans (`tnum`), referensi aset `splash_mark.png`, `splash_mark_dark.png`, dan 10 tangkapan layar aplikasi (`01-dashboard` sampai `05-input`).

**Spec:** Dokumen Desain UI Landing Page Artha (Hibrida FigCraft, disetujui 2026-12-15).

## Global Constraints

- File desain wajib terpisah di `docs/design/artha-landing-ui.figcraft` (repositori privat); DILARANG mengubah `artha-android-ui.figcraft` atau menyentuh `../artha-releases`.
- Batasi kanvas ke tepat 3 frame utama: `Landing_Desktop_Light_1440`, `Landing_Mobile_Light_390`, dan `Landing_Desktop_Dark_1440`.
- Palet wajib: Light `#FAFCE8` (kanvas), `#FFFFFF` (kartu), `#181E1B` (teks/tombol utama); Dark `#141917` (kanvas), `#1E2522` (kartu), `#FAFCE8` (teks utama); Aksen Coral `#EC6280`, Teal `#34796B`, Mustard `#F0AE31`.
- Tipografi: Plus Jakarta Sans dengan fitur angka tabular (`tnum`) untuk seluruh nominal Rupiah.
- Anti-goals ketat: TANPA layout dark bento ala Nusa, TANPA gradien ungu-biru, TANPA efek glassmorphism, TANPA bagian monetisasi/Pro/QRIS, dan TANPA istilah teknis di teks UI (dilarang menyebut Flutter, Dart, Drift, SQLite, Riverpod, atau JSON schema).
- Pemisahan konten wajib: Bagian 2 (Panggung Interaktif) hanya memamerkan tampilan nyata 5 layar + ganti tema; Bagian 3 (3 Kartu Color-Blocked) hanya membahas 3 masalah keuangan harian (catat cepat & saldo minus, biaya admin tidak campur budget, multi-dompet & utang/cicilan).
- Hemat token: lakukan pemanggilan tool FigCraft MCP secara batch per bagian, dan dilarang membaca kode sumber `artha_android/lib/**`, `**/*.g.dart`, atau raw text `.figcraft`.

## Review Focus

- **Kontras teks pada kartu aksen (terutama Mustard `#F0AE31`):** Teks putih di atas Mustard sulit dibaca; teks pada permukaan Mustard wajib memakai `#181E1B` di kedua tema, sedangkan pada Coral/Teal/Dark Mode rasio kontras teks normal minimal 4.5:1 (dipin di Task 1 dan Task 4).
- **Overflow horizontal & tap target di layar HP (`390px`):** Mayoritas pengunduh APK membuka halaman dari HP; seluruh tombol CTA wajib punya tinggi minimal `48px` dan 5 pil tab Panggung Interaktif wajib berada dalam strip geser horizontal ter-clip agar tidak melebar keluar kanvas (dipin di Task 3).
- **Duplikasi konten antara Bagian 2 dan Bagian 3:** Teks keterangan di Bagian 2 tidak boleh mengulang kalimat masalah di Bagian 3 (dipin di Task 2).
- **Kebocoran istilah teknis atau fitur non-goal:** Tidak boleh ada kata teknis (Flutter, Drift, SQLite, Riverpod, JSON schema) atau elemen Pro/QRIS di satu pun layer teks (dipin di Task 2 dan Task 4).
- **Konten terpotong (*clipped frame*) atau merusak file lama:** Semua frame utama memakai Auto Layout vertikal `Hug` (tinggi dinamis) dan tersimpan hanya di `docs/design/artha-landing-ui.figcraft` (dipin di Task 1 dan Task 4).

---

### Task 1: Inisialisasi Dokumen FigCraft, Token Warna & Komponen Inti

**Files:**
- Create: `docs/design/artha-landing-ui.figcraft`

**Interfaces:**
- Consumes: Token warna Warm Retro & Pine Night dari Global Constraints; daftar nama file screenshot dari `docs/screenshots/` (listing nama file saja, tanpa membaca biner gambar).
- Produces: Halaman `01 Tokens & Components` berisi Variable Collection `ArthaLandingTheme` (mode `Light` dan `Dark`), serta 7 komponen master: `Comp/ButtonPrimary`, `Comp/ButtonSecondary`, `Comp/StageTabPill`, `Comp/HighlightCard`, `Comp/PrivacyPillarCard`, `Comp/PhoneFrame`, dan `Comp/ThemeToggle`.

- [ ] **Step 1: Buat dokumen FigCraft baru & struktur halaman**

Buat file `docs/design/artha-landing-ui.figcraft` lewat FigCraft MCP dengan 2 halaman: `01 Tokens & Components` dan `02 Landing Page`. Pastikan `artha-android-ui.figcraft` tidak dibuka atau diubah.

- [ ] **Step 2: Definisikan Variable Collection `ArthaLandingTheme` dan Text Styles**

Buat koleksi variabel dengan 2 mode (`Light`, `Dark`) untuk token:
- `bg/canvas`: Light `#FAFCE8`, Dark `#141917`
- `bg/surface`: Light `#FFFFFF`, Dark `#1E2522`
- `bg/subtle`: Light `#F1F4DC`, Dark `#252E2A`
- `text/primary`: Light `#181E1B`, Dark `#FAFCE8`
- `text/secondary`: Light `#4C5751`, Dark `#B7C2BC`
- `accent/coral`: Light `#EC6280`, Dark `#D95B76` (teks di atasnya `#FFFFFF`)
- `accent/teal`: Light `#34796B`, Dark `#2E6E61` (teks di atasnya `#FAFCE8`)
- `accent/mustard`: Light `#F0AE31`, Dark `#DDA02B` (teks di atasnya wajib `#181E1B` di kedua mode)
- `border/subtle`: Light `#E2E6CC`, Dark `#2F3A35`

Buat Text Styles Plus Jakarta Sans: `Display/Hero` (48px Bold desktop, 32px Bold mobile), `Heading/Section` (32px Bold / 24px Bold), `Heading/Card` (20px SemiBold), `Body/Regular` (16px Regular), `Body/Small` (14px Regular), `Label/Pill` (13px SemiBold), dan `Number/Tabular` (`tnum`).

- [ ] **Step 3: Bangun 7 komponen master di halaman `01 Tokens & Components`**

Buat komponen dengan Auto Layout dan radius membulat khas Artha (`radius 999` untuk tombol/pil, `radius 24` untuk kartu):
1. `Comp/ButtonPrimary` (height `48px`, padding `0 24`, fill `text/primary`, teks `bg/canvas`, radius `999`).
2. `Comp/ButtonSecondary` (height `48px`, stroke 1.5px `text/primary`, teks `text/primary`, radius `999`).
3. `Comp/ThemeToggle` (pil saklar `Warm Retro | Pine Night`, height `36px`, radius `999`).
4. `Comp/StageTabPill` (varian `Active` dan `Inactive`, height `40px`, radius `999`, teks `Label/Pill`).
5. `Comp/PhoneFrame` (bingkai HP rasio 9:20, radius `32`, bezel tipis `#181E1B`, slot konten layar `Fill` berlabel placeholder referensi screenshot `01-dashboard` sampai `05-input`).
6. `Comp/HighlightCard` (3 varian warna: `Coral`, `Teal`, `Mustard`; dilengkapi elemen kurva lengkung organik dekoratif di tepi/sudut kartu; teks di varian `Mustard` terkunci ke `#181E1B`).
7. `Comp/PrivacyPillarCard` (fill `bg/surface`, border `border/subtle`, radius `24`, ikon sederhana + judul + deskripsi 2 baris).

- [ ] **Step 4: Verifikasi struktur & kontras Task 1**

Periksa lewat inspeksi node FigCraft MCP bahwa:
- Tepat 2 halaman dan 7 komponen master tersedia.
- Tidak ada properti gradien ungu-biru atau efek blur/glassmorphism.
- Teks pada `Comp/HighlightCard` varian `Mustard` berwarna `#181E1B`.

---

### Task 2: Susun Frame `Landing_Desktop_Light_1440`

**Files:**
- Modify: `docs/design/artha-landing-ui.figcraft` (halaman `02 Landing Page`)

**Interfaces:**
- Consumes: `ArthaLandingTheme` (mode `Light`) dan 7 komponen dari Task 1.
- Produces: Frame `Landing_Desktop_Light_1440` (`width: 1440`, `height: Hug`, max content width `1120px`, vertikal Auto Layout) berisi Navbar + 4 bagian utuh yang menjadi sumber struktur untuk Task 3 dan sumber duplikasi untuk Task 4.

- [ ] **Step 1: Buat kerangka Navbar & Bagian 1 (Hero) pada `Landing_Desktop_Light_1440`**

Buat frame root `Landing_Desktop_Light_1440` dengan fill `bg/canvas`, Auto Layout vertikal `Hug`, padding vertikal `0`, kontainer dalam `1120px` terpusat:
- **Navbar (`height: 76px`):** Kiri logo `Artha` (referensi `splash_mark.png`), tengah 3 tautan (`Tampilan`, `Keunggulan`, `Privasi`), kanan `Comp/ThemeToggle` + `Comp/ButtonPrimary` kecil (`Unduh APK`).
- **Bagian 1 - Hero (2 kolom, gap `48px`):**
  - Kolom kiri: badge pil `Artha v1.1 • Gratis & 100% Offline`, headline `"Buku kas harian yang rapi, tanpa bikin akun."`, subteks `"Catat pemasukan, pengeluaran, budget bulanan, dan utang langsung dari HP Android tanpa iklan."`, baris tombol `Comp/ButtonPrimary` (`Unduh APK Terbaru`) + `Comp/ButtonSecondary` (`Lihat Tampilan`).
  - Kolom kanan: 1 instance `Comp/PhoneFrame` (label `01-dashboard-light.jpg`) diapit 2 kartu mini mengambang rapi (`Total Saldo Bersih Rp 881.590` dan `Sisa Budget 32%` dengan gaya `Number/Tabular`).

- [ ] **Step 2: Buat Bagian 2 (Panggung Interaktif 5 Layar)**

Susun blok di dalam kontainer `1120px`:
- Header blok: judul `"Lihat isi aplikasinya sebelum pasang."`, subteks 1 baris untuk mengajak berpindah tab dan mencoba tema.
- Baris 5 instance `Comp/StageTabPill`: `Dashboard` (Active), `Transaksi`, `Budget`, `Dompet`, `Catat`.
- Kartu Panggung (`radius 32`, fill tint lembut sesuai tab aktif, padding `40px`, 2 kolom):
  - Kiri: 1 `Comp/PhoneFrame` (label `01-dashboard-light.jpg`).
  - Kanan: label layar (`01 / Dashboard`), judul singkat (`"Ringkasan saldo dan tren dalam satu layar"`), 2 kalimat deskripsi tampilan (bukan pengulangan masalah di Bagian 3), serta `Comp/ThemeToggle` (`Warm Retro` aktif | `Pine Night`) dengan keterangan `"Ganti tema untuk melihat pratinjau mode gelap"`.

- [ ] **Step 3: Buat Bagian 3 (3 Kartu Color-Blocked Masalah Harian)**

Susun grid 3 kolom sejajar (gap `20px`) memakai 3 varian `Comp/HighlightCard` dengan aksen lengkung organik:
1. **Varian Coral:** Judul `"Catat 3 ketuk, saldo minus tetap jalan"` + 2 baris penjelasan (lupa catat uang masuk dulu tidak bikin catatan pengeluaran terhenti).
2. **Varian Teal:** Judul `"Budget akurat, biaya admin tidak tercampur"` + 2 baris penjelasan (pindah saldo antar dompet tetap bersih dari laporan belanja bulanan).
3. **Varian Mustard (teks `#181E1B`):** Judul `"Multi-dompet, cicilan & utang di satu tempat"` + 2 baris penjelasan (pisahkan kas harian, rekening, e-wallet, dan pantau sisa cicilan atau pinjaman teman).

- [ ] **Step 4: Buat Bagian 4 (Privasi, Cara Pasang APK & Footer)**

Susun di atas kanvas tenang `bg/canvas`:
- **3 Pilar Privasi (grid 3 kolom `Comp/PrivacyPillarCard`):** `Tersimpan di HP Kamu`, `Tanpa Akun & Tanpa Iklan`, `Cadangan Data Mandiri`.
- **Panduan Pasang APK (kartu horizontal `bg/surface`, radius `28`):** 3 langkah bernomor (`1. Unduh file APK`, `2. Izinkan pemasangan di Android bila diminta`, `3. Mulai catat langsung tanpa login`) + 1 kotak peringatan lembut (ikon info + teks pengingat untuk mengekspor cadangan data dari Pengaturan sebelum update dan tidak menghapus aplikasi lama).
- **CTA Akhir & Footer:** Logo Artha, tombol `Comp/ButtonPrimary` (`Unduh APK v1.1`), tautan teks `Lihat Catatan Rilis`, dan baris footer tipis (`Artha untuk Android • Gratis & Offline • Rilis di GitHub`).

- [ ] **Step 5: Verifikasi isi & kepatuhan aturan Task 2**

Periksa seluruh node teks di `Landing_Desktop_Light_1440`:
- Tidak ada kata: `flutter`, `dart`, `drift`, `sqlite`, `riverpod`, `json`, `pro`, `qris`, `bayar`, atau `donasi`.
- Tidak ada konten ganda antara Bagian 2 dan Bagian 3.
- Tinggi frame root otomatis mengikuti isi (`Hug`) tanpa elemen terpotong.

---

### Task 3: Susun Frame `Landing_Mobile_Light_390`

**Files:**
- Modify: `docs/design/artha-landing-ui.figcraft` (halaman `02 Landing Page`, posisikan `80px` di kanan `Landing_Desktop_Light_1440`)

**Interfaces:**
- Consumes: Komponen dari Task 1 dan salinan teks final dari Task 2 (`Landing_Desktop_Light_1440`).
- Produces: Frame `Landing_Mobile_Light_390` (`width: 390`, `height: Hug`, padding horizontal `20px`) yang dioptimalkan untuk pengguna browser HP Android.

- [ ] **Step 1: Buat Navbar ringkas & Hero 1 kolom untuk `390px`**

- **Navbar (`height: 64px`):** Logo `Artha` di kiri, ikon/pil singkat saklar tema + tombol kompak `Unduh` di kanan (tanpa daftar link teks berdesakan).
- **Hero:** Susun vertikal 1 kolom (gap `20px`), badge versi, headline `32px Bold`, subteks, tombol `Comp/ButtonPrimary` lebar penuh (`width: Fill`, `height: 48px`) di atas tombol `Comp/ButtonSecondary` lebar penuh (`height: 48px`), diikuti `Comp/PhoneFrame` terpusat (`width: 240px`) dengan 1 kartu ringkas di sudut bawah (hilangkan kartu kedua agar tidak sesak).

- [ ] **Step 2: Adaptasi Panggung Interaktif, 3 Kartu Masalah & Bagian Privasi ke 1 kolom**

- **Panggung Interaktif:** Tempatkan 5 `Comp/StageTabPill` dalam container horizontal ber-`clipsContent: true` (`width: Fill`) agar terasa seperti tab geser horizontal yang rapi; di bawahnya kartu panggung vertikal (`Comp/PhoneFrame` di atas, teks 2 baris + `Comp/ThemeToggle` di bawah).
- **3 Kartu Masalah Harian:** Tumpuk vertikal 1 kolom (gap `16px`, `width: Fill`) untuk Coral, Teal, dan Mustard.
- **Privasi, Cara Pasang & Footer:** Tumpuk 3 `Comp/PrivacyPillarCard` secara vertikal, langkah pasang 1-2-3 vertikal + kotak pengingat cadangan data, tombol CTA akhir lebar penuh (`height: 48px`), dan footer 2 baris terpusat.

- [ ] **Step 3: Verifikasi tata letak mobile Task 3**

Periksa lewat inspeksi ukuran node FigCraft MCP:
- Tidak ada elemen anak yang melebihi lebar konten `350px` (kecuali isi dalam strip horizontal `StageTabPill` yang sudah di-clip).
- Seluruh tombol CTA memenuhi `height >= 48px`.
- Semua teks terbaca tanpa tumpang tindih atau terpotong.

---

### Task 4: Buat `Landing_Desktop_Dark_1440` (Pine Night) & Dokumentasi `LANDING_DESIGN.md`

**Files:**
- Modify: `docs/design/artha-landing-ui.figcraft` (halaman `02 Landing Page`, posisikan `80px` di kanan `Landing_Mobile_Light_390`)
- Create: `docs/design/LANDING_DESIGN.md`

**Interfaces:**
- Consumes: `Landing_Desktop_Light_1440` (Task 2) dan `ArthaLandingTheme` mode `Dark` (Task 1).
- Produces: Frame `Landing_Desktop_Dark_1440` terkalibrasi kontras Pine Night, file `.figcraft` tersimpan rapi, dan spesifikasi ringkas `docs/design/LANDING_DESIGN.md` (maksimal 90 baris) untuk acuan sesi coding HTML/CSS berikutnya.

- [ ] **Step 1: Duplikasi frame Desktop & terapkan mode `Dark` (Pine Night)**

Duplikasi `Landing_Desktop_Light_1440` menjadi `Landing_Desktop_Dark_1440`, ubah variable mode frame ke `Dark`, ganti label referensi aset menjadi versi gelap (`splash_mark_dark.png`, `01-dashboard-dark.jpg`), dan atur status `Comp/ThemeToggle` ke `Pine Night` aktif.

- [ ] **Step 2: Kalibrasi kontras 3 kartu aksen & komponen gelap**

Periksa dan sesuaikan bila perlu:
- Kanvas `#141917` dan kartu `#1E2522` punya pemisahan jelas dengan `border/subtle` (`#2F3A35`).
- Kartu `Mustard` tetap memakai teks gelap `#181E1B`.
- Kartu `Coral` dan `Teal` tidak silau di latar gelap dan kontras teksnya >= 4.5:1.
- Simpan dokumen `docs/design/artha-landing-ui.figcraft`.

- [ ] **Step 3: Tulis ringkasan acuan kode `docs/design/LANDING_DESIGN.md`**

Tulis dokumen padat (maksimal 90 baris) yang mencatat:
- Daftar final hex token `Light` dan `Dark` plus skala tipografi.
- Struktur 4 bagian, ukuran container (`1120px` desktop, `20px` padding mobile), dan perilaku interaksi (5 tab Panggung Interaktif menukar gambar `screenshots/01-dashboard-*.jpg` sampai `05-input-*.jpg` serta warna tint kartu panggung; tombol tema menukar CSS theme + suffix `-light.jpg`/`-dark.jpg`).
- Daftar 3 frame di `docs/design/artha-landing-ui.figcraft` untuk referensi visual.

- [ ] **Step 4: Verifikasi akhir & commit di repositori privat**

```bash
git status
```
Expected: Hanya `docs/design/artha-landing-ui.figcraft` dan `docs/design/LANDING_DESIGN.md` yang bertambah (file `artha-android-ui.figcraft` dan folder `../artha-releases` tidak berubah).

```bash
git add docs/design/artha-landing-ui.figcraft docs/design/LANDING_DESIGN.md
git commit -m "design: add Artha landing page UI in FigCraft and design notes"
```
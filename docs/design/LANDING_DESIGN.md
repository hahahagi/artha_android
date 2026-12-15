# Artha Landing Page — Design Specification

Referensi visual final: `docs/design/artha-landing-ui.figcraft` (halaman `01 Tokens & Components` dan `02 Landing Page`).

## 1. Frame Referensi (Kanvas `02 Landing Page`)
- `Landing_Desktop_Light_1440` (`1440 x 3414`, Auto Layout vertical Hug, max container `1120px`, mode `Light`)
- `Landing_Mobile_Light_390` (`390 x 5105`, Auto Layout vertical Hug, padding horizontal `20px`, konten `350px`, mode `Light`)
- `Landing_Desktop_Dark_1440` (`1440 x 3414`, Auto Layout vertical Hug, max container `1120px`, mode `Dark`)

## 2. Color Tokens (`ArthaLandingTheme`)
| Token | Light (Warm Retro) | Dark (Pine Night) | Catatan Kontras |
| :--- | :--- | :--- | :--- |
| `bg/canvas` | `#FAFCE8` | `#141917` | Kanvas utama halaman |
| `bg/surface` | `#FFFFFF` | `#1E2522` | Kartu fitur, panduan, mini-card |
| `bg/subtle` | `#F1F4DC` | `#252E2A` | Pill toggle, badge, step card, CTA akhir |
| `text/primary` | `#181E1B` | `#FAFCE8` | Teks utama & fill tombol primer |
| `text/secondary` | `#4C5751` | `#B7C2BC` | Subteks, link navbar, footer (>= 7:1) |
| `text/accentTeal` | `#286155` | `#6DC4AE` | Label angka/indeks aksen di permukaan |
| `accent/coral` | `#EC6280` | `#D95B76` | Kartu Coral + teks `#181E1B` (5.34 / 4.60:1) |
| `accent/teal` | `#34796B` | `#2E6E61` | Kartu Teal + teks `#FAFCE8` (4.92 / 5.73:1) |
| `accent/mustard` | `#F0AE31` | `#DDA02B` | Kartu Mustard + teks `#181E1B` (8.71 / 7.37:1) |
| `border/subtle` | `#E2E6CC` | `#2F3A35` | Border kartu, navbar, footer (1px) |
| `stage/tintTeal` | `#EAF3EE` | `#1C2924` | Latar kartu panggung tab aktif |
| `warning/bg` / `border` | `#FDF3DA` / `#F0AE31` | `#2E2718` / `#DDA02B` | Kotak peringatan cadangan data APK |

## 3. Tipografi & Geometri
- Font utama: `Plus Jakarta Sans` (`font-variant-numeric: tabular-nums` / `tnum` wajib untuk nominal Rupiah & persentase).
- Skala: `Display/Hero` `48/56 Bold` (mobile `32/40 Bold`), `Heading/Section` `32/40 Bold` (mobile `24/32 Bold`), `Heading/Card` `20/28 SemiBold`, `Body/Regular` `16/26 Regular`, `Body/Small` `14/21 Regular`, `Label/Pill` `13/18 SemiBold`, `Number/Tabular` `20/26 Bold`.
- Radius & Target Sentuh: tombol & pil `999px`, kartu `24px`–`32px`, frame HP `9:20` (`32px` radius). Semua CTA wajib `min-height: 48px`.

## 4. Struktur 4 Bagian & Pemisahan Konten
- **Navbar:** `76px` desktop (`1120px` inner: logo `splash_mark`, 3 link `Tampilan | Keunggulan | Privasi`, `ThemeToggle`, `Unduh APK`); `64px` mobile (`logo`, pil tema ringkas, `Unduh` `48px`).
- **Bagian 1 (Hero):** 2 kolom desktop (`gap: 48px`) / 1 kolom mobile; badge `Artha v1.1 • Gratis & 100% Offline`, headline, CTA primer + sekunder, mockup HP `01-dashboard` + mini-card saldo & sisa budget (mobile hanya 1 mini-card).
- **Bagian 2 (Panggung Interaktif 5 Layar):** Hanya menampilkan 5 pratinjau layar nyata + ganti tema (dilarang mengulang narasi masalah Bagian 3). Mobile menempatkan 5 pil tab dalam strip horizontal `overflow-x: auto` (ter-clip).
- **Bagian 3 (3 Kartu Masalah Harian):** Grid 3 kolom (`gap: 20px`) / 1 kolom mobile (`gap: 16px`), aksen kurva organik sudut kartu: Coral (catat 3 ketuk & saldo minus), Teal (budget akurat bebas biaya admin transfer), Mustard (multi-dompet, cicilan & utang).
- **Bagian 4 (Privasi, Cara Pasang & Footer):** 3 kartu pilar privasi, panduan pasang APK 3 langkah + kotak pengingat ekspor cadangan data sebelum update, blok CTA akhir + link catatan rilis, dan footer tipis.

## 5. Perilaku Interaksi Web Statis
- **Tab Panggung (5 pil):** Menukar gambar layar di `PhoneFrame` secara berurutan:
  1. `Dashboard` → `screenshots/01-dashboard-<theme>.jpg` (tint `stage/tintTeal`)
  2. `Transaksi` → `screenshots/02-transactions-<theme>.jpg` (tint coral lembut)
  3. `Budget` → `screenshots/03-budget-<theme>.jpg` (tint mustard lembut)
  4. `Dompet` → `screenshots/04-wallets-<theme>.jpg` (tint teal lembut)
  5. `Catat` → `screenshots/05-input-<theme>.jpg` (tint coral lembut)
- **Saklar Tema (`Warm Retro` / `Pine Night`):** Menukar atribut/kelas tema CSS (`Light` ↔ `Dark`), mengganti suffix screenshot `-light.jpg` ↔ `-dark.jpg`, dan menukar logo `splash_mark.png` ↔ `splash_mark_dark.png`.

## 6. Guardrails Implementasi
- Tanpa gradien ungu-biru, tanpa efek blur/glassmorphism, dan tanpa layout dark bento.
- Dilarang menyebut istilah teknis (`Flutter`, `Dart`, `Drift`, `SQLite`, `Riverpod`, `JSON`), monetisasi, `Pro`, `QRIS`, `bayar`, atau `donasi` pada teks UI.

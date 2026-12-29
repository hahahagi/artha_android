import 'package:artha_android/data/ai/ai_client_models.dart';

const Set<String> readToolNames = <String>{
  'get_financial_insight',
  'query_transactions',
  'list_wallets_and_categories',
  'list_debts',
  'list_recurring_rules',
};

const Set<String> writeToolNames = <String>{
  'propose_transaction_action',
  'propose_budget_action',
  'propose_wallet_action',
  'propose_debt_action',
  'propose_recurring_action',
  'save_monthly_insight_report',
};

bool isReadTool(String toolName) => readToolNames.contains(toolName);

bool isWriteTool(String toolName) => writeToolNames.contains(toolName);

const List<AiToolDefinition> arthaAiTools = <AiToolDefinition>[
  // --- 5 READ TOOLS ---
  AiToolDefinition(
    name: 'get_financial_insight',
    description:
        'Ambil ringkasan insight keuangan deterministik, perbandingan MoM, top kategori, dan daftar budget untuk satu bulan (YYYY-MM).',
    parametersSchema: <String, dynamic>{
      'type': 'object',
      'properties': <String, dynamic>{
        'period_month': <String, dynamic>{
          'type': 'string',
          'description': 'Periode bulan format YYYY-MM, contoh: 2026-12.',
        },
      },
      'required': <String>['period_month'],
    },
  ),
  AiToolDefinition(
    name: 'query_transactions',
    description:
        'Cari dan filter daftar transaksi (maksimal 20 baris per panggilan). Gunakan untuk memeriksa detail atau mencari ID transaksi sebelum edit/hapus.',
    parametersSchema: <String, dynamic>{
      'type': 'object',
      'properties': <String, dynamic>{
        'period_month': <String, dynamic>{
          'type': 'string',
          'description': 'Filter bulan format YYYY-MM (opsional).',
        },
        'wallet_id': <String, dynamic>{
          'type': 'integer',
          'description': 'Filter ID dompet (opsional).',
        },
        'type': <String, dynamic>{
          'type': 'string',
          'enum': <String>['income', 'expense', 'transfer', 'debt_in', 'debt_out'],
          'description': 'Filter tipe transaksi (opsional).',
        },
        'search_query': <String, dynamic>{
          'type': 'string',
          'description': 'Kata kunci catatan, kategori, dompet, atau pihak (opsional).',
        },
        'limit': <String, dynamic>{
          'type': 'integer',
          'description': 'Batas jumlah baris hasil (1..20, default 20).',
        },
      },
    },
  ),
  AiToolDefinition(
    name: 'list_wallets_and_categories',
    description:
        'Tampilkan seluruh dompet (termasuk saldo dinamis saat ini) dan daftar kategori aktif beserta ID dan tipenya.',
    parametersSchema: <String, dynamic>{
      'type': 'object',
      'properties': <String, dynamic>{
        'include_archived_wallets': <String, dynamic>{
          'type': 'boolean',
          'description': 'Sertakan dompet yang sudah diarsipkan (default false).',
        },
      },
    },
  ),
  AiToolDefinition(
    name: 'list_debts',
    description:
        'Tampilkan daftar utang dan piutang beserta total, jumlah dibayar, sisa, progres cicilan, dan status lunas.',
    parametersSchema: <String, dynamic>{
      'type': 'object',
      'properties': <String, dynamic>{
        'direction': <String, dynamic>{
          'type': 'string',
          'enum': <String>['payable', 'receivable'],
          'description': 'Filter arah: payable (utang) atau receivable (piutang).',
        },
        'include_settled': <String, dynamic>{
          'type': 'boolean',
          'description': 'Sertakan yang sudah lunas (default true).',
        },
        'include_archived': <String, dynamic>{
          'type': 'boolean',
          'description': 'Sertakan yang diarsipkan (default false).',
        },
      },
    },
  ),
  AiToolDefinition(
    name: 'list_recurring_rules',
    description:
        'Tampilkan daftar jadwal transaksi rutin bulanan beserta nominal, tanggal jatuh tempo, status aktif, dan dompet/kategori.',
    parametersSchema: <String, dynamic>{
      'type': 'object',
      'properties': <String, dynamic>{
        'active_only': <String, dynamic>{
          'type': 'boolean',
          'description': 'Hanya tampilkan aturan aktif (default false).',
        },
      },
    },
  ),

  // --- 6 WRITE TOOLS ---
  AiToolDefinition(
    name: 'propose_transaction_action',
    description:
        'Usulkan pembuatan, perubahan, atau penghapusan transaksi (membutuhkan konfirmasi 1 ketuk pengguna).',
    parametersSchema: <String, dynamic>{
      'type': 'object',
      'properties': <String, dynamic>{
        'operation': <String, dynamic>{
          'type': 'string',
          'enum': <String>['create', 'update', 'delete'],
        },
        'transaction_id': <String, dynamic>{
          'type': 'integer',
          'description': 'Wajib untuk operasi update atau delete.',
        },
        'type': <String, dynamic>{
          'type': 'string',
          'enum': <String>['income', 'expense', 'transfer'],
        },
        'amount': <String, dynamic>{
          'type': 'integer',
          'description': 'Nominal bulat Rupiah (> 0).',
        },
        'wallet_id': <String, dynamic>{
          'type': 'integer',
          'description': 'ID dompet utama/asal.',
        },
        'destination_wallet_id': <String, dynamic>{
          'type': 'integer',
          'description': 'ID dompet tujuan (khusus transfer).',
        },
        'admin_fee': <String, dynamic>{
          'type': 'integer',
          'description': 'Biaya admin transfer (>= 0, opsional).',
        },
        'category_id': <String, dynamic>{
          'type': 'integer',
          'description': 'ID kategori (wajib untuk income/expense).',
        },
        'date': <String, dynamic>{
          'type': 'string',
          'description': 'Tanggal transaksi format YYYY-MM-DD.',
        },
        'note': <String, dynamic>{
          'type': 'string',
          'description': 'Catatan singkat transaksi (opsional).',
        },
      },
      'required': <String>['operation'],
    },
  ),
  AiToolDefinition(
    name: 'propose_budget_action',
    description:
        'Usulkan pengaturan, penghapusan, atau penyalinan budget bulanan (membutuhkan konfirmasi 1 ketuk pengguna).',
    parametersSchema: <String, dynamic>{
      'type': 'object',
      'properties': <String, dynamic>{
        'operation': <String, dynamic>{
          'type': 'string',
          'enum': <String>['set', 'delete', 'copy_previous_month'],
        },
        'budget_id': <String, dynamic>{
          'type': 'integer',
          'description': 'ID budget (opsional untuk delete jika category_id & period_month diberikan).',
        },
        'category_id': <String, dynamic>{
          'type': 'integer',
          'description': 'ID kategori pengeluaran (wajib untuk set).',
        },
        'period_month': <String, dynamic>{
          'type': 'string',
          'description': 'Periode bulan format YYYY-MM.',
        },
        'limit_amount': <String, dynamic>{
          'type': 'integer',
          'description': 'Target limit budget bulat Rupiah (> 0).',
        },
      },
      'required': <String>['operation', 'period_month'],
    },
  ),
  AiToolDefinition(
    name: 'propose_wallet_action',
    description:
        'Usulkan pembuatan, perubahan, pengarsipan, atau pemulihan dompet (membutuhkan konfirmasi 1 ketuk pengguna).',
    parametersSchema: <String, dynamic>{
      'type': 'object',
      'properties': <String, dynamic>{
        'operation': <String, dynamic>{
          'type': 'string',
          'enum': <String>['create', 'update', 'archive', 'restore'],
        },
        'wallet_id': <String, dynamic>{
          'type': 'integer',
          'description': 'Wajib untuk update, archive, atau restore.',
        },
        'name': <String, dynamic>{
          'type': 'string',
          'description': 'Nama dompet.',
        },
        'type': <String, dynamic>{
          'type': 'string',
          'enum': <String>['cash', 'bank', 'ewallet', 'other'],
        },
        'initial_balance': <String, dynamic>{
          'type': 'integer',
          'description': 'Saldo awal bulat Rupiah.',
        },
        'color_hex': <String, dynamic>{
          'type': 'string',
          'description': 'Kode warna hex, contoh: #355E3B.',
        },
        'icon_name': <String, dynamic>{
          'type': 'string',
          'description': 'Nama ikon dompet, contoh: wallet.',
        },
        'exclude_from_operational_balance': <String, dynamic>{
          'type': 'boolean',
          'description': 'Pisahkan dompet dari saldo operasional.',
        },
      },
      'required': <String>['operation'],
    },
  ),
  AiToolDefinition(
    name: 'propose_debt_action',
    description:
        'Usulkan pencatatan, pembayaran, pelunasan, atau pengarsipan utang/piutang (membutuhkan konfirmasi 1 ketuk pengguna).',
    parametersSchema: <String, dynamic>{
      'type': 'object',
      'properties': <String, dynamic>{
        'operation': <String, dynamic>{
          'type': 'string',
          'enum': <String>['create', 'record_payment', 'mark_closed', 'archive'],
        },
        'debt_id': <String, dynamic>{
          'type': 'integer',
          'description': 'Wajib untuk record_payment, mark_closed, atau archive.',
        },
        'direction': <String, dynamic>{
          'type': 'string',
          'enum': <String>['payable', 'receivable'],
        },
        'party_name': <String, dynamic>{
          'type': 'string',
          'description': 'Nama pihak pemberi/penerima utang.',
        },
        'total_amount': <String, dynamic>{
          'type': 'integer',
          'description': 'Nominal total utang/piutang (> 0).',
        },
        'amount': <String, dynamic>{
          'type': 'integer',
          'description': 'Nominal pembayaran cicilan (> 0, untuk record_payment).',
        },
        'installment_count': <String, dynamic>{
          'type': 'integer',
          'description': 'Jumlah cicilan (opsional).',
        },
        'due_date': <String, dynamic>{
          'type': 'string',
          'description': 'Tanggal jatuh tempo YYYY-MM-DD (opsional).',
        },
        'affect_wallet_now': <String, dynamic>{
          'type': 'boolean',
          'description': 'Apakah pencairan langsung memengaruhi saldo dompet sekarang.',
        },
        'payment_counts_as_expense': <String, dynamic>{
          'type': 'boolean',
          'description': 'Apakah pembayaran cicilan dihitung sebagai beban pengeluaran.',
        },
        'wallet_id': <String, dynamic>{
          'type': 'integer',
          'description': 'ID dompet terkait.',
        },
        'category_id': <String, dynamic>{
          'type': 'integer',
          'description': 'ID kategori pengeluaran (khusus pembayaran yang dihitung beban).',
        },
        'date': <String, dynamic>{
          'type': 'string',
          'description': 'Tanggal transaksi format YYYY-MM-DD (opsional).',
        },
        'note': <String, dynamic>{
          'type': 'string',
          'description': 'Catatan singkat (opsional).',
        },
      },
      'required': <String>['operation'],
    },
  ),
  AiToolDefinition(
    name: 'propose_recurring_action',
    description:
        'Usulkan pembuatan, perubahan, aktivasi/nonaktivasi, atau penghapusan jadwal transaksi rutin (membutuhkan konfirmasi 1 ketuk pengguna).',
    parametersSchema: <String, dynamic>{
      'type': 'object',
      'properties': <String, dynamic>{
        'operation': <String, dynamic>{
          'type': 'string',
          'enum': <String>['create', 'update', 'toggle_active', 'delete'],
        },
        'rule_id': <String, dynamic>{
          'type': 'integer',
          'description': 'Wajib untuk update, toggle_active, atau delete.',
        },
        'title': <String, dynamic>{
          'type': 'string',
          'description': 'Judul jadwal rutin.',
        },
        'type': <String, dynamic>{
          'type': 'string',
          'enum': <String>['income', 'expense'],
        },
        'amount': <String, dynamic>{
          'type': 'integer',
          'description': 'Nominal bulat Rupiah (> 0).',
        },
        'wallet_id': <String, dynamic>{
          'type': 'integer',
          'description': 'ID dompet sumber.',
        },
        'category_id': <String, dynamic>{
          'type': 'integer',
          'description': 'ID kategori.',
        },
        'day_of_month': <String, dynamic>{
          'type': 'integer',
          'description': 'Tanggal jatuh tempo setiap bulan (1..31).',
        },
        'is_active': <String, dynamic>{
          'type': 'boolean',
          'description': 'Status aktif aturan rutin.',
        },
        'auto_post': <String, dynamic>{
          'type': 'boolean',
          'description': 'Catat otomatis saat jatuh tempo tanpa lewat inbox.',
        },
      },
      'required': <String>['operation'],
    },
  ),
  AiToolDefinition(
    name: 'save_monthly_insight_report',
    description:
        'Usulkan penyimpanan ringkasan narasi analisis AI bulanan ke database agar tampil di layar Insight dan laporan ekspor PDF/Excel.',
    parametersSchema: <String, dynamic>{
      'type': 'object',
      'properties': <String, dynamic>{
        'period_month': <String, dynamic>{
          'type': 'string',
          'description': 'Periode bulan format YYYY-MM.',
        },
        'summary_text': <String, dynamic>{
          'type': 'string',
          'description': 'Teks ringkasan analisis Bahasa Indonesia yang ringkas dan akurat.',
        },
      },
      'required': <String>['period_month', 'summary_text'],
    },
  ),
];

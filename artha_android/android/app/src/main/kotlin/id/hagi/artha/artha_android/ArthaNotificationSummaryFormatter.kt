package id.hagi.artha.artha_android

enum class NotificationDirection {
    INCOME,
    EXPENSE,
    NEUTRAL,
}

data class FormattedNotificationSummary(
    val title: String,
    val body: String,
    val amount: Long?,
    val direction: NotificationDirection,
)

object ArthaNotificationSummaryFormatter {
    private val BALANCE_SEGMENT_REGEX = Regex(
        """\b(?:saldo\s+akhir|sisa\s+saldo|saldo\s+anda|saldo\s+tersedia|avail(?:able)?\s*bal(?:ance)?|balance)\b\s*[:=\-]?\s*(?:(?:rp|idr)\.?\s*)?\d[\d.,]*""",
        RegexOption.IGNORE_CASE,
    )

    private val AMOUNT_REGEX = Regex(
        """(?:rp|idr)\.?\s*([0-9][0-9.,]*)""",
        RegexOption.IGNORE_CASE,
    )

    private val INCOME_PATTERNS = listOf(
        Regex("""\bsent\s+.+\s+to\s+you\b"""),
        Regex("""\btransferred\s+.+\s+to\s+you\b"""),
        Regex("""\bkirim\s+.+\s+ke\s+(?:anda|kamu|rekeningmu)\b"""),
        Regex("""\buang\s+masuk\b"""),
        Regex("""\bdana\s+masuk\b"""),
        Regex("""\btransfer\s+masuk\b"""),
        Regex("""\bmenerima\b"""),
        Regex("""\bditerima\b"""),
        Regex("""\btop\s*up\s+berhasil\b"""),
    )

    private val EXPENSE_PATTERNS = listOf(
        Regex("""\byou\s+sent\b"""),
        Regex("""\bpembayaran\b"""),
        Regex("""\btransaksi\s+berhasil\b"""),
        Regex("""\bpembelian\b"""),
        Regex("""\bdibayar\b"""),
        Regex("""\bbayar\b"""),
        Regex("""\btransfer\s+ke\b"""),
        Regex("""\bterkirim\s+ke\b"""),
        Regex("""\btarik\s+tunai\b"""),
        Regex("""\bdebit\b"""),
        Regex("""\bkeluar\b"""),
    )

    private val WHITESPACE_REGEX = Regex("""\s+""")
    private val DECIMAL_SUFFIX_REGEX = Regex("""[.,]\d{2}$""")
    private val NON_DIGIT_REGEX = Regex("""[^0-9]""")

    fun format(appLabel: String, rawText: String): FormattedNotificationSummary {
        val safeAppLabel = appLabel.trim().ifEmpty { "Artha" }
        val normalized = normalizeText(rawText)
        val amount = extractPrimaryAmount(normalized)
        val direction = classifyDirection(normalized)

        val body = if (amount != null) {
            val formattedAmount = formatRupiah(amount)
            when (direction) {
                NotificationDirection.INCOME ->
                    "Kamu menerima $formattedAmount di $safeAppLabel?"
                NotificationDirection.EXPENSE ->
                    "Kamu mengeluarkan $formattedAmount dari $safeAppLabel?"
                NotificationDirection.NEUTRAL ->
                    "Transaksi $formattedAmount terdeteksi di $safeAppLabel. Perlu dicatat?"
            }
        } else {
            "Transaksi baru terdeteksi di $safeAppLabel. Perlu dicatat?"
        }

        return FormattedNotificationSummary(
            title = safeAppLabel,
            body = body,
            amount = amount,
            direction = direction,
        )
    }

    internal fun stripBalanceSegments(text: String): String {
        return BALANCE_SEGMENT_REGEX.replace(text, " ")
    }

    internal fun extractPrimaryAmount(rawText: String): Long? {
        val cleaned = stripBalanceSegments(rawText)
        for (match in AMOUNT_REGEX.findAll(cleaned)) {
            val rawDigits = match.groupValues[1]
            val parsed = parseAmountDigits(rawDigits)
            if (parsed != null && parsed > 0L) {
                return parsed
            }
        }
        return null
    }

    internal fun classifyDirection(rawText: String): NotificationDirection {
        val lower = normalizeText(rawText).lowercase()
        val matchesIncome = INCOME_PATTERNS.any { it.containsMatchIn(lower) }
        val matchesExpense = EXPENSE_PATTERNS.any { it.containsMatchIn(lower) }
        return when {
            matchesIncome && !matchesExpense -> NotificationDirection.INCOME
            matchesExpense && !matchesIncome -> NotificationDirection.EXPENSE
            else -> NotificationDirection.NEUTRAL
        }
    }

    internal fun formatRupiah(amount: Long): String {
        val digits = amount.toString()
        val grouped = digits.reversed().chunked(3).joinToString(".").reversed()
        return "Rp$grouped"
    }

    private fun parseAmountDigits(token: String): Long? {
        val trimmed = token.trim().trimEnd('.', ',')
        if (trimmed.isEmpty()) return null
        val withoutDecimals = if (DECIMAL_SUFFIX_REGEX.containsMatchIn(trimmed)) {
            trimmed.dropLast(3)
        } else {
            trimmed
        }
        val digitsOnly = NON_DIGIT_REGEX.replace(withoutDecimals, "")
        if (digitsOnly.isEmpty()) return null
        return digitsOnly.toLongOrNull()
    }

    private fun normalizeText(text: String): String {
        return WHITESPACE_REGEX.replace(text.trim(), " ")
    }
}

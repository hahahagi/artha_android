import 'dart:convert';

enum AiActionDomain {
  transaction,
  budget,
  wallet,
  debt,
  recurring,
  report,
}

class AiPreviewField {
  const AiPreviewField({
    required this.label,
    required this.value,
    this.semanticTone,
  });

  final String label;
  final String value;
  final String? semanticTone;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'label': label,
        'value': value,
        if (semanticTone != null) 'semanticTone': semanticTone,
      };

  static AiPreviewField fromJson(Map<String, dynamic> json) {
    return AiPreviewField(
      label: json['label'] as String? ?? '',
      value: json['value'] as String? ?? '',
      semanticTone: json['semanticTone'] as String?,
    );
  }
}

class AiActionProposal {
  const AiActionProposal({
    required this.toolName,
    required this.domain,
    required this.operation,
    required this.title,
    required this.isDestructive,
    required this.previewFields,
    required this.payload,
  });

  final String toolName;
  final AiActionDomain domain;
  final String operation;
  final String title;
  final bool isDestructive;
  final List<AiPreviewField> previewFields;
  final Map<String, dynamic> payload;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'toolName': toolName,
        'domain': domain.name,
        'operation': operation,
        'title': title,
        'isDestructive': isDestructive,
        'previewFields': previewFields.map((f) => f.toJson()).toList(),
        'payload': payload,
      };

  String toJsonString() => jsonEncode(toJson());

  static AiActionProposal fromJsonString(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Format JSON proposal AI tidak valid.');
    }
    final domainName = decoded['domain'] as String?;
    final domain = AiActionDomain.values.firstWhere(
      (d) => d.name == domainName,
      orElse: () => throw FormatException('Domain proposal tidak valid: $domainName'),
    );
    final rawFields = decoded['previewFields'];
    final fields = rawFields is List
        ? rawFields
            .whereType<Map<String, dynamic>>()
            .map(AiPreviewField.fromJson)
            .toList()
        : const <AiPreviewField>[];
    final rawPayload = decoded['payload'];
    final payload = rawPayload is Map<String, dynamic>
        ? rawPayload
        : <String, dynamic>{};

    return AiActionProposal(
      toolName: decoded['toolName'] as String? ?? '',
      domain: domain,
      operation: decoded['operation'] as String? ?? '',
      title: decoded['title'] as String? ?? '',
      isDestructive: decoded['isDestructive'] == true,
      previewFields: fields,
      payload: payload,
    );
  }
}

class AiProposalValidationResult {
  const AiProposalValidationResult._({
    this.proposal,
    this.validationError,
  });

  const AiProposalValidationResult.valid(AiActionProposal proposal)
      : this._(proposal: proposal);

  const AiProposalValidationResult.invalid(String error)
      : this._(validationError: error);

  final AiActionProposal? proposal;
  final String? validationError;

  bool get isValid => proposal != null && validationError == null;
}

class AiExecutionResult {
  const AiExecutionResult({
    required this.success,
    required this.message,
  });

  final bool success;
  final String message;
}

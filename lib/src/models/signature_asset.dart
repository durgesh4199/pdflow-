import '../core/ids.dart';
import '../core/json_store.dart';

enum SignatureSource { drawn, photo, imported }

/// A reusable signature, initial or stamp, stored as a transparent PNG.
class SignatureAsset {
  SignatureAsset({
    String? id,
    required this.label,
    required this.fileName,
    required this.pixelWidth,
    required this.pixelHeight,
    required this.createdAt,
    this.source = SignatureSource.imported,
    this.isDefault = false,
  }) : id = id ?? newId();

  factory SignatureAsset.fromJson(Map<String, dynamic> json) => SignatureAsset(
    id: json.str('id', newId()),
    label: json.str('label', 'Signature'),
    fileName: json.str('fileName'),
    pixelWidth: json.integer('pixelWidth', 1),
    pixelHeight: json.integer('pixelHeight', 1),
    createdAt: json.dateTime('createdAt'),
    source: json.enumByName(
      'source',
      SignatureSource.values,
      SignatureSource.imported,
    ),
    isDefault: json.boolean('isDefault'),
  );

  final String id;
  final String label;

  /// PNG file name inside the signatures directory.
  final String fileName;

  final int pixelWidth;
  final int pixelHeight;
  final DateTime createdAt;
  final SignatureSource source;

  /// The one offered first by the signature picker.
  final bool isDefault;

  double get aspectRatio => pixelHeight == 0 ? 1 : pixelWidth / pixelHeight;

  SignatureAsset copyWith({String? label, bool? isDefault}) => SignatureAsset(
    id: id,
    label: label ?? this.label,
    fileName: fileName,
    pixelWidth: pixelWidth,
    pixelHeight: pixelHeight,
    createdAt: createdAt,
    source: source,
    isDefault: isDefault ?? this.isDefault,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'fileName': fileName,
    'pixelWidth': pixelWidth,
    'pixelHeight': pixelHeight,
    'createdAt': createdAt.toIso8601String(),
    'source': source.name,
    'isDefault': isDefault,
  };
}

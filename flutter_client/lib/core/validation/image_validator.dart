import 'validators.dart';

/// Maximum size of one image file in bytes (10 MiB).
const int maxImageBytes = 10485760;

/// Maximum number of secondary files in one confirmation.
const int maxSecondaryFiles = 10;

/// Accepted MIME types.
const Set<String> allowedImageTypes = {'image/jpeg', 'image/png'};

/// Metadata of a selected file.
class ImageFileInfo {
  const ImageFileInfo({
    required this.name,
    required this.mimeType,
    required this.size,
  });

  final String name;
  final String mimeType;
  final int size;
}

/// Error for one rejected file. [fileName] lets the UI name the file.
class ImageError {
  const ImageError(this.fileName, this.code);

  final String fileName;
  final String code;

  @override
  bool operator ==(Object other) =>
      other is ImageError && other.fileName == fileName && other.code == code;

  @override
  int get hashCode => Object.hash(fileName, code);

  @override
  String toString() => 'ImageError($fileName, $code)';
}

/// Returns null when the file is JPEG or PNG and 1..10,485,760 bytes.
ImageError? validateImage(ImageFileInfo file) {
  if (!allowedImageTypes.contains(file.mimeType.trim().toLowerCase())) {
    return ImageError(file.name, ValidationCode.invalidType);
  }
  if (file.size < 1) return ImageError(file.name, ValidationCode.fileEmpty);
  if (file.size > maxImageBytes) {
    return ImageError(file.name, ValidationCode.fileTooLarge);
  }
  return null;
}

/// Validates every file and returns one error per rejected file.
List<ImageError> validateImages(Iterable<ImageFileInfo> files) =>
    files.map(validateImage).whereType<ImageError>().toList();

/// A selection of more than 10 secondary files is rejected.
String? validateSecondaryCount(int count) =>
    count > maxSecondaryFiles ? ValidationCode.tooMany : null;

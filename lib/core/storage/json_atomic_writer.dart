import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;

/// Writes JSON to disk using a temp file and atomic rename to avoid partial writes.
Future<void> writeJsonAtomically({
  required File target,
  required Map<String, dynamic> json,
}) async {
  final parent = target.parent;
  await parent.create(recursive: true);

  final encoder = const JsonEncoder.withIndent('  ');
  final payload = encoder.convert(json);

  // Validate that the payload can be decoded before committing to disk.
  jsonDecode(payload);

  final randomSuffix = Random.secure().nextInt(0xFFFFFF);
  final tempPath = p.join(
    parent.path,
    '.tmp-${DateTime.now().millisecondsSinceEpoch}-$randomSuffix',
  );
  final tempFile = File(tempPath);
  await tempFile.writeAsString(payload, flush: true);

  if (await target.exists()) {
    await target.delete();
  }

  await tempFile.rename(target.path);
}

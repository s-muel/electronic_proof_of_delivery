import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

@JS('compressPdfForUpload')
external JSPromise<JSString> _compressPdfForUpload(
  JSString base64,
  JSNumber targetBytes,
);

Future<Uint8List?> compressPdfInBrowser(
  Uint8List bytes, {
  required int targetBytes,
}) async {
  final response = await _compressPdfForUpload(
    base64Encode(bytes).toJS,
    targetBytes.toJS,
  ).toDart;
  final result = jsonDecode(response.toDart) as Map<String, dynamic>;
  if (result['ok'] != true || result['base64'] is! String) return null;
  return base64Decode(result['base64'] as String);
}

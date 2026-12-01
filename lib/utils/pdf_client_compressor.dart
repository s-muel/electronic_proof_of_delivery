import 'dart:typed_data';

import 'pdf_client_compressor_stub.dart'
    if (dart.library.js_interop) 'pdf_client_compressor_web.dart'
    as implementation;

Future<Uint8List?> compressPdfInBrowser(
  Uint8List bytes, {
  required int targetBytes,
}) => implementation.compressPdfInBrowser(bytes, targetBytes: targetBytes);

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class QuoteDocumentService {
  static Future<Map<String, dynamic>> request(Map<String, dynamic> data) async {
    const base = String.fromEnvironment('DOCUMENT_FUNCTION_BASE_URL');
    if (base.isEmpty && !kIsWeb) {
      throw StateError('This build needs the BAJ document server URL.');
    }
    final origin = base.isEmpty
        ? Uri.base.origin
        : base.replaceFirst(RegExp(r'/$'), '');
    final uri = Uri.parse('$origin/.netlify/functions/quote-document');
    if (uri.scheme != 'https' &&
        !['localhost', '127.0.0.1'].contains(uri.host)) {
      throw StateError('Use a secure BAJ document server.');
    }
    final token = await FirebaseAuth.instance.currentUser?.getIdToken();
    if (token == null) {
      throw StateError('Sign in again to manage supplier quotes.');
    }
    final response = await http
        .post(
          uri,
          headers: {
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          },
          body: jsonEncode(data),
        )
        .timeout(const Duration(seconds: 60));
    Map<String, dynamic> result;
    try {
      result = Map<String, dynamic>.from(jsonDecode(response.body) as Map);
    } catch (_) {
      throw StateError(
        'The quote document service is unavailable. Check its deployment.',
      );
    }
    if (response.statusCode != 200) {
      throw StateError(
        result['error']?.toString() ?? 'Could not manage the quote document.',
      );
    }
    return result;
  }
}

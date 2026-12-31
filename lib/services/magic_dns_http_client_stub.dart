import 'package:http/http.dart' as http;

/// Web / non-IO fallback HTTP client (browser handles DNS/TLS natively).
http.Client createMagicDnsHttpClient() => http.Client();

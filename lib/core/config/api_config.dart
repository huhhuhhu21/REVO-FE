class ApiConfig {
  ApiConfig._();

  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8080/api/v1',
  );

  static Uri get wsChatUri => buildWsChatUri(baseUrl);

  static Uri buildWsChatUri(String apiBaseUrl) {
    final parsed = Uri.parse(apiBaseUrl.trim());
    final wsScheme = switch (parsed.scheme.toLowerCase()) {
      'https' => 'wss',
      'http' => 'ws',
      'wss' => 'wss',
      'ws' => 'ws',
      _ => 'ws',
    };

    var basePath = parsed.path;
    if (basePath.endsWith('/')) {
      basePath = basePath.substring(0, basePath.length - 1);
    }
    if (basePath.endsWith('/api/v1')) {
      basePath = basePath.substring(0, basePath.length - '/api/v1'.length);
    }

    final wsPath = '$basePath/ws/chat';
    return parsed.replace(
      scheme: wsScheme,
      path: wsPath,
      query: null,
      fragment: null,
    );
  }

  static const Duration connectTimeout = Duration(seconds: 10);

  static const Duration receiveTimeout = Duration(seconds: 30);
}

/// Default secret names shared by inspector capture and console logging.
abstract final class RedactionDefaults {
  static const headers = <String>{
    'authorization',
    'cookie',
    'set-cookie',
    'x-api-key',
    'api-key',
    'proxy-authorization',
    'x-auth-token',
  };

  static const bodyKeys = <String>{
    'password',
    'token',
    'access_token',
    'refresh_token',
    'secret',
    'authorization',
    'api_key',
    'client_secret',
    'id_token',
  };

  static const replacement = '[REDACTED]';
  static const inspectorReplacement = '██REDACTED██';
}

/// Код ошибки в событии `error`
enum WsErrorCodeDto {
  badRequest('bad_request'),
  unauthorized('unauthorized'),
  notFound('not_found'),
  busy('busy'),
  rateLimited('rate_limited'),
  providerError('provider_error'),
  internal('internal'),
  unknown('');

  const WsErrorCodeDto(this.value);

  /// Значение в протоколе.
  final String value;

  static WsErrorCodeDto fromJson(String value) => values.firstWhere(
    (e) => e.value == value,
    orElse: () => unknown,
  );
}

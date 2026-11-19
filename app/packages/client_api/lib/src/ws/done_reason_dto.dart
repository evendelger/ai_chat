/// Причина завершения ответа в событии `done`
enum DoneReasonDto {
  complete,
  cancelled,
  unknown;

  static DoneReasonDto fromJson(String value) =>
      values.asNameMap()[value] ?? unknown;
}

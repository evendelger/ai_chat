import 'package:ai_chat/src/core/model/model.dart';
import 'package:client_api/client_api.dart';

extension PaginationMetaApiMapper on PaginationMetaDto {
  PaginationMeta toDomain() {
    return PaginationMeta(
      currentPage: currentPage,
      perPage: perPage,
      lastPage: lastPage,
      total: total,
      path: path,
      from: from,
      to: to,
      firstPageUrl: firstPageUrl,
      lastPageUrl: lastPageUrl,
      nextPageUrl: nextPageUrl,
      prevPageUrl: prevPageUrl,
    );
  }
}

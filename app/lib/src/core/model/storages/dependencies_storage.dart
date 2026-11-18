import 'package:ai_chat/src/core/api/api_client.dart';
import 'package:ai_chat/src/core/constant/config.dart';
import 'package:ai_chat/src/core/utils/logger.dart';
import 'package:client_api/client_api.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract class IDependenciesStorage {
  Dio get dio;
  SharedPreferences get sharedPreferences;
  ClientApi get client;
  FlutterSecureStorage get secureStorage;

  void close();
}

final class DependenciesStorage implements IDependenciesStorage {
  DependenciesStorage._({
    required this.dio,
    required this.sharedPreferences,
    required this.client,
    required this.secureStorage,
  });

  static Future<DependenciesStorage> create({
    required SharedPreferences sharedPreferences,
  }) async {
    const secureStorage = FlutterSecureStorage();

    final apiClient = ApiClient(
      talker: mainTalker,
      baseUrl: Config.apiBaseUrl,
    );
    final dio = apiClient.dio;

    final client = ClientApi(
      dio,
      baseUrl: Config.apiBaseUrl,
    );

    return DependenciesStorage._(
      dio: dio,
      sharedPreferences: sharedPreferences,
      client: client,
      secureStorage: secureStorage,
    );
  }

  @override
  final Dio dio;

  @override
  final SharedPreferences sharedPreferences;

  @override
  final ClientApi client;

  @override
  final FlutterSecureStorage secureStorage;

  @override
  void close() => dio.close();
}

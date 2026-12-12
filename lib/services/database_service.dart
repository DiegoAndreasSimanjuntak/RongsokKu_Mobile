import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/address_model.dart';
import '../models/barang_model.dart';
import '../models/collector_metrics_model.dart';
import '../models/harga_pengepul_model.dart';
import '../models/market_stats_model.dart';
import '../models/material_price_history_model.dart';
import '../models/pengepul_model.dart';
import '../models/riwayat_transaksi_model.dart';
import '../models/sengketa_model.dart';
import '../models/topup_model.dart';
import '../models/transaksi_model.dart';
import '../models/user_model.dart';

class DatabaseException implements Exception {
  final String message;
  final int? statusCode;
  const DatabaseException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

const minimumCollectorDeposit = 50000;

int calculateCollectorBalance(
  List<TopupModel> topups,
  List<TransaksiModel> requests,
) {
  final approvedTopups = topups
      .where((topup) => topup.status == 'disetujui')
      .fold<int>(0, (sum, topup) => sum + topup.amount);
  final commissions = requests
      .where((request) => request.status == 'selesai')
      .fold<int>(
        0,
        (sum, request) =>
            sum +
            (((request.finalTotal ?? request.estimatedTotal) * 0.05).round()),
      );
  return approvedTopups - commissions;
}

bool collectorCanAcceptRequests(int balance) =>
    balance >= minimumCollectorDeposit;

class DatabaseService {
  DatabaseService._();
  static final DatabaseService instance = DatabaseService._();

  static const String _baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2/rongsokku_api/api.php',
  );
  static const Duration _timeout = Duration(seconds: 15);
  UserModel? _currentUser;
  bool _sessionExpiredHandled = false;
  void Function()? onSessionExpired;

  UserModel? get currentUser => _currentUser;

  set currentUser(UserModel? user) {
    _currentUser = user;
    if (user != null) _sessionExpiredHandled = false;
  }

  Uri _uri(String resource, {Map<String, String> query = const {}}) {
    return Uri.parse(
      _baseUrl,
    ).replace(queryParameters: {'resource': resource, ...query});
  }

  Uri resolveUploadUri(String path) {
    final uri = Uri.tryParse(path);
    if (uri?.hasScheme == true) return uri!;
    return Uri.parse(_baseUrl).resolve(path);
  }

  Uri privateMediaUri(String kind, int id) =>
      _uri('private_media', query: {'kind': kind, 'id': '$id'});

  Map<String, String> get privateMediaHeaders {
    final token = currentUser?.sessionToken ?? '';
    return token.isEmpty ? const {} : {'Authorization': 'Bearer $token'};
  }

  Map<String, String> get _uploadHeaders => privateMediaHeaders;
  Map<String, String> get _jsonHeaders => {
    'Content-Type': 'application/json; charset=utf-8',
    ...privateMediaHeaders,
  };

  Map<String, dynamic> _decode(
    http.Response response, {
    bool handleUnauthorized = true,
  }) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw DatabaseException('Respons API tidak berformat JSON yang valid.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['message']?.toString() : null;
      if (response.statusCode == 401 && handleUnauthorized) {
        currentUser = null;
        if (!_sessionExpiredHandled) {
          _sessionExpiredHandled = true;
          onSessionExpired?.call();
        }
      }
      throw DatabaseException(
        message?.isNotEmpty == true ? message! : 'HTTP ${response.statusCode}',
        statusCode: response.statusCode,
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const DatabaseException('Bentuk respons API tidak sesuai.');
    }
    if (decoded['success'] == false) {
      throw DatabaseException(
        decoded['message']?.toString() ?? 'Permintaan API gagal.',
      );
    }
    return decoded;
  }

  Future<T> _request<T>(
    Future<http.Response> Function() send,
    T Function(Map<String, dynamic>) parse, {
    bool handleUnauthorized = true,
  }) async {
    try {
      final response = await send().timeout(_timeout);
      final body = _decode(response, handleUnauthorized: handleUnauthorized);
      final data = body['data'];
      if (data is! Map<String, dynamic>) {
        throw const DatabaseException('Data API tidak ditemukan.');
      }
      return parse(data);
    } on DatabaseException {
      rethrow;
    } on http.ClientException catch (error) {
      throw DatabaseException('Tidak dapat terhubung ke API: ${error.message}');
    } on FormatException catch (error) {
      throw DatabaseException('URL API tidak valid: ${error.message}');
    } catch (error) {
      throw DatabaseException('Permintaan database gagal: $error');
    }
  }

  Future<List<T>> _list<T>(
    String resource,
    T Function(Map<String, dynamic>) parse, {
    Map<String, String> filters = const {},
  }) async {
    try {
      final response = await http
          .get(_uri(resource, query: filters), headers: privateMediaHeaders)
          .timeout(_timeout);
      final body = _decode(response);
      final data = body['data'];
      final List<dynamic> rows;
      if (data is List) {
        rows = data;
      } else if (data is Map) {
        rows = [data];
      } else if (data == null && filters.containsKey('id')) {
        rows = [];
      } else {
        throw const DatabaseException('Daftar data API tidak valid.');
      }
      return rows
          .whereType<Map>()
          .map((item) => parse(Map<String, dynamic>.from(item)))
          .toList();
    } on DatabaseException {
      rethrow;
    } on http.ClientException catch (error) {
      throw DatabaseException('Tidak dapat terhubung ke API: ${error.message}');
    } on FormatException catch (error) {
      throw DatabaseException('URL API tidak valid: ${error.message}');
    } catch (error) {
      throw DatabaseException('Gagal membaca data: $error');
    }
  }

  Future<T> _create<T>(
    String resource,
    Map<String, dynamic> data,
    T Function(Map<String, dynamic>) parse,
  ) => _request(
    () => http.post(
      _uri(resource),
      headers: _jsonHeaders,
      body: jsonEncode(data),
    ),
    parse,
  );

  Future<T> _update<T>(
    String resource,
    int id,
    Map<String, dynamic> data,
    T Function(Map<String, dynamic>) parse,
  ) => _request(
    () => http.put(
      _uri(resource, query: {'id': '$id'}),
      headers: {..._jsonHeaders},
      body: jsonEncode(data),
    ),
    parse,
  );

  Future<void> _delete(String resource, int id) async {
    try {
      final response = await http
          .delete(
            _uri(resource, query: {'id': '$id'}),
            headers: privateMediaHeaders,
          )
          .timeout(_timeout);
      _decode(response);
    } on DatabaseException {
      rethrow;
    } on http.ClientException catch (error) {
      throw DatabaseException('Tidak dapat terhubung ke API: ${error.message}');
    } catch (error) {
      throw DatabaseException('Gagal menghapus data: $error');
    }
  }

  Future<List<BarangModel>> getBarang({
    Map<String, String> filters = const {},
  }) => _list('materials', BarangModel.fromMap, filters: filters);
  Future<List<MaterialPriceHistoryModel>> getPriceHistory({
    int? materialId,
    int? days,
  }) => _list(
    'material_price_history',
    MaterialPriceHistoryModel.fromMap,
    filters: {
      if (materialId != null) 'material_id': '$materialId',
      if (days != null) 'days': '$days',
    },
  );
  Future<MarketStatsModel> getMarketStats() => _request(
    () => http.get(_uri('stats'), headers: privateMediaHeaders),
    MarketStatsModel.fromMap,
  );
  Future<CollectorMetricsModel> getCollectorMetrics(int collectorId) =>
      _request(
        () => http.get(
          _uri(
            'collectors',
            query: {'action': 'metrics', 'id': '$collectorId'},
          ),
          headers: privateMediaHeaders,
        ),
        CollectorMetricsModel.fromMap,
      );
  Future<BarangModel> createBarang(BarangModel item) =>
      _create('materials', item.toMap(), BarangModel.fromMap);
  Future<BarangModel> updateBarang(int id, BarangModel item) =>
      _update('materials', id, item.toMap(), BarangModel.fromMap);
  Future<void> deleteBarang(int id) => _delete('materials', id);

  Future<List<UserModel>> getUsers({Map<String, String> filters = const {}}) =>
      _list('users', UserModel.fromMap, filters: filters);
  Future<UserModel> createUser(UserModel user, {required String password}) =>
      _create('users', {
        ...user.toMap(),
        'password': password,
      }, UserModel.fromMap);

  Future<UserModel> registerCollector({
    required String name,
    required String email,
    required String phone,
    required String password,
    required String shopName,
    required String shopAddress,
    required String district,
    required File ktpImage,
    required File shopImage,
  }) => _request(() async {
    final request =
        http.MultipartRequest(
            'POST',
            _uri('auth', query: {'action': 'register_collector'}),
          )
          ..headers.addAll(_uploadHeaders)
          ..fields['payload'] = jsonEncode({
            'name': name,
            'email': email,
            'phone': phone,
            'password': password,
            'shop_name': shopName,
            'shop_address': shopAddress,
            'district': district,
            'accepted_categories': const <String>[],
          })
          ..files.addAll([
            await http.MultipartFile.fromPath('ktp_image', ktpImage.path),
            await http.MultipartFile.fromPath('shop_image', shopImage.path),
          ]);
    return http.Response.fromStream(await request.send());
  }, UserModel.fromMap);

  Future<String> uploadUserAvatar(int userId, File image) => _request(() async {
    final request =
        http.MultipartRequest(
            'POST',
            _uri('media', query: {'action': 'update_avatar', 'id': '$userId'}),
          )
          ..headers.addAll(_uploadHeaders)
          ..files.add(await http.MultipartFile.fromPath('image', image.path));
    return http.Response.fromStream(await request.send());
  }, (data) => data['image_path']?.toString() ?? '');

  Future<String> uploadCollectorShopImage(int collectorId, File image) =>
      _request(() async {
        final request =
            http.MultipartRequest(
                'POST',
                _uri(
                  'media',
                  query: {'action': 'update_shop', 'id': '$collectorId'},
                ),
              )
              ..headers.addAll(_uploadHeaders)
              ..files.add(
                await http.MultipartFile.fromPath('image', image.path),
              );
        return http.Response.fromStream(await request.send());
      }, (data) => data['image_path']?.toString() ?? '');

  Future<String> uploadCollectorKtpImage(int collectorId, File image) =>
      _request(() async {
        final request =
            http.MultipartRequest(
                'POST',
                _uri(
                  'media',
                  query: {'action': 'update_ktp', 'id': '$collectorId'},
                ),
              )
              ..headers.addAll(_uploadHeaders)
              ..files.add(
                await http.MultipartFile.fromPath('image', image.path),
              );
        return http.Response.fromStream(await request.send());
      }, (data) => data['image_path']?.toString() ?? '');

  Future<UserModel> updateUser(
    int id,
    UserModel user, {
    String? oldPassword,
    String? newPassword,
  }) async {
    final values = user.toMap();
    final allowed = currentUser?.role == 'admin'
        ? {'name', 'email', 'phone', 'role', 'status', 'avatar_image'}
        : {'name', 'email', 'phone', 'avatar_image'};
    final profile = Map<String, dynamic>.fromEntries(
      values.entries.where((entry) => allowed.contains(entry.key)),
    );
    if (newPassword != null && newPassword.isNotEmpty) {
      profile['old_password'] = oldPassword ?? '';
      profile['password'] = newPassword;
    }
    final saved = await _update('users', id, profile, UserModel.fromMap);
    final sessionToken = saved.sessionToken.isNotEmpty
        ? saved.sessionToken
        : currentUser?.id == id
        ? currentUser!.sessionToken
        : user.sessionToken;
    return saved.copyWith(sessionToken: sessionToken);
  }

  Future<void> logout() async {
    final token = currentUser?.sessionToken ?? '';
    try {
      if (token.isNotEmpty) {
        await http
            .post(
              _uri('auth', query: {'action': 'logout'}),
              headers: _jsonHeaders,
              body: '{}',
            )
            .timeout(_timeout);
      }
    } on http.ClientException {
      // The local session must still be cleared when the API is unreachable.
    } on SocketException {
      // The local session must still be cleared when the API is unreachable.
    } on TimeoutException {
      // The local session must still be cleared when the API is unreachable.
    } finally {
      currentUser = null;
      _sessionExpiredHandled = false;
    }
  }

  Future<void> deleteUser(int id) => _delete('users', id);

  Future<void> deactivateUser(int id, String password) async {
    await _request<Map<String, dynamic>>(
      () => http.post(
        _uri('users', query: {'action': 'deactivate', 'id': '$id'}),
        headers: _jsonHeaders,
        body: jsonEncode({'password': password}),
      ),
      (data) => data,
    );
    currentUser = null;
  }

  Future<List<AddressModel>> getAddresses({
    Map<String, String> filters = const {},
  }) => _list('addresses', AddressModel.fromMap, filters: filters);
  Future<AddressModel> createAddress(AddressModel address) =>
      _create('addresses', address.toMap(), AddressModel.fromMap);
  Future<AddressModel> updateAddress(int id, AddressModel address) =>
      _update('addresses', id, address.toMap(), AddressModel.fromMap);
  Future<void> deleteAddress(int id) => _delete('addresses', id);

  Future<List<PengepulModel>> getPengepul({
    Map<String, String> filters = const {},
  }) => _list('collectors', PengepulModel.fromMap, filters: filters);
  Future<PengepulModel> createPengepul(PengepulModel item) =>
      _create('collectors', item.toMap(), PengepulModel.fromMap);
  Future<PengepulModel> updatePengepul(int id, PengepulModel item) {
    final values = item.toMap();
    const profileFields = {
      'name',
      'owner',
      'phone',
      'address',
      'district',
      'open_time',
      'close_time',
      'accepted_categories',
      'is_open',
    };
    const adminFields = {
      ...profileFields,
      'user_id',
      'distance_km',
      'rating',
      'transaction_count',
      'is_verified',
      'review_note',
    };
    final allowed = currentUser?.role == 'admin' ? adminFields : profileFields;
    final profile = Map<String, dynamic>.fromEntries(
      values.entries.where((entry) => allowed.contains(entry.key)),
    );
    return _update('collectors', id, profile, PengepulModel.fromMap);
  }

  Future<void> deletePengepul(int id) => _delete('collectors', id);

  Future<List<HargaPengepulModel>> getHargaPengepul({
    Map<String, String> filters = const {},
  }) => _list('collector_prices', HargaPengepulModel.fromMap, filters: filters);
  Future<HargaPengepulModel> createHargaPengepul(HargaPengepulModel item) =>
      _create('collector_prices', item.toMap(), HargaPengepulModel.fromMap);
  Future<HargaPengepulModel> updateHargaPengepul(
    int id,
    HargaPengepulModel item,
  ) =>
      _update('collector_prices', id, item.toMap(), HargaPengepulModel.fromMap);
  Future<void> deleteHargaPengepul(int id) => _delete('collector_prices', id);

  Future<List<TransaksiModel>> getTransaksi({
    Map<String, String> filters = const {},
  }) => _list('pickup_requests', TransaksiModel.fromMap, filters: filters);
  Future<int> getCollectorBalance(int collectorId) async {
    final topups = await getTopups(filters: {'collector_id': '$collectorId'});
    final requests = await getTransaksi(
      filters: {'collector_id': '$collectorId'},
    );
    return calculateCollectorBalance(topups, requests);
  }

  Future<TransaksiModel> createTransaksi(
    TransaksiModel item, {
    File? photoImage,
  }) {
    final data = {
      'collector_id': item.collectorId,
      'pickup_date': item.pickupDate,
      'time_slot': item.timeSlot,
      'address': item.address,
      'notes': item.notes,
      'items': [
        for (final material in item.items)
          {
            'material_id': material['material_id'],
            'weight_kg': material['weight_kg'],
          },
      ],
    };
    if (photoImage == null) {
      return _create('pickup_requests', data, TransaksiModel.fromMap);
    }
    return _request(() async {
      final request = http.MultipartRequest('POST', _uri('pickup_requests'))
        ..headers.addAll(_uploadHeaders)
        ..fields['payload'] = jsonEncode(data)
        ..files.add(
          await http.MultipartFile.fromPath('photo_image', photoImage.path),
        );
      return http.Response.fromStream(await request.send());
    }, TransaksiModel.fromMap);
  }

  Future<TransaksiModel> editPickupRequest(
    int id, {
    required List<Map<String, dynamic>> items,
    required String pickupDate,
    required String timeSlot,
    required String notes,
  }) => _update('pickup_requests', id, {
    'items': [
      for (final item in items)
        {'material_id': item['material_id'], 'weight_kg': item['weight_kg']},
    ],
    'pickup_date': pickupDate,
    'time_slot': timeSlot,
    'notes': notes,
  }, TransaksiModel.fromMap);
  Future<TransaksiModel> pickupAction(
    int id,
    String action, {
    Map<String, dynamic> body = const {},
  }) => _request(
    () => http.post(
      _uri('pickup_requests', query: {'action': action, 'id': '$id'}),
      headers: _jsonHeaders,
      body: jsonEncode(body),
    ),
    TransaksiModel.fromMap,
  );
  Future<SengketaModel> disputePickup(int requestId, String complaint) =>
      _request(
        () => http.post(
          _uri(
            'pickup_requests',
            query: {'action': 'dispute', 'id': '$requestId'},
          ),
          headers: _jsonHeaders,
          body: jsonEncode({'complaint': complaint}),
        ),
        SengketaModel.fromMap,
      );
  Future<void> deleteTransaksi(int id) => _delete('pickup_requests', id);

  Future<List<RiwayatTransaksiModel>> getRiwayatTransaksi({
    Map<String, String> filters = const {},
  }) => _list('transactions', RiwayatTransaksiModel.fromMap, filters: filters);

  Future<List<TopupModel>> getTopups({
    Map<String, String> filters = const {},
  }) => _list('topups', TopupModel.fromMap, filters: filters);
  Future<TopupModel> createTopup(TopupModel item, {required File proofImage}) =>
      _request(() async {
        final request = http.MultipartRequest('POST', _uri('topups'))
          ..headers.addAll(_uploadHeaders)
          ..fields.addAll({
            'code': item.code,
            'collector_id': '${item.collectorId}',
            'amount': '${item.amount}',
            'sender': item.sender,
          })
          ..files.add(
            await http.MultipartFile.fromPath('proof_image', proofImage.path),
          );
        final streamedResponse = await request.send();
        return http.Response.fromStream(streamedResponse);
      }, TopupModel.fromMap);
  Future<TopupModel> updateTopup(int id, TopupModel item) =>
      _update('topups', id, item.toMap(), TopupModel.fromMap);
  Future<void> deleteTopup(int id) => _delete('topups', id);

  Future<List<SengketaModel>> getSengketa({
    Map<String, String> filters = const {},
  }) => _list('disputes', SengketaModel.fromMap, filters: filters);
  Future<List<SengketaModel>> getSengketaForRequest(int requestId) =>
      getSengketa(filters: {'request_id': '$requestId'});
  Future<SengketaModel> resolveSengketa(
    int id,
    SengketaModel item, {
    int? resolvedTotal,
  }) => _request(
    () => http.post(
      _uri('disputes', query: {'action': 'resolve', 'id': '$id'}),
      headers: _jsonHeaders,
      body: jsonEncode({
        'resolution': item.resolution,
        'collector_note': item.collectorNote,
        'penalty': item.penalty,
        'resolved_total': ?resolvedTotal,
      }),
    ),
    SengketaModel.fromMap,
  );
  Future<void> deleteSengketa(int id) => _delete('disputes', id);

  Future<UserModel> login(String email, String password) => _request(
    () => http.post(
      _uri('auth', query: {'action': 'login'}),
      headers: _jsonHeaders,
      body: jsonEncode({'email': email, 'password': password}),
    ),
    UserModel.fromMap,
    handleUnauthorized: false,
  );
}

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/address_model.dart';
import '../models/barang_model.dart';
import '../models/harga_pengepul_model.dart';
import '../models/pengepul_model.dart';
import '../models/riwayat_transaksi_model.dart';
import '../models/sengketa_model.dart';
import '../models/topup_model.dart';
import '../models/transaksi_model.dart';
import '../models/user_model.dart';

class DatabaseException implements Exception {
  final String message;
  const DatabaseException(this.message);

  @override
  String toString() => message;
}

class DatabaseService {
  DatabaseService._();
  static final DatabaseService instance = DatabaseService._();

  static const String _baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2/rongsokku_api/api.php',
  );
  static const Duration _timeout = Duration(seconds: 15);
  UserModel? currentUser;

  Uri _uri(String resource, {Map<String, String> query = const {}}) {
    return Uri.parse(
      _baseUrl,
    ).replace(queryParameters: {'resource': resource, ...query});
  }

  Map<String, dynamic> _decode(http.Response response) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw DatabaseException('Respons API tidak berformat JSON yang valid.');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded is Map ? decoded['message']?.toString() : null;
      throw DatabaseException(
        message?.isNotEmpty == true ? message! : 'HTTP ${response.statusCode}',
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
    T Function(Map<String, dynamic>) parse,
  ) async {
    try {
      final response = await send().timeout(_timeout);
      final body = _decode(response);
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
          .get(_uri(resource, query: filters))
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
      headers: const {'Content-Type': 'application/json; charset=utf-8'},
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
      headers: const {'Content-Type': 'application/json; charset=utf-8'},
      body: jsonEncode(data),
    ),
    parse,
  );

  Future<void> _delete(String resource, int id) async {
    try {
      final response = await http
          .delete(_uri(resource, query: {'id': '$id'}))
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
  Future<UserModel> updateUser(int id, UserModel user) =>
      _update('users', id, user.toMap(), UserModel.fromMap);
  Future<void> deleteUser(int id) => _delete('users', id);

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
  Future<PengepulModel> updatePengepul(int id, PengepulModel item) =>
      _update('collectors', id, item.toMap(), PengepulModel.fromMap);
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
  Future<TransaksiModel> createTransaksi(TransaksiModel item) =>
      _create('pickup_requests', item.toMap(), TransaksiModel.fromMap);
  Future<TransaksiModel> updateTransaksi(int id, TransaksiModel item) =>
      _update('pickup_requests', id, item.toMap(), TransaksiModel.fromMap);
  Future<void> deleteTransaksi(int id) => _delete('pickup_requests', id);

  Future<List<RiwayatTransaksiModel>> getRiwayatTransaksi({
    Map<String, String> filters = const {},
  }) => _list('transactions', RiwayatTransaksiModel.fromMap, filters: filters);
  Future<RiwayatTransaksiModel> createRiwayatTransaksi(
    RiwayatTransaksiModel item,
  ) => _create('transactions', item.toMap(), RiwayatTransaksiModel.fromMap);
  Future<RiwayatTransaksiModel> updateRiwayatTransaksi(
    int id,
    RiwayatTransaksiModel item,
  ) => _update('transactions', id, item.toMap(), RiwayatTransaksiModel.fromMap);
  Future<void> deleteRiwayatTransaksi(int id) => _delete('transactions', id);

  Future<List<TopupModel>> getTopups({
    Map<String, String> filters = const {},
  }) => _list('topups', TopupModel.fromMap, filters: filters);
  Future<TopupModel> createTopup(TopupModel item) =>
      _create('topups', item.toMap(), TopupModel.fromMap);
  Future<TopupModel> updateTopup(int id, TopupModel item) =>
      _update('topups', id, item.toMap(), TopupModel.fromMap);
  Future<void> deleteTopup(int id) => _delete('topups', id);

  Future<List<SengketaModel>> getSengketa({
    Map<String, String> filters = const {},
  }) => _list('disputes', SengketaModel.fromMap, filters: filters);
  Future<List<SengketaModel>> getSengketaForRequest(int requestId) =>
      getSengketa(filters: {'request_id': '$requestId'});
  Future<SengketaModel> createSengketa(SengketaModel item) =>
      _create('disputes', item.toMap(), SengketaModel.fromMap);
  Future<SengketaModel> updateSengketa(int id, SengketaModel item) =>
      _update('disputes', id, item.toMap(), SengketaModel.fromMap);
  Future<SengketaModel> resolveSengketa(
    int id,
    SengketaModel item, {
    int? resolvedTotal,
  }) => _request(
    () => http.put(
      _uri('disputes', query: {'id': '$id'}),
      headers: const {'Content-Type': 'application/json; charset=utf-8'},
      body: jsonEncode({
        ...item.toMap(),
        'resolve_dispute': true,
        'resolved_total': ?resolvedTotal,
      }),
    ),
    SengketaModel.fromMap,
  );
  Future<void> deleteSengketa(int id) => _delete('disputes', id);

  Future<UserModel> login(String email, String password) => _request(
    () => http.post(
      _uri('auth', query: {'action': 'login'}),
      headers: const {'Content-Type': 'application/json; charset=utf-8'},
      body: jsonEncode({'email': email, 'password': password}),
    ),
    UserModel.fromMap,
  );
}

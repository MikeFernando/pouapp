import 'package:dio/dio.dart';

import '../../../../core/error/exceptions.dart';
import '../../../../core/network/api_client.dart';
import '../../domain/entities/license_status.dart';

abstract class LicenseRemoteDataSource {
  Future<LicenseStatus> fetch();

  Future<LicenseStatus> confirmApplePurchase(String signedTransaction);
}

class LicenseRemoteDataSourceImpl implements LicenseRemoteDataSource {
  LicenseRemoteDataSourceImpl({required this.apiClient});

  final ApiClient apiClient;

  @override
  Future<LicenseStatus> fetch() async {
    try {
      final response = await apiClient.dio.get<Map<String, dynamic>>(
        '/license',
      );
      return _parse(response.data);
    } on DioException catch (error) {
      mapDioException(error);
    }
  }

  @override
  Future<LicenseStatus> confirmApplePurchase(String signedTransaction) async {
    try {
      final response = await apiClient.dio.post<Map<String, dynamic>>(
        '/license/apple',
        data: {'signedTransaction': signedTransaction},
      );
      return _parse(response.data);
    } on DioException catch (error) {
      mapDioException(error);
    }
  }

  LicenseStatus _parse(Map<String, dynamic>? body) {
    final license = body?['license'];
    if (license is! Map) {
      throw ServerException('Resposta de licença inválida.');
    }
    final paidRaw = license['paidUntil'];
    return LicenseStatus(
      active: license['active'] == true,
      status: (license['status'] as String?) ?? 'unpaid',
      paidUntil: paidRaw is String ? DateTime.tryParse(paidRaw) : null,
      message: license['message'] as String?,
      reason: _parseReason(license['reason']),
      paidEmail: license['paidEmail'] as String?,
      checkedAt: DateTime.now().toUtc(),
    );
  }
}

LicenseBlockReason? _parseReason(Object? raw) {
  return switch (raw) {
    'wrong_email' => LicenseBlockReason.wrongEmail,
    'payment_required' => LicenseBlockReason.paymentRequired,
    _ => null,
  };
}

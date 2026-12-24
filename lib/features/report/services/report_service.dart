import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/network/api_client.dart';
import '../models/report_models.dart';

class ReportService {
  final _dio = ApiClient.instance.dio;

  Future<String> uploadEvidence(XFile image) async {
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(image.path, filename: image.name),
    });

    final response = await _dio.post(
      '/media/images',
      queryParameters: {'purpose': 'REPORT_EVIDENCE'},
      data: formData,
    );

    final data = response.data as Map<String, dynamic>;
    return data['uploadToken'] as String;
  }

  Future<UserReportRecord> createReport({
    required String type,
    int? reportedUserId,
    int? orderId,
    required String content,
    List<String> evidenceUploadTokens = const [],
    String? evidenceVideoUploadToken,
  }) async {
    final trimmed = content.trim();
    final videoToken = evidenceVideoUploadToken?.trim();

    final response = await _dio.post(
      '/reports',
      data: {
        'type': type,
        'reportedUserId': reportedUserId,
        'orderId': orderId,
        'content': trimmed.isEmpty ? null : trimmed,
        'evidenceUploadTokens': evidenceUploadTokens,
        if (videoToken != null && videoToken.isNotEmpty)
          'evidenceVideoUploadToken': videoToken,
      },
    );

    return UserReportRecord.fromJson(response.data as Map<String, dynamic>);
  }

  Future<ReportPage> getMyReports({
    int page = 0,
    int size = 20,
    String? type,
    String? status,
  }) async {
    final effectiveType = type != null && type != 'ALL' ? type : null;
    final effectiveStatus = status != null && status != 'ALL' ? status : null;

    final response = await _dio.get(
      '/reports/mine',
      queryParameters: {
        'page': page,
        'size': size,
        'type': ?effectiveType,
        'status': ?effectiveStatus,
      },
    );

    return ReportPage.fromJson(response.data as Map<String, dynamic>);
  }

  Future<UserReportRecord> getReportDetail(int reportId) async {
    final response = await _dio.get('/reports/$reportId');

    return UserReportRecord.fromJson(response.data as Map<String, dynamic>);
  }

  Future<ReportPage> getAdminReports({
    int page = 0,
    int size = 20,
    String? type,
    String? status,
    String? reporterId,
    String? reportedUserId,
    String? orderId,
  }) async {
    final effectiveType = type != null && type != 'ALL' ? type : null;
    final effectiveStatus = status != null && status != 'ALL' ? status : null;

    final response = await _dio.get(
      '/admin/reports',
      queryParameters: {
        'page': page,
        'size': size,
        'type': ?effectiveType,
        'status': ?effectiveStatus,
        'reporterId': ?reporterId,
        'reportedUserId': ?reportedUserId,
        'orderId': ?orderId,
      },
    );

    return ReportPage.fromJson(response.data as Map<String, dynamic>);
  }

  Future<ResolveReportResult> resolveAdminReport({
    required int reportId,
    required String resolutionAction,
    required String resolutionReason,
    int? targetUserId,
  }) async {
    final response = await _dio.post(
      '/admin/reports/$reportId/resolve',
      data: {
        'resolutionAction': resolutionAction,
        'resolutionReason': resolutionReason.trim(),
        'targetUserId': ?targetUserId,
      },
    );

    return ResolveReportResult.fromJson(response.data as Map<String, dynamic>);
  }
}

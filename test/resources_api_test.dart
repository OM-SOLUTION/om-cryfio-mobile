import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:om_cryfio/core/network/api_response.dart';
import 'package:om_cryfio/features/auth/data/datasources/registration_api.dart';
import 'package:om_cryfio/features/files/data/resources_api.dart';

/// A Dio whose requests are answered by [reply]. [requests] records them.
Dio _fakeBackend(
    List<RequestOptions> requests,
    Response<dynamic> Function(RequestOptions options) reply,
    ) {
  final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080'));
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        requests.add(options);
        final response = reply(options);
        if ((response.statusCode ?? 500) >= 400) {
          handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.badResponse,
              response: response,
            ),
          );
        } else {
          handler.resolve(response);
        }
      },
    ),
  );
  return dio;
}

Response<dynamic> _ok(
    RequestOptions options,
    Object? data, {
      int status = 200,
      Map<String, List<String>> headers = const {},
    }) => Response<dynamic>(
  requestOptions: options,
  statusCode: status,
  headers: Headers.fromMap(headers),
  data: {'success': true, 'status': status, 'code': 'OK', 'data': ?data},
);

const _time = '2026-12-11T10:00:00Z';

void main() {
  test('lists the root with paging headers', () async {
    final requests = <RequestOptions>[];
    final dio = _fakeBackend(
      requests,
          (options) => _ok(
        options,
        [
          {
            'id': 'f1',
            'type': 'FOLDER',
            'name': 'Photos',
            'fileExtension': null,
            'plaintextSizeBytes': null,
            'encryptedSizeBytes': null,
            'createdAt': _time,
            'updatedAt': _time,
          },
          {
            'id': 'r1',
            'type': 'FILE',
            'name': 'report.pdf',
            'fileExtension': 'pdf',
            'plaintextSizeBytes': 1024,
            'encryptedSizeBytes': 1100,
            'createdAt': _time,
            'updatedAt': _time,
          },
        ],
        headers: {
          'x-page': ['0'],
          'x-page-size': ['50'],
          'x-has-next': ['true'],
        },
      ),
    );
    addTearDown(dio.close);

    final page = await ResourcesApi(dio).listFolder();

    expect(requests.single.path, '/api/v1/resources');
    expect(requests.single.queryParameters, {'page': 0, 'size': 50});
    expect(page.hasNext, isTrue);
    expect(page.items.first.isFolder, isTrue);
    expect(page.items.first.plaintextSizeBytes, isNull);
    expect(page.items.last.fileExtension, 'pdf');
    expect(page.items.last.plaintextSizeBytes, 1024);
    expect(page.items.last.updatedAt, DateTime.utc(2026, 12, 11, 10));
  });

  test('lists a folder by id and stops when X-Has-Next is false', () async {
    final requests = <RequestOptions>[];
    final dio = _fakeBackend(
      requests,
          (options) => _ok(options, [], headers: {'x-has-next': ['false']}),
    );
    addTearDown(dio.close);

    final page = await ResourcesApi(
      dio,
    ).listFolder(parentFolderId: 'folder-1', page: 2, size: 10);

    expect(requests.single.queryParameters, {
      'parentFolderId': 'folder-1',
      'page': 2,
      'size': 10,
    });
    expect(page.items, isEmpty);
    expect(page.hasNext, isFalse);
  });

  test('refuses a page size above 100 before calling the server', () {
    final dio = _fakeBackend([], (options) => _ok(options, []));
    addTearDown(dio.close);

    expect(
          () => ResourcesApi(dio).listFolder(size: 101),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('creates a folder with a trimmed name at the root', () async {
    final requests = <RequestOptions>[];
    final dio = _fakeBackend(
      requests,
          (options) => _ok(options, {
        'folderId': 'new-folder',
        'parentFolderId': null,
        'name': 'Photos',
        'createdAt': _time,
      }, status: 201),
    );
    addTearDown(dio.close);

    final folder = await ResourcesApi(dio).createFolder(name: '  Photos ');

    expect(requests.single.method, 'POST');
    expect(requests.single.path, '/api/v1/folders');
    expect(requests.single.data, {'name': 'Photos', 'parentFolderId': null});
    expect(folder.folderId, 'new-folder');
    expect(folder.parentFolderId, isNull);
  });

  test('refuses an empty folder name', () {
    final dio = _fakeBackend([], (options) => _ok(options, {}));
    addTearDown(dio.close);

    expect(
          () => ResourcesApi(dio).createFolder(name: '   '),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('renames a resource', () async {
    final requests = <RequestOptions>[];
    final dio = _fakeBackend(
      requests,
          (options) => _ok(options, {
        'id': 'r1',
        'type': 'FILE',
        'name': 'final.docx',
        'fileExtension': 'docx',
        'updatedAt': _time,
      }),
    );
    addTearDown(dio.close);

    final renamed = await ResourcesApi(
      dio,
    ).rename(id: 'r1', name: 'final.docx');

    expect(requests.single.method, 'PATCH');
    expect(requests.single.path, '/api/v1/resources/r1/name');
    expect(requests.single.data, {'name': 'final.docx'});
    expect(renamed.fileExtension, 'docx');
  });

  test('moving to the root sends parentFolderId null', () async {
    final requests = <RequestOptions>[];
    final dio = _fakeBackend(
      requests,
          (options) => _ok(options, {
        'id': 'r1',
        'parentFolderId': null,
        'updatedAt': _time,
      }),
    );
    addTearDown(dio.close);

    final moved = await ResourcesApi(dio).move(id: 'r1');

    expect(requests.single.path, '/api/v1/resources/r1/parent');
    expect(requests.single.data, {'parentFolderId': null});
    expect(moved.parentFolderId, isNull);
  });

  test('a 404 becomes an ApiException with its code', () async {
    final dio = _fakeBackend(
      [],
          (options) => Response<dynamic>(
        requestOptions: options,
        statusCode: 404,
        data: {
          'success': false,
          'status': 404,
          'code': 'RESOURCE_NOT_FOUND',
          'message': 'Resource not found',
        },
      ),
    );
    addTearDown(dio.close);

    await expectLater(
      ResourcesApi(dio).move(id: 'gone', parentFolderId: 'folder-1'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 404)
            .having((e) => e.code, 'code', ApiErrorCode.notFound),
      ),
    );
  });

  test('resends the registration code', () async {
    final requests = <RequestOptions>[];
    final dio = _fakeBackend(requests, (options) => _ok(options, null));
    addTearDown(dio.close);

    await RegistrationApi(dio).resendVerificationCode(accountId: 'acc-1');

    expect(requests.single.method, 'POST');
    expect(
      requests.single.path,
      '/api/v1/registrations/acc-1/email-verification/resend',
    );
  });

  test('a resend that is too soon keeps the server message', () async {
    final dio = _fakeBackend(
      [],
          (options) => Response<dynamic>(
        requestOptions: options,
        statusCode: 429,
        data: {
          'success': false,
          'code': 'VERIFICATION_RESEND_TOO_SOON',
          'message': 'Please wait before requesting another code',
        },
      ),
    );
    addTearDown(dio.close);

    await expectLater(
      RegistrationApi(dio).resendVerificationCode(accountId: 'acc-1'),
      throwsA(
        isA<RegistrationApiException>().having(
              (e) => e.message,
          'message',
          'Please wait before requesting another code',
        ),
      ),
    );
  });
}
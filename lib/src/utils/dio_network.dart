import 'dart:typed_data';
// ignore_for_file: invalid_use_of_internal_member

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:dio/dio.dart';

import 'package:lolisnatcher/src/handlers/service_handler.dart';
import 'package:lolisnatcher/src/handlers/settings_handler.dart';
import 'package:lolisnatcher/src/services/local_network_permission.dart';
import 'package:lolisnatcher/src/utils/logger.dart';
import 'package:lolisnatcher/src/utils/tools.dart';

class DioNetwork {
  DioNetwork._();

  static Dio getClient({
    String? baseUrl,
    bool skipLogging = false,
  }) {
    final dio = Dio();

    final settingsHandler = SettingsHandler.instance;
    // final proxyType = ProxyType.fromName(settingsHandler.proxyType);
    // if (settingsHandler.useHttp2 &&
    //     (proxyType.isDirect || (proxyType.isSystem && systemProxyAddress.isEmpty) || getProxyConfigAddress().isEmpty)) {
    //   // dio.httpClientAdapter = NativeAdapter();
    //   dio.httpClientAdapter = Http2Adapter(
    //     ConnectionManager(
    //       idleTimeout: const Duration(seconds: 30),
    //     ),
    //   );
    // }

    dio.options.baseUrl = baseUrl ?? '';
    // dio.options.connectTimeout = Duration(seconds: 10);
    // dio.options.receiveTimeout = Duration(seconds: 30);
    // dio.options.sendTimeout = Duration(seconds: 10);

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (!await LocalNetworkPermission.ensureForUrl(options.uri.toString())) {
            handler.reject(
              DioException(
                requestOptions: options,
                error: 'Local network permission denied',
              ),
            );
            return;
          }
          handler.next(options);
        },
      ),
    );

    if (!skipLogging) {
      dio.interceptors.add(Logger.dioInterceptor!);
      dio.interceptors.add(settingsHandler.alice.getDioInterceptor());
    }
    cookieInterceptor(dio);

    return dio;
  }

  static Options mergeOptions(Options? options, Map<String, dynamic>? headers) {
    final usedOptions = options ?? defaultOptions;
    return usedOptions.copyWith(
      headers: {
        ...?headers ?? usedOptions.headers ?? defaultOptions.headers,
      },
    );
  }

  /// used to force alice to intercept query params, because if they are not separate from the url - dio doesn't give them to alice
  static Map<String, dynamic> separateUrlAndQueryParams(String url, Map<String, dynamic>? givenQueryParams) {
    final temp = Uri.tryParse(url);
    if (temp == null) {
      throw Exception('Url parsing failed: $url');
    }

    final String cleanUrl = temp.replace(queryParameters: {}).toString();
    final Map<String, dynamic> queryParams = {
      ...temp.queryParameters,
      ...?givenQueryParams,
    };

    // TODO create a separate class for this?
    return {
      'url': Uri.encodeFull(cleanUrl).replaceAll('%25', '%'),
      'query': queryParams.isEmpty ? null : queryParams,
    };
  }

  static Dio captchaInterceptor(Dio client, {String? customUserAgent}) {
    client.interceptors.add(
      InterceptorsWrapper(
        onResponse: (Response response, ResponseInterceptorHandler handler) async {
          // print('[response]');
          final bool captchaWasDetected = await Tools.checkForCaptcha(
            response,
            response.realUri,
            customUserAgent: customUserAgent,
          );
          if (!captchaWasDetected) {
            return handler.next(response);
          }

          final String oldCookie = response.requestOptions.headers['Cookie'] as String? ?? '';
          final String newCookie = await Tools.getCookies(response.requestOptions.uri.toString());
          final headers = {
            ...response.requestOptions.headers,
            'Cookie': '${oldCookie.replaceAll('cf_clearance', 'cf_clearance_old')} $newCookie'.trim(),
            Tools.captchaCheckHeader: 'done',
          };

          final opts = Options(
            method: response.requestOptions.method,
            headers: headers,
          );

          try {
            final cloneReq = await client.request(
              response.requestOptions.path,
              options: opts,
              data: response.requestOptions.data,
              queryParameters: response.requestOptions.queryParameters,
            );
            return handler.resolve(cloneReq);
          } catch (e) {
            return handler.next(response);
          }
        },
        onError: (DioException error, ErrorInterceptorHandler handler) async {
          // print('[error]: ${error.message} ${error.response?.statusCode}');
          final bool captchaWasDetected = await Tools.checkForCaptcha(error.response, error.requestOptions.uri);
          if (!captchaWasDetected) {
            return handler.next(error);
          }

          final String oldCookie = error.requestOptions.headers['Cookie'] as String? ?? '';
          final String newCookie = await Tools.getCookies(error.requestOptions.uri.toString());
          final headers = {
            ...error.requestOptions.headers,
            'Cookie': '${oldCookie.replaceAll('cf_clearance', 'cf_clearance_old')} $newCookie'.trim(),
            Tools.captchaCheckHeader: 'done',
          };

          final opts = Options(
            method: error.requestOptions.method,
            headers: headers,
          );

          try {
            final cloneReq = await client.request(
              error.requestOptions.path,
              options: opts,
              data: error.requestOptions.data,
              queryParameters: error.requestOptions.queryParameters,
            );
            return handler.resolve(cloneReq);
          } catch (e) {
            return handler.next(error);
          }
        },
      ),
    );
    return client;
  }

  static Dio cookieInterceptor(Dio client) {
    client.interceptors.add(
      InterceptorsWrapper(
        onRequest: (RequestOptions options, RequestInterceptorHandler handler) async {
          final String oldCookie = options.headers['Cookie'] as String? ?? '';
          final String newCookie = await Tools.getCookies(options.uri.toString());
          final headers = {
            ...options.headers,
            'Cookie': '$oldCookie $newCookie'.trim(),
          };
          options.headers = headers;
          return handler.next(options);
        },
        onResponse: (Response response, ResponseInterceptorHandler handler) async {
          final setCookies = response.headers['set-cookie'] ?? [];
          await Tools.saveCookies(
            response.requestOptions.uri.toString(),
            setCookies,
          );
          return handler.next(response);
        },
        onError: (DioException error, ErrorInterceptorHandler handler) async {
          final setCookies = error.response?.headers['set-cookie'] ?? [];
          await Tools.saveCookies(
            error.requestOptions.uri.toString(),
            setCookies,
          );
          return handler.next(error);
        },
      ),
    );

    return client;
  }

  static Options get defaultOptions {
    final options = Options(
      responseType: ResponseType.json,
      contentType: 'application/json',
      followRedirects: true,
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        'User-Agent': Tools.browserUserAgent,
      },
    );
    return options;
  }

  static Future<Response> get(
    String url, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    Map<String, dynamic>? headers = const {},
    CancelToken? cancelToken,
    void Function(int, int)? onReceiveProgress,
    Dio Function(Dio)? customInterceptor,
  }) async {
    final client = customInterceptor != null ? customInterceptor(getClient()) : getClient();
    final urlAndQuery = separateUrlAndQueryParams(url, queryParameters);

    final res = await client.get(
      urlAndQuery['url'],
      queryParameters: urlAndQuery['query'],
      options: mergeOptions(options, headers),
      cancelToken: cancelToken,
      onReceiveProgress: onReceiveProgress,
    );
    client.close();
    return res;
  }

  static Future<Response> post(
    String url, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    Map<String, dynamic>? headers = const {},
    CancelToken? cancelToken,
    void Function(int, int)? onReceiveProgress,
    void Function(int, int)? onSendProgress,
    Dio Function(Dio)? customInterceptor,
  }) async {
    final client = customInterceptor != null ? customInterceptor(getClient()) : getClient();
    final urlAndQuery = separateUrlAndQueryParams(url, queryParameters);

    final res = await client.post(
      urlAndQuery['url'],
      data: data,
      queryParameters: urlAndQuery['query'],
      options: mergeOptions(options, headers),
      cancelToken: cancelToken,
      onReceiveProgress: onReceiveProgress,
      onSendProgress: onSendProgress,
    );
    client.close();
    return res;
  }

  static Future<Response> head(
    String url, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    Map<String, dynamic>? headers = const {},
    CancelToken? cancelToken,
    void Function(int, int)? onReceiveProgress,
    void Function(int, int)? onSendProgress,
    Dio Function(Dio)? customInterceptor,
  }) async {
    final client = customInterceptor != null ? customInterceptor(getClient()) : getClient();
    final urlAndQuery = separateUrlAndQueryParams(url, queryParameters);

    final res = await client.head(
      urlAndQuery['url'],
      data: data,
      queryParameters: urlAndQuery['query'],
      options: mergeOptions(options, headers),
      cancelToken: cancelToken,
    );
    client.close();
    return res;
  }

  /// 69 mod: slows a download stream down to the "Download speed limit" setting (KB/s, 0 = no limit)
  static Stream<Uint8List> mod69Throttle(Stream<Uint8List> source) async* {
    final int kb = SettingsHandler.instance.mod69SpeedLimit;
    if (kb <= 0) {
      yield* source;
      return;
    }
    final int bytesPerSecond = kb * 1024;
    final watch = Stopwatch()..start();
    int sent = 0;
    await for (final chunk in source) {
      for (int start = 0; start < chunk.length; start += 16384) {
        final part = Uint8List.sublistView(chunk, start, math.min(start + 16384, chunk.length));
        sent += part.length;
        final int waitMs = (sent * 1000 ~/ bytesPerSecond) - watch.elapsedMilliseconds;
        if (waitMs > 0) await Future<void>.delayed(Duration(milliseconds: waitMs));
        yield part;
      }
    }
  }

  static Future<Response> download(
    String url,
    String savePath, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    Map<String, dynamic>? headers = const {},
    CancelToken? cancelToken,
    void Function(int, int)? onReceiveProgress,
    bool deleteOnError = true,
    Dio Function(Dio)? customInterceptor,
  }) async {
    final client = customInterceptor != null ? customInterceptor(getClient()) : getClient();
    final urlAndQuery = separateUrlAndQueryParams(url, queryParameters);

    // 69 mod: with a speed limit, read the stream ourselves and write it slowly
    if (SettingsHandler.instance.mod69SpeedLimit > 0) {
      final opts = DioMixin.checkOptions('GET', mergeOptions(options, headers));
      opts.responseType = ResponseType.stream;
      final Response<ResponseBody> res;
      try {
        res = await client.request<ResponseBody>(
          urlAndQuery['url'],
          data: data,
          options: opts,
          queryParameters: urlAndQuery['query'],
          cancelToken: cancelToken,
        );
      } finally {
        client.close();
      }
      final int total = int.tryParse(res.data!.headers[Headers.contentLengthHeader]?.first ?? '') ?? -1;
      final file = File(savePath);
      await file.parent.create(recursive: true);
      final sink = file.openWrite();
      int received = 0;
      try {
        await for (final part in mod69Throttle(res.data!.stream)) {
          if (cancelToken?.isCancelled == true) throw cancelToken!.cancelError ?? Exception('cancelled');
          sink.add(part);
          received += part.length;
          onReceiveProgress?.call(received, total);
        }
        await sink.close();
      } catch (e) {
        await sink.close();
        if (deleteOnError && await file.exists()) await file.delete();
        rethrow;
      }
      return res;
    }

    final res = await client.download(
      urlAndQuery['url'],
      savePath,
      data: data,
      queryParameters: urlAndQuery['query'],
      options: mergeOptions(options, headers),
      cancelToken: cancelToken,
      onReceiveProgress: onReceiveProgress,
      deleteOnError: deleteOnError,
    );
    client.close();
    return res;
  }

  static Future<Response> downloadCustom(
    String url,
    String savePath,
    String fileNameWoutExt,
    String fileExt,
    String mediaType, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    Map<String, dynamic>? headers = const {},
    CancelToken? cancelToken,
    void Function(int, int)? onReceiveProgress,
    String lengthHeader = Headers.contentLengthHeader,
    bool deleteOnError = true,
    Dio Function(Dio)? customInterceptor,
    String? subDir,
    bool mod69Process = false,
  }) async {
    final client = customInterceptor != null ? customInterceptor(getClient()) : getClient();
    final urlAndQuery = separateUrlAndQueryParams(url, queryParameters);

    options = DioMixin.checkOptions('GET', mergeOptions(options, headers));
    options.responseType = ResponseType.stream;
    Response<ResponseBody> response;
    try {
      response = await client.request<ResponseBody>(
        urlAndQuery['url'],
        data: data,
        options: options,
        queryParameters: urlAndQuery['query'],
        cancelToken: cancelToken ?? CancelToken(),
      );
    } on DioException catch (e) {
      if (e.type == DioExceptionType.badResponse) {
        e.response!.data = null;
      }
      rethrow;
    } finally {
      client.close();
    }

    response.headers = Headers.fromMap(response.data!.headers);

    final completer = Completer<Response>();
    Future<Response> future = completer.future;
    int received = 0;

    // 69 mod: speed limit
    final stream = mod69Throttle(response.data!.stream);
    bool compressed = false;
    int total = 0;
    final contentEncoding = response.headers.value(
      Headers.contentEncodingHeader,
    );
    if (contentEncoding != null) {
      compressed = ['gzip', 'deflate', 'compress'].contains(contentEncoding);
    }
    if (lengthHeader == Headers.contentLengthHeader && compressed) {
      total = -1;
    } else {
      total = int.parse(response.headers.value(lengthHeader) ?? '-1');
    }

    final String? fileUri = await ServiceHandler.createFileStreamFromSAFDirectory(
      fileNameWoutExt,
      mediaType,
      fileExt,
      savePath,
      subDir: subDir,
    );

    // 69 mod: send the file to Android in ~1 MB pieces instead of many tiny ones
    final pending = BytesBuilder(copy: false);
    const int batchSize = 1 << 20;

    Future<void>? asyncWrite;
    bool closed = false;
    // 69 mod: [waitWrite] = false when called from inside the failed write itself (no waiting on itself)
    Future<void> closeAndDelete({bool waitWrite = true}) async {
      if (!closed) {
        closed = true;
        if (waitWrite) {
          try {
            await asyncWrite;
          } catch (_) {}
        }
        if (fileUri == null) return;
        // 69 mod: always close the file first (rclone / RSAF only uploads closed files)
        try {
          await ServiceHandler.closeStreamToFileFromSAFDirectory(fileUri);
        } catch (_) {}
        if (deleteOnError && await ServiceHandler.existsFileStreamFromSAFDirectory(fileUri)) {
          await ServiceHandler.deleteStreamToFileFromSAFDirectory(fileUri);
        }
      }
    }

    if (fileUri == null) {
      completer.completeError(
        DioMixin.assureDioException(Exception('Error creating saf file'), response.requestOptions),
      );
    }

    late StreamSubscription subscription;
    subscription = stream.listen(
      (data) {
        pending.add(data);
        if (pending.length < batchSize) {
          onReceiveProgress?.call(received + pending.length, total);
          return;
        }
        subscription.pause();
        final chunk = pending.takeBytes();

        // Write file asynchronously
        asyncWrite = ServiceHandler.writeStreamToFileFromSAFDirectory(fileUri!, chunk)
            .then((result) {
              if (!result) {
                throw Exception('Did not write file bytes');
              }

              // Notify progress
              received += chunk.length;

              onReceiveProgress?.call(received, total);

              if (cancelToken == null || !cancelToken.isCancelled) {
                subscription.resume();
              }
            })
            .catchError((dynamic e, StackTrace s) async {
              try {
                await subscription.cancel();
                // 69 mod: never leave the file open (rclone / RSAF only uploads closed files)
                await closeAndDelete(waitWrite: false);
              } finally {
                completer.completeError(
                  DioMixin.assureDioException(e, response.requestOptions),
                );
              }
            });
      },
      onDone: () async {
        try {
          await asyncWrite;
          if (pending.length > 0) {
            final ok = await ServiceHandler.writeStreamToFileFromSAFDirectory(fileUri!, pending.takeBytes());
            if (!ok) {
              throw Exception('Did not write file bytes');
            }
          }
          closed = true;
          await ServiceHandler.closeStreamToFileFromSAFDirectory(fileUri!);
          if (mod69Process) {
            await ServiceHandler.mod69Process(fileUri);
          }
          completer.complete(response);
        } catch (e) {
          completer.completeError(
            DioMixin.assureDioException(e, response.requestOptions),
          );
        }
      },
      onError: (e, s) async {
        try {
          await closeAndDelete();
        } finally {
          completer.completeError(
            DioMixin.assureDioException(e, response.requestOptions),
          );
        }
      },
      cancelOnError: true,
    );
    unawaited(
      cancelToken?.whenCancel.then((_) async {
        await subscription.cancel();
        await closeAndDelete();
      }),
    );

    final timeout = response.requestOptions.receiveTimeout;
    if (timeout != null) {
      future = future.timeout(timeout).catchError((dynamic e, StackTrace s) async {
        await subscription.cancel();
        await closeAndDelete();
        if (e is TimeoutException) {
          throw DioException.receiveTimeout(
            timeout: timeout,
            requestOptions: response.requestOptions,
          );
        } else {
          throw e;
        }
      });
    }

    return DioMixin.listenCancelForAsyncTask(cancelToken, future);
  }

  static String badResponseExceptionMessage(int? statusCode) {
    if (statusCode == null) {
      return '';
    }

    String message = '';

    switch (statusCode) {
      case 100:
        message = 'Continue';
        break;
      case 101:
        message = 'Switching Protocols';
        break;
      case 102:
        message = 'Processing';
        break;
      case 103:
        message = 'Early Hints';
        break;
      case 200:
        message = 'OK';
        break;
      case 201:
        message = 'Created';
        break;
      case 202:
        message = 'Accepted';
        break;
      case 203:
        message = 'Non-Authoritative Information';
        break;
      case 204:
        message = 'No Content';
        break;
      case 205:
        message = 'Reset Content';
        break;
      case 206:
        message = 'Partial Content';
        break;
      case 207:
        message = 'Multi-Status';
        break;
      case 208:
        message = 'Already Reported';
        break;
      case 226:
        message = 'IM Used';
        break;
      case 300:
        message = 'Multiple Choices';
        break;
      case 301:
        message = 'Moved Permanently';
        break;
      case 302:
        message = 'Found';
        break;
      case 303:
        message = 'See Other';
        break;
      case 304:
        message = 'Not Modified';
        break;
      case 305:
        message = 'Use Proxy';
        break;
      case 307:
        message = 'Temporary Redirect';
        break;
      case 308:
        message = 'Permanent Redirect';
        break;
      case 400:
        message = 'Bad Request';
        break;
      case 401:
        message = 'Unauthorized';
        break;
      case 402:
        message = 'Payment Required';
        break;
      case 403:
        message = 'Forbidden';
        break;
      case 404:
        message = 'Not Found';
        break;
      case 405:
        message = 'Method Not Allowed';
        break;
      case 406:
        message = 'Not Acceptable';
        break;
      case 407:
        message = 'Proxy Authentication Required';
        break;
      case 408:
        message = 'Request Timeout';
        break;
      case 409:
        message = 'Conflict';
        break;
      case 410:
        message = 'Gone';
        break;
      case 411:
        message = 'Length Required';
        break;
      case 412:
        message = 'Precondition Failed';
        break;
      case 413:
        message = 'Payload Too Large';
        break;
      case 414:
        message = 'URI Too Long';
        break;
      case 415:
        message = 'Unsupported Media Type';
        break;
      case 416:
        message = 'Range Not Satisfiable';
        break;
      case 417:
        message = 'Expectation Failed';
        break;
      case 418:
        message = "I'm a teapot";
        break;
      case 421:
        message = 'Misdirected Request';
        break;
      case 422:
        message = 'Unprocessable Entity';
        break;
      case 423:
        message = 'Locked';
        break;
      case 424:
        message = 'Failed Dependency';
        break;
      case 425:
        message = 'Too Early';
        break;
      case 426:
        message = 'Upgrade Required';
        break;
      case 428:
        message = 'Precondition Required';
        break;
      case 429:
        message = 'Too Many Requests';
        break;
      case 431:
        message = 'Request Header Fields Too Large';
        break;
      case 444:
        message = 'No Response';
        break;
      case 451:
        message = 'Unavailable For Legal Reasons';
        break;
      case 499:
        message = 'Client Closed Request';
        break;
      case 500:
        message = 'Internal Server Error';
        break;
      case 501:
        message = 'Not Implemented';
        break;
      case 502:
        message = 'Bad Gateway';
        break;
      case 503:
        message = 'Service Unavailable';
        break;
      case 504:
        message = 'Gateway Timeout';
        break;
      case 505:
        message = 'HTTP Version Not Supported';
        break;
      case 506:
        message = 'Variant Also Negotiates';
        break;
      case 507:
        message = 'Insufficient Storage';
        break;
      case 508:
        message = 'Loop Detected';
        break;
      case 510:
        message = 'Not Extended';
        break;
      case 511:
        message = 'Network Authentication Required';
        break;
      case 599:
        message = 'Network Connect Timeout';
        break;
      default:
        message = '';
        break;
    }

    message += '\n';

    if (statusCode >= 100 && statusCode < 200) {
      message += 'This is an informational response - the request was received, continuing processing';
    } else if (statusCode >= 200 && statusCode < 300) {
      message += 'The request was successful';
    } else if (statusCode >= 300 && statusCode < 400) {
      message += 'Redirection: further action needs to be taken in order to complete the request';
    } else if (statusCode >= 400 && statusCode < 500) {
      message += 'Error - the request contains bad syntax or cannot be fulfilled';
    } else if (statusCode >= 500 && statusCode < 600) {
      message += 'Server error - the server failed to fulfill a request';
    } else {
      message += 'Unknown error';
    }

    return message;
  }
}

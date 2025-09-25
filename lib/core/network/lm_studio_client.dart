import 'package:flutter/foundation.dart';
import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import '../../config/your_config.dart';
import '../models/chat_message.dart';
import '../models/chat_response.dart';
import '../models/result.dart';
import '../exceptions/exceptions.dart';
import 'network_detector.dart';

class LMStudioClient {
  late Dio _dio;
  final String _baseUrl;
  bool _isInitialized = false;
  CancelToken? _currentCancelToken;

  LMStudioClient._(this._baseUrl);

  // Custom factory for your setup
  static Future<LMStudioClient> createForYourSetup({
    bool forceTailscale = false,
  }) async {
    String baseUrl;

    if (forceTailscale) {
      baseUrl = MyDeviceConfig.TAILSCALE_SERVER_URL;
      debugPrint('🌐 Using Tailscale connection: $baseUrl');
    } else {
      final networkType = await NetworkDetector().detectNetworkType();

      switch (networkType) {
        case NetworkType.vpn:
          baseUrl = MyDeviceConfig.TAILSCALE_SERVER_URL;
          debugPrint('🔐 Tailscale VPN detected, using: $baseUrl');
          break;
        case NetworkType.wifi:
          final localIP = await NetworkDetector().getWifiIP();
          if (localIP != null && localIP.startsWith('192.168.')) {
            baseUrl = MyDeviceConfig.LOCAL_SERVER_URL;
            debugPrint('📶 Local WiFi detected, using: $baseUrl');
          } else {
            baseUrl = MyDeviceConfig.TAILSCALE_SERVER_URL;
            debugPrint('🌍 Different network, using Tailscale: $baseUrl');
          }
          break;
        case NetworkType.mobile:
          baseUrl = MyDeviceConfig.TAILSCALE_SERVER_URL;
          debugPrint('📱 Mobile data detected, using Tailscale: $baseUrl');
          break;
        default:
          throw ConfigurationException(
              'No network connection available. Please check your connection.');
      }
    }

    final client = LMStudioClient._(baseUrl);
    await client._initialize();
    return client;
  }

  Future<void> _initialize() async {
    _dio = Dio();
    _dio.options.baseUrl = '$_baseUrl/v1';
    _dio.options.connectTimeout = const Duration(seconds: 15);
    _dio.options.receiveTimeout = const Duration(seconds: 60);
    _dio.options.headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    if (kDebugMode) {
      print('🚀 Initializing LM Studio Client');
      print('📍 Base URL: $_baseUrl');
      print('🤖 Default Model: ${MyDeviceConfig.DEFAULT_MODEL}');

      _dio.interceptors.add(LogInterceptor(
        requestBody: true,
        responseBody: true,
        responseHeader: false,
        requestHeader: false,
        error: true,
        logPrint: (o) => debugPrint('🔍 $o'),
      ));
    }

    _dio.interceptors.add(_createRetryInterceptor());
    _isInitialized = true;
  }

  InterceptorsWrapper _createRetryInterceptor() {
    return InterceptorsWrapper(
      onError: (error, handler) async {
        if (error.response?.statusCode == 429 || 
            error.type == DioExceptionType.connectionTimeout) {
          await Future.delayed(const Duration(seconds: 2));
          try {
            final cloneReq = await _dio.request(
              error.requestOptions.path,
              options: Options(
                method: error.requestOptions.method,
                headers: error.requestOptions.headers,
              ),
              data: error.requestOptions.data,
              queryParameters: error.requestOptions.queryParameters,
            );
            handler.resolve(cloneReq);
          } catch (e) {
            handler.next(error);
          }
        } else {
          handler.next(error);
        }
      },
    );
  }

  Future<Result<List<String>, Exception>> getModels() async {
    if (!_isInitialized) throw StateError('Client not initialized');

    try {
      final response = await _dio.get('/models');
      final List<dynamic> models = response.data['data'];
      final modelIds = models.map((m) => m['id'] as String).toList();
      return Success(modelIds);
    } on DioException catch (e) {
      return Failure(_handleDioException(e));
    } catch (e) {
      return Failure(Exception('Unexpected error: $e'));
    }
  }

  Future<Result<ChatResponse, Exception>> sendChatCompletion({
    required String model,
    required List<ChatMessage> messages,
    double temperature = 0.7,
    int maxTokens = 1000,
    bool stream = false,
  }) async {
    if (!_isInitialized) throw StateError('Client not initialized');

    try {
      final requestData = {
        'model': model,
        'messages': await Future.wait(messages.map((m) => m.toRequestJson())),
        'temperature': temperature,
        'max_tokens': maxTokens,
        'stream': stream,
      };

      final response = await _dio.post('/chat/completions', data: requestData);

      if (response.statusCode == 200) {
        return Success(ChatResponse.fromJson(response.data));
      } else {
        return Failure(ServerException(
          'HTTP ${response.statusCode}: ${response.statusMessage}',
          statusCode: response.statusCode,
        ));
      }
    } on DioException catch (e) {
      return Failure(_handleDioException(e));
    } catch (e) {
      return Failure(Exception('Unexpected error: $e'));
    }
  }

  Stream<String> streamChatCompletion({
    required String model,
    required List<ChatMessage> messages,
    double temperature = 0.7,
    int maxTokens = 1000,
  }) async* {
    if (!_isInitialized) throw StateError('Client not initialized');

    final requestData = {
      'model': model,
      'messages': await Future.wait(messages.map((m) => m.toRequestJson())),
      'temperature': temperature,
      'max_tokens': maxTokens,
      'stream': true,
    };

    try {
      // Prepare a cancel token so the request can be aborted
      _currentCancelToken = CancelToken();
      final response = await _dio.post<ResponseBody>(
        '/chat/completions',
        data: requestData,
        options: Options(responseType: ResponseType.stream),
        cancelToken: _currentCancelToken,
      );

      final byteStream = response.data!.stream;
      await for (final chunk in utf8.decoder.bind(byteStream)) {
        final lines = chunk.split('\n');
        for (final line in lines) {
          if (line.startsWith('data: ') && line != 'data: [DONE]') {
            try {
              final data = jsonDecode(line.substring(6));
              final content = data['choices'][0]['delta']['content'];
              if (content != null) yield content as String;
            } catch (e) {
              if (kDebugMode) {
                debugPrint('Error parsing stream chunk: $e');
              }
              continue;
            }
          }
        }
      }
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        // Swallow cancellation errors to allow graceful stop
      } else {
        yield '❌ Error: ${_handleDioException(e)}';
      }
    } catch (e) {
      yield '❌ Error: $e';
    }
    finally {
      _currentCancelToken = null;
    }
  }

  Future<Result<bool, Exception>> testConnection() async {
    try {
      final response = await _dio.get('/models')
          .timeout(const Duration(seconds: 5));
      return Success(response.statusCode == 200);
    } on TimeoutException catch (e) {
      return Failure(e);
    } catch (e) {
      return Failure(Exception('Connection test failed: $e'));
    }
  }

  Exception _handleDioException(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
        return TimeoutException('Connection timeout - check if LM Studio server is running');
      case DioExceptionType.receiveTimeout:
        return TimeoutException('Response timeout - server may be overloaded');
      case DioExceptionType.connectionError:
        return NetworkException('Connection error - check network connectivity and server status');
      case DioExceptionType.badResponse:
        final statusCode = e.response?.statusCode ?? 0;
        final message = e.response?.data?['error']?['message'] ?? e.message;
        return ServerException('Server error: $message', statusCode: statusCode);
      default:
        return Exception('Request failed: ${e.message}');
    }
  }

  void dispose() {
    _dio.close();
  }

  /// Cancels the current streaming/completion request if any.
  void cancelCurrentRequest() {
    try {
      _currentCancelToken?.cancel('Cancelled by user');
    } catch (_) {}
  }
}
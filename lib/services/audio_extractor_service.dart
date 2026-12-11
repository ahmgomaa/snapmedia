import 'package:flutter/services.dart';

class AudioExtractorService {
  static const MethodChannel _channel =
      MethodChannel('com.snapmedia.app/audio_extractor');

  Future<String> extractAudio({
    required String inputVideoPath,
    required String outputAudioPath,
  }) async {
    final result = await _channel.invokeMethod<String>('extractAudio', {
      'inputPath': inputVideoPath,
      'outputPath': outputAudioPath,
    });
    if (result == null || result.isEmpty) {
      throw PlatformException(
        code: 'EMPTY_OUTPUT',
        message: 'Native audio extraction returned an empty file path',
      );
    }
    return result;
  }
}

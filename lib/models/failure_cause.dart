import 'dart:io';

import 'package:dio/dio.dart';

/// Why a link or a download failed, in the terms the app can actually tell
/// apart today.
///
/// Each cause has its own sentence in the ARB files, so the UI never falls back
/// to one generic failure line. A cause the app cannot recognise stays
/// [unknown] rather than being guessed: it is never told the site changed or
/// that an update exists, because it does not know either.
enum FailureCause {
  /// The link is not one the app knows what to do with.
  unknownLink,

  /// A site extractor was asked and could not read the page.
  extractorFailed,

  /// The media host answered 403/404/410: the link it handed out is dead.
  linkExpired,

  /// No connection, DNS failure, timeout, TLS failure.
  network,

  /// The device has no room left for the file.
  noSpace,

  /// The app is not allowed to write to storage.
  permission,

  /// Anything else.
  unknown,
}

/// A failure that already knows its cause.
///
/// Thrown where the failure is recognised, so the UI reads the cause from the
/// failure itself instead of guessing from an exception type, and so no
/// English sentence has to travel up from a service as the message.
class CauseFailure implements Exception {
  const CauseFailure(this.cause);

  final FailureCause cause;

  @override
  String toString() => 'CauseFailure(${cause.name})';
}

/// Classifies a failure thrown while downloading a file.
FailureCause classifyDownloadFailure(Object error) {
  if (error is DioException) {
    final status = error.response?.statusCode;
    if (status == 403 || status == 404 || status == 410) {
      return FailureCause.linkExpired;
    }
    if (status != null) return FailureCause.unknown;
    return FailureCause.network;
  }
  if (error is SocketException ||
      error is HandshakeException ||
      error is TlsException) {
    return FailureCause.network;
  }
  if (error is FileSystemException) {
    final code = error.osError?.errorCode;
    // ENOSPC 28 on Linux/Android, 112 on Windows; EDQUOT 122.
    if (code == 28 || code == 112 || code == 122) return FailureCause.noSpace;
    // EACCES 13, EPERM 1, EROFS 30.
    if (code == 13 || code == 1 || code == 30) return FailureCause.permission;
    final text = '${error.message} ${error.osError?.message ?? ''}'.toLowerCase();
    if (text.contains('no space')) return FailureCause.noSpace;
    if (text.contains('permission denied') || text.contains('read-only')) {
      return FailureCause.permission;
    }
    return FailureCause.unknown;
  }
  final text = error.toString().toLowerCase();
  if (text.contains('no space left')) return FailureCause.noSpace;
  if (text.contains('permission denied')) return FailureCause.permission;
  if (text.contains('socketexception') || text.contains('failed host lookup')) {
    return FailureCause.network;
  }
  return FailureCause.unknown;
}

/// Classifies a failure the extractor reported.
///
/// `NO_EXTRACTOR` means the link is not a single video the site extractor can
/// read, which is the app not recognising the link rather than a broken site.
FailureCause classifyExtractorFailure(String? code) {
  if (code == 'NO_EXTRACTOR') return FailureCause.unknownLink;
  return FailureCause.extractorFailed;
}

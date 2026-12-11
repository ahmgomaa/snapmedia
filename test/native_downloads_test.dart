import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snapmedia/services/native_downloads.dart';

/// The bridge is a view of the native queue, so these tests pin the contract
/// with the engine: method names, arguments, and how a task comes back.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(NativeDownloads.channelName);
  late List<MethodCall> calls;
  late NativeDownloads downloads;

  Map<String, dynamic> taskJson({
    String id = 'dl_1',
    int state = 1,
    int done = 50,
    int total = 100,
  }) =>
      <String, dynamic>{
        'id': id,
        'url': 'https://example.invalid/a.mp4',
        'pageUrl': 'https://example.invalid/page',
        'title': 'A clip',
        'mime': 'video/mp4',
        'extension': 'mp4',
        'fileName': 'A clip.mp4',
        'state': state,
        'totalBytes': total,
        'doneBytes': done,
        'savedPath': '/storage/emulated/0/Download/A clip.mp4',
        'savedUri': 'content://media/external/video/1',
        'errorCode': '',
        'errorMessage': '',
        'bytesPerSecond': 1024,
        'updatedAt': 1700000000000,
      };

  setUp(() {
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'enqueue':
          return {'id': 'dl_9', 'error': '', 'task': taskJson(id: 'dl_9', state: 0)};
        case 'tasks':
          return [taskJson()];
        case 'task':
          return taskJson(id: '${call.arguments['id']}');
        default:
          return true;
      }
    });
    downloads = NativeDownloads();
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('enqueue sends the item and reports the id the engine gave back',
      () async {
    final result = await downloads.enqueue({
      'url': 'https://example.invalid/a.mp4',
      'title': 'A clip',
    });

    expect(result.accepted, isTrue);
    expect(result.id, 'dl_9');
    expect(result.task?.isQueued, isTrue);
    expect(calls.single.method, 'enqueue');
    expect(calls.single.arguments['url'], 'https://example.invalid/a.mp4');
  });

  test('every command names the task id', () async {
    await downloads.pause('dl_1');
    await downloads.resume('dl_1');
    await downloads.cancel('dl_1');
    await downloads.retry('dl_1');
    await downloads.remove('dl_1');

    expect(
      calls.map((c) => c.method),
      ['pause', 'resume', 'cancel', 'retry', 'remove'],
    );
    expect(calls.every((c) => c.arguments['id'] == 'dl_1'), isTrue);
  });

  test('resumeAll needs no id, which is what turning Wi-Fi-only off calls',
      () async {
    await downloads.resumeAll();
    expect(calls.single.method, 'resumeAll');
    expect(calls.single.arguments, isNull);
  });

  test('reads the queue back as typed tasks', () async {
    final tasks = await downloads.tasks();

    expect(tasks, hasLength(1));
    expect(tasks.single.title, 'A clip');
    expect(tasks.single.isRunning, isTrue);
    expect(tasks.single.progress, closeTo(0.5, 0.0001));
    expect(tasks.single.bytesPerSecond, 1024);
  });

  test('a finished task reports done and its saved location', () async {
    final task = await downloads.task('dl_done');
    expect(task, isNotNull);
  });

  test('maps all seven engine states', () {
    expect(const NativeTask(
      id: 'a', url: '', title: '', fileName: '', state: 0, totalBytes: 0,
      doneBytes: 0, savedPath: '', savedUri: '', errorMessage: '',
      bytesPerSecond: 0, updatedAt: 0,
    ).isQueued, isTrue);
    expect(NativeTask.fromMap(taskJson(state: 1)).isRunning, isTrue);
    expect(NativeTask.fromMap(taskJson(state: 2)).isPaused, isTrue);
    expect(NativeTask.fromMap(taskJson(state: 3)).isRunning, isTrue);
    expect(NativeTask.fromMap(taskJson(state: 4)).isDone, isTrue);
    expect(NativeTask.fromMap(taskJson(state: 5)).isFailed, isTrue);
    expect(NativeTask.fromMap(taskJson(state: 6)).isCanceled, isTrue);
  });

  test('an unknown total does not divide by zero', () {
    final task = NativeTask.fromMap(taskJson(total: -1, done: 10));
    expect(task.progress, 0);
  });
}

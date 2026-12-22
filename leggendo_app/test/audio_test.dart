// ignore_for_file: depend_on_referenced_packages
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:leggendo/audio/reader_audio.dart';
import 'package:leggendo/models.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class FakeAudio extends JustAudioPlatform {
  final players = <FakePlayer>[];
  @override
  Future<AudioPlayerPlatform> init(InitRequest r) async {
    final p = FakePlayer(r.id);
    players.add(p);
    return p;
  }

  @override
  Future<DisposePlayerResponse> disposePlayer(DisposePlayerRequest r) async =>
      DisposePlayerResponse();
  @override
  Future<DisposeAllPlayersResponse> disposeAllPlayers(
    DisposeAllPlayersRequest r,
  ) async => DisposeAllPlayersResponse();
}

class FakePlayer extends AudioPlayerPlatform {
  FakePlayer(super.id);
  final events = StreamController<PlaybackEventMessage>.broadcast();
  final data = StreamController<PlayerDataMessage>.broadcast();

  void emit(ProcessingStateMessage s) => events.add(
    PlaybackEventMessage(
      processingState: s,
      updateTime: DateTime.now(),
      updatePosition: Duration.zero,
      bufferedPosition: Duration.zero,
      duration: const Duration(seconds: 2),
      icyMetadata: null,
      currentIndex: 0,
      androidAudioSessionId: null,
    ),
  );

  @override
  Stream<PlaybackEventMessage> get playbackEventMessageStream => events.stream;
  @override
  Stream<PlayerDataMessage> get playerDataMessageStream => data.stream;
  @override
  Future<LoadResponse> load(LoadRequest r) async {
    emit(ProcessingStateMessage.loading);
    await Future.delayed(const Duration(milliseconds: 15));
    emit(ProcessingStateMessage.ready);
    return LoadResponse(duration: const Duration(seconds: 2));
  }

  @override
  Future<PlayResponse> play(PlayRequest r) async => PlayResponse();
  @override
  Future<PauseResponse> pause(PauseRequest r) async => PauseResponse();
  @override
  Future<SeekResponse> seek(SeekRequest r) async => SeekResponse();
  @override
  Future<SetSpeedResponse> setSpeed(SetSpeedRequest r) async =>
      SetSpeedResponse();
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  Future<SetVolumeResponse> setVolume(SetVolumeRequest r) async =>
      SetVolumeResponse();
  @override
  Future<SetPitchResponse> setPitch(SetPitchRequest r) async =>
      SetPitchResponse();
  @override
  Future<SetSkipSilenceResponse> setSkipSilence(
    SetSkipSilenceRequest r,
  ) async => SetSkipSilenceResponse();
  @override
  Future<SetLoopModeResponse> setLoopMode(SetLoopModeRequest r) async =>
      SetLoopModeResponse();
  @override
  Future<SetShuffleModeResponse> setShuffleMode(
    SetShuffleModeRequest r,
  ) async => SetShuffleModeResponse();
}

class FakePaths extends PathProviderPlatform {
  final String root;
  FakePaths(this.root);
  @override
  Future<String?> getApplicationSupportPath() async => root;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fake = FakeAudio();
  final doc = ReadingDoc.fromJson(
    jsonDecode(File('assets/content/texts/a_scuola.json').readAsStringSync()),
    key: 'a_scuola',
    audioPath: 'a_scuola',
    level: 'A1',
  );
  late Directory dir;

  setUpAll(() {
    dir = Directory.systemTemp.createTempSync('leggendo_audio');
    PathProviderPlatform.instance = FakePaths(dir.path);
    JustAudioPlatform.instance = fake;
    for (final s in doc.sentences) {
      File('${dir.path}/audio/a_scuola/${s.index}.mp3')
        ..createSync(recursive: true)
        ..writeAsBytesSync(List.filled(300, 1));
      File('${dir.path}/audio/a_scuola/${s.index}.json')
          .writeAsStringSync('[]');
    }
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final c in ['flutter_tts', 'com.ryanheise.audio_session']) {
      m.setMockMethodCallHandler(MethodChannel(c), (_) async => null);
    }
  });
  tearDownAll(() => dir.deleteSync(recursive: true));

  Future<void> wait([int ms = 150]) =>
      Future.delayed(Duration(milliseconds: ms));
  int files() =>
      Directory('${dir.path}/audio/a_scuola')
          .listSync()
          .where((f) => f.path.endsWith('.mp3'))
          .length;

  test('reprend à la phrase enregistrée, puis enchaîne', () async {
    final a = ReaderAudio(doc)..startAt = 4;
    await a.toggle();
    await wait();
    expect(a.current, 4);
    expect(a.playing, isTrue);
    expect(a.source, VoiceSource.studio);
    fake.players.last.emit(ProcessingStateMessage.completed);
    await wait();
    expect(a.current, 5);
    expect(a.playing, isTrue, reason: 'pas de fausse pause entre deux phrases');
    a.dispose();
  });

  test('casque débranché : le bouton suit, une touche suffit', () async {
    final a = ReaderAudio(doc);
    await a.toggle();
    await wait();
    fake.players.last.data.add(PlayerDataMessage(playing: false));
    await wait(30);
    expect(a.playing, isFalse);
    await a.toggle();
    await wait(30);
    expect(a.playing, isTrue);
    a.dispose();
  });

  test('« Suivante » touché très vite : aucun fichier supprimé', () async {
    final before = files();
    final a = ReaderAudio(doc);
    await a.toggle();
    for (var i = 0; i < 5; i++) {
      unawaited(a.next());
      await wait(8);
    }
    await wait(300);
    expect(files(), before);
    expect(a.source, VoiceSource.studio);
    expect(a.playing, isTrue);
    expect(a.current, 5);
    a.dispose();
  });
}

import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/domain/capabilities.dart';
import 'package:belen_star/core/models/publish_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/features/publish/bloc/publish_bloc.dart';
import 'package:belen_star/features/publish/data/publish_repository.dart';

class _Repo implements PublishRepository {
  int publishCalls = 0;
  int retryCalls = 0;
  Object? publishError;
  Object? retryError;
  Future<ReportResult> Function()? reportImpl;
  Object? posterError;

  @override
  Future<PosterResult> poster(String caseId, {String lang = 'es'}) async {
    if (posterError != null) throw posterError!;
    return const PosterResult(posterUrl: 'https://x/p.png');
  }

  @override
  Future<ReportResult> report(String caseId, {String lang = 'es'}) => reportImpl!();

  @override
  Future<Map<Channel, PublishResult>> publish(
      String caseId, List<Channel> channels,
      {String lang = 'es'}) async {
    publishCalls++;
    if (publishError != null) throw publishError!;
    return {
      for (final c in channels)
        c: PublishResult(channel: c, status: PublishStatus.failed),
    };
  }

  @override
  Future<PublishResult> retry(String caseId, Channel channel,
      {String lang = 'es'}) async {
    retryCalls++;
    if (retryError != null) throw retryError!;
    return PublishResult(channel: channel, status: PublishStatus.success);
  }
}

CaseCapabilities _caps({bool owner = true, bool open = true}) =>
    CaseCapabilities(
      showMap: true,
      showPublishResults: owner,
      canEdit: owner && open,
      canChangeStatus: true,
      canPublish: owner && open,
      canPosterReport: true,
      canUpload: true,
      isOwner: owner,
    );

PublishBloc _bloc(_Repo r,
        {CaseCapabilities? caps,
        Map<Channel, PublishResult> initial = const {},
        Duration timeout = const Duration(seconds: 30)}) =>
    PublishBloc(
        repository: r,
        caseId: 'c1',
        capabilities: caps ?? _caps(),
        initialResults: initial,
        timeout: timeout);

void main() {
  test('publish stores one result per channel; invalid selections do not call',
      () async {
    final r = _Repo();
    final b = _bloc(r);
    b.add(const PublishSubmitted([]));
    b.add(const PublishSubmitted([Channel.facebook, Channel.facebook]));
    await Future<void>.delayed(Duration.zero);
    expect(r.publishCalls, 0);
    b.add(const PublishSubmitted([Channel.facebook, Channel.tiktok]));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(b.state.results.keys.toSet(), {Channel.facebook, Channel.tiktok});
    await b.close();
  });

  test('retry replaces only that channel; no automatic retry', () async {
    final r = _Repo();
    const other = PublishResult(
        channel: Channel.whatsapp, status: PublishStatus.failed, reason: 'x');
    final b = _bloc(r, initial: {
      Channel.facebook:
          const PublishResult(channel: Channel.facebook, status: PublishStatus.failed),
      Channel.whatsapp: other,
    });
    b.add(const RetryRequested(Channel.facebook));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(r.retryCalls, 1);
    expect(b.state.results[Channel.facebook]!.status, PublishStatus.success);
    expect(b.state.results[Channel.whatsapp], other);
    await b.close();
  });

  test('409 hides publish actions; staff non-owner cannot publish or retry',
      () async {
    final r = _Repo()..publishError = const ConflictFailure(message: 'c');
    final b = _bloc(r);
    b.add(const PublishSubmitted([Channel.facebook]));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(b.state.publishHidden, isTrue);
    expect(b.state.conflict, isTrue);
    b.add(const PublishSubmitted([Channel.facebook]));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(r.publishCalls, 1);
    await b.close();

    final r2 = _Repo();
    final s = _bloc(r2, caps: _caps(owner: false), initial: {
      Channel.facebook:
          const PublishResult(channel: Channel.facebook, status: PublishStatus.failed),
    });
    s.add(const PublishSubmitted([Channel.facebook]));
    s.add(const RetryRequested(Channel.facebook));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(r2.publishCalls + r2.retryCalls, 0);
    await s.close();
  });

  test('poster error exposes step; report times out', () async {
    final r = _Repo()
      ..posterError = const ServerFailure(status: 502, step: 'render')
      ..reportImpl = () => Future<ReportResult>.delayed(
          const Duration(milliseconds: 200),
          () => throw StateError('late'));
    final b = _bloc(r, timeout: const Duration(milliseconds: 20));
    b.add(const PosterRequested());
    b.add(const ReportRequested());
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(b.state.posterError?.step, 'render');
    expect(b.state.reportPhase, AsyncPhase.error);
    expect(b.state.reportError?.message, kTimeoutMessage);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await b.close();
  });
}

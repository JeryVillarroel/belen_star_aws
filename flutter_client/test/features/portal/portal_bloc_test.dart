import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/features/portal/bloc/portal_bloc.dart';
import 'package:belen_star/features/portal/data/portal_repository.dart';

class _Repo implements PortalRepository {
  final List<({double? lat, double? lon, int limit})> calls = [];
  List<PublicCase> result = const [PublicCase(caseId: 'a', fullName: 'Ana')];
  Failure? fail;

  @override
  Future<List<PublicCase>> fetch({double? lat, double? lon, required int limit, String? country}) async {
    calls.add((lat: lat, lon: lon, limit: limit));
    if (fail != null) throw fail!;
    return result;
  }
}

void main() {
  group('PortalBloc', () {
    test('open: requests limit 50 with no lat/lon and emits Loading then Loaded', () async {
      final repo = _Repo();
      final b = PortalBloc(repository: repo);
      final states = <PortalState>[];
      final sub = b.stream.listen(states.add);
      b.add(const PortalOpened());
      await b.stream.firstWhere((s) => s is PortalLoaded);
      expect(repo.calls.single, (lat: null, lon: null, limit: 50));
      expect(states.first, isA<PortalLoading>());
      expect((b.state as PortalLoaded).cases.single.caseId, 'a');
      await sub.cancel();
      await b.close();
    });

    test('refresh: requests limit 50 with no lat/lon again', () async {
      final repo = _Repo();
      final b = PortalBloc(repository: repo);
      b.add(const PortalOpened());
      await b.stream.firstWhere((s) => s is PortalLoaded);
      b.add(const PortalRefreshed());
      await b.stream.firstWhere((s) => s is PortalLoading);
      await b.stream.firstWhere((s) => s is PortalLoaded);
      expect(repo.calls.length, 2);
      expect(repo.calls.last, (lat: null, lon: null, limit: 50));
      await b.close();
    });

    test('empty result emits PortalEmpty', () async {
      final repo = _Repo()..result = const [];
      final b = PortalBloc(repository: repo);
      b.add(const PortalOpened());
      await b.stream.firstWhere((s) => s is PortalEmpty);
      await b.close();
    });

    test('failure emits PortalError carrying the failure', () async {
      final repo = _Repo()..fail = const NetworkFailure();
      final b = PortalBloc(repository: repo);
      b.add(const PortalOpened());
      final s = await b.stream.firstWhere((s) => s is PortalError) as PortalError;
      expect(s.failure, isA<NetworkFailure>());
      await b.close();
    });

    test('retry after failure reloads and recovers', () async {
      final repo = _Repo()..fail = const NetworkFailure();
      final b = PortalBloc(repository: repo);
      b.add(const PortalOpened());
      await b.stream.firstWhere((s) => s is PortalError);
      repo.fail = null;
      b.add(const PortalRefreshed());
      await b.stream.firstWhere((s) => s is PortalLoaded);
      expect(repo.calls.length, 2);
      expect(repo.calls.last, (lat: null, lon: null, limit: 50));
      await b.close();
    });
  });
}

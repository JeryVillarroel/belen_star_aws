import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/domain/home_mode.dart';
import 'package:belen_star/core/domain/profile_group.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/features/cases/data/cases_repository.dart';
import 'package:belen_star/features/home/bloc/home_logic.dart';
import 'package:belen_star/features/portal/data/portal_repository.dart';

sealed class HomeEvent extends Equatable {
  const HomeEvent();
  @override
  List<Object?> get props => const [];
}

/// The Home opened for [viewer].
class HomeStarted extends HomeEvent {
  const HomeStarted(this.viewer);
  final Viewer viewer;
  @override
  List<Object?> get props => [viewer.sub, viewer.groups];
}

/// A status chip was toggled (staff, default view only).
class HomeStatusToggled extends HomeEvent {
  const HomeStatusToggled(this.status);
  final String status;
  @override
  List<Object?> get props => [status];
}

/// The Scope_Switch changed.
class HomeScopeChanged extends HomeEvent {
  const HomeScopeChanged(this.scope);
  final HomeScope scope;
  @override
  List<Object?> get props => [scope];
}

class HomeRetried extends HomeEvent {
  const HomeRetried();
}

enum HomeStatus { loading, loaded, failure }

class HomeState extends Equatable {
  const HomeState({
    this.mode = HomeMode.none,
    this.status = HomeStatus.loading,
    this.scope = HomeScope.defaultView,
    this.selected = homeDefaultStatuses,
    this.items = const [],
    this.failure,
  });

  final HomeMode mode;
  final HomeStatus status;
  final HomeScope scope;
  final Set<String> selected;
  final List<HomeCardItem> items;
  final Failure? failure;

  HomeState copyWith({
    HomeMode? mode,
    HomeStatus? status,
    HomeScope? scope,
    Set<String>? selected,
    List<HomeCardItem>? items,
    Failure? Function()? failure,
  }) => HomeState(
    mode: mode ?? this.mode,
    status: status ?? this.status,
    scope: scope ?? this.scope,
    selected: selected ?? this.selected,
    items: items ?? this.items,
    failure: failure != null ? failure() : this.failure,
  );

  @override
  List<Object?> get props => [mode, status, scope, selected, items, failure];
}

/// Loads the Home carousel cases for the viewer mode and scope.
/// The latest selection wins: results of superseded loads are discarded.
class HomeBloc extends Bloc<HomeEvent, HomeState> {
  HomeBloc({
    required CasesRepository casesRepository,
    required PortalRepository portalRepository,
  }) : _cases = casesRepository,
       _portal = portalRepository,
       super(const HomeState()) {
    on<HomeStarted>((e, emit) {
      _viewer = e.viewer;
      return _load(emit, HomeState(mode: homeModeFor(e.viewer.groups)));
    });
    on<HomeStatusToggled>((e, emit) {
      if (_viewer == null ||
          state.mode != HomeMode.staff ||
          state.scope != HomeScope.defaultView ||
          !homeStatusOrder.contains(e.status)) {
        return Future<void>.value();
      }
      final next = Set<String>.of(state.selected);
      if (!next.remove(e.status)) next.add(e.status);
      return _load(emit, state.copyWith(selected: next));
    });
    on<HomeScopeChanged>((e, emit) {
      if (_viewer == null ||
          state.mode == HomeMode.none ||
          e.scope == state.scope) {
        return Future<void>.value();
      }
      return _load(emit, state.copyWith(scope: e.scope));
    });
    on<HomeRetried>((e, emit) {
      if (_viewer == null) return Future<void>.value();
      return _load(emit, state);
    });
  }

  final CasesRepository _cases;
  final PortalRepository _portal;
  Viewer? _viewer;
  int _token = 0;

  Future<void> _load(Emitter<HomeState> emit, HomeState base) async {
    final token = ++_token;
    final viewer = _viewer!;
    final mode = base.mode;
    final scope = base.scope;
    final selected = base.selected;
    emit(
      base.copyWith(
        status: HomeStatus.loading,
        items: const [],
        failure: () => null,
      ),
    );
    try {
      final List<HomeCardItem> items;
      if (usesPublicRoute(mode, scope)) {
        final list = await _portal.fetch(limit: homePublicCaseLimit);
        items = projectPublicCases(list);
      } else {
        final plan = statusesToRequest(mode, selected, scope: scope);
        final lists = await Future.wait([
          for (final s in plan) _cases.list(status: s, limit: homeCaseLimit),
        ]);
        final projected = projectForMode(
          mode,
          mergeNewestFirst(lists),
          viewerSub: viewer.sub,
          selected: selected,
          scope: scope,
        );
        items = [for (final c in projected) HomeCardItem.fromRecord(c)];
      }
      if (token != _token || isClosed) return;
      emit(base.copyWith(status: HomeStatus.loaded, items: items));
    } on Failure catch (f) {
      if (token != _token || isClosed) return;
      emit(
        base.copyWith(
          status: HomeStatus.failure,
          items: const [],
          failure: () => f,
        ),
      );
    } catch (_) {
      if (token != _token || isClosed) return;
      emit(
        base.copyWith(
          status: HomeStatus.failure,
          items: const [],
          failure: () => const UnknownFailure(),
        ),
      );
    }
  }
}

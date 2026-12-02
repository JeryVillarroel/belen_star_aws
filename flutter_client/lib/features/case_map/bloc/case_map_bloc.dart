import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/models/map_models.dart';
import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/features/case_map/bloc/map_logic.dart';

sealed class CaseMapEvent extends Equatable {
  const CaseMapEvent();
  @override
  List<Object?> get props => [];
}

class Loaded extends CaseMapEvent {
  const Loaded({required this.lastSeen, required this.sightings});
  final MapMarker lastSeen;
  final List<Sighting> sightings;
  @override
  List<Object?> get props => [lastSeen, sightings];
}

class FilterChanged extends CaseMapEvent {
  const FilterChanged(this.filter);
  final SightingFilter filter;
  @override
  List<Object?> get props => [filter];
}

class PathToggled extends CaseMapEvent {
  const PathToggled();
}

class MarkerSelected extends CaseMapEvent {
  const MarkerSelected(this.sightingId);
  final String sightingId;
  @override
  List<Object?> get props => [sightingId];
}

class ListItemSelected extends CaseMapEvent {
  const ListItemSelected(this.sightingId);
  final String sightingId;
  @override
  List<Object?> get props => [sightingId];
}

/// Clears the current selection (closes the detail panel).
class SelectionCleared extends CaseMapEvent {
  const SelectionCleared();
}

class ResetView extends CaseMapEvent {
  const ResetView();
}

class TilesFailed extends CaseMapEvent {
  const TilesFailed();
}

enum CaseMapStatus { loading, ready }

/// Where the current selection came from, so the view can scroll the list
/// (map selection) or center the map (list selection) (Req 9.17).
enum SelectionSource { none, map, list }

class CaseMapState extends Equatable {
  const CaseMapState({
    this.lastSeen,
    this.sightings = const [],
    this.filter = const SightingFilter(),
    this.showPath = false,
    this.selectedId,
    this.selectionSource = SelectionSource.none,
    this.status = CaseMapStatus.loading,
    this.tilesFailed = false,
    this.resetCount = 0,
    this.visible = const [],
  });

  final MapMarker? lastSeen;

  /// All sightings of the case.
  final List<Sighting> sightings;
  final SightingFilter filter;
  final bool showPath;
  final String? selectedId;
  final SelectionSource selectionSource;
  final CaseMapStatus status;
  final bool tilesFailed;

  /// Incremented by every ResetView so the view refits the camera (Req 9.13).
  final int resetCount;

  /// Sightings inside [filter], ascending by time.
  final List<Sighting> visible;

  /// Sighting markers of [visible] with order numbers 1..n.
  List<MapMarker> get sightingMarkerList => sightingMarkers(visible);

  /// Path points when the option is on: Last_Seen then sightings (Req 9.19).
  List<MapMarker> get path => showPath && lastSeen != null
      ? pathMarkers(lastSeen!, visible)
      : const [];

  /// True when the case has no sightings at all (Req 9.20).
  bool get isEmpty => status == CaseMapStatus.ready && sightings.isEmpty;

  CaseMapState copyWith({
    MapMarker? lastSeen,
    List<Sighting>? sightings,
    SightingFilter? filter,
    bool? showPath,
    Object? selectedId = _keep,
    SelectionSource? selectionSource,
    CaseMapStatus? status,
    bool? tilesFailed,
    int? resetCount,
    List<Sighting>? visible,
  }) =>
      CaseMapState(
        lastSeen: lastSeen ?? this.lastSeen,
        sightings: sightings ?? this.sightings,
        filter: filter ?? this.filter,
        showPath: showPath ?? this.showPath,
        selectedId: identical(selectedId, _keep)
            ? this.selectedId
            : selectedId as String?,
        selectionSource: selectionSource ?? this.selectionSource,
        status: status ?? this.status,
        tilesFailed: tilesFailed ?? this.tilesFailed,
        resetCount: resetCount ?? this.resetCount,
        visible: visible ?? this.visible,
      );

  static const Object _keep = Object();

  @override
  List<Object?> get props => [
        lastSeen,
        sightings,
        filter,
        showPath,
        selectedId,
        selectionSource,
        status,
        tilesFailed,
        resetCount,
        visible,
      ];
}

class CaseMapBloc extends Bloc<CaseMapEvent, CaseMapState> {
  CaseMapBloc({DateTime Function()? clock})
      : _clock = clock ?? DateTime.now,
        super(const CaseMapState()) {
    on<Loaded>(_onLoaded);
    on<FilterChanged>(_onFilter);
    on<PathToggled>(
        (e, emit) => emit(state.copyWith(showPath: !state.showPath)));
    on<MarkerSelected>(_onMarker);
    on<ListItemSelected>(_onListItem);
    on<SelectionCleared>((e, emit) => emit(state.copyWith(
        selectedId: null, selectionSource: SelectionSource.none)));
    on<ResetView>(
        (e, emit) => emit(state.copyWith(resetCount: state.resetCount + 1)));
    on<TilesFailed>((e, emit) => emit(state.copyWith(tilesFailed: true)));
  }

  final DateTime Function() _clock;

  List<Sighting> _visible(List<Sighting> all, SightingFilter f) =>
      chronological(filterSightings(all, f, now: _clock()));

  void _onLoaded(Loaded e, Emitter<CaseMapState> emit) {
    emit(state.copyWith(
      lastSeen: e.lastSeen,
      sightings: e.sightings,
      visible: _visible(e.sightings, state.filter),
      status: CaseMapStatus.ready,
      selectedId: null,
      selectionSource: SelectionSource.none,
    ));
  }

  void _onFilter(FilterChanged e, Emitter<CaseMapState> emit) {
    final visible = _visible(state.sightings, e.filter);
    final stillVisible =
        visible.any((s) => s.sightingId == state.selectedId);
    emit(state.copyWith(
      filter: e.filter,
      visible: visible,
      selectedId: stillVisible ? state.selectedId : null,
      selectionSource:
          stillVisible ? state.selectionSource : SelectionSource.none,
    ));
  }

  void _select(String id, SelectionSource src, Emitter<CaseMapState> emit) {
    if (!state.visible.any((s) => s.sightingId == id)) return;
    emit(state.copyWith(selectedId: id, selectionSource: src));
  }

  void _onMarker(MarkerSelected e, Emitter<CaseMapState> emit) =>
      _select(e.sightingId, SelectionSource.map, emit);

  void _onListItem(ListItemSelected e, Emitter<CaseMapState> emit) =>
      _select(e.sightingId, SelectionSource.list, emit);
}

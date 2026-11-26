import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/models/ordering.dart';
import 'package:belen_star/core/models/sighting_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/features/sightings/data/sightings_repository.dart';

sealed class SightingListEvent extends Equatable {
  const SightingListEvent();
  @override
  List<Object?> get props => const <Object?>[];
}

/// Load (or reload) the sightings of the case.
final class Loaded extends SightingListEvent {
  const Loaded();
}

enum SightingListStatus { initial, loading, loaded, forbidden, failure }

class SightingListState extends Equatable {
  const SightingListState({
    this.status = SightingListStatus.initial,
    this.sightings = const <Sighting>[],
    this.failure,
  });

  final SightingListStatus status;

  /// Newest first (Req 13.7).
  final List<Sighting> sightings;
  final Failure? failure;

  @override
  List<Object?> get props => <Object?>[status, sightings, failure];
}

/// Lists the sightings of a case for a Staff_User or Case_Owner (Req 13.7).
class SightingListBloc extends Bloc<SightingListEvent, SightingListState> {
  SightingListBloc({required this.repository, required this.caseId})
      : super(const SightingListState()) {
    on<Loaded>(_onLoaded);
  }

  final SightingsRepository repository;
  final String caseId;

  Future<void> _onLoaded(Loaded e, Emitter<SightingListState> emit) async {
    emit(const SightingListState(status: SightingListStatus.loading));
    try {
      final List<Sighting> items = await repository.list(caseId);
      emit(SightingListState(
        status: SightingListStatus.loaded,
        sightings: sortSightingsNewestFirst(items),
      ));
    } on Failure catch (f) {
      // 403 means the user may not see the list (Req 13.12).
      emit(SightingListState(
        status: f.status == 403
            ? SightingListStatus.forbidden
            : SightingListStatus.failure,
        failure: f,
      ));
    } on Object {
      emit(const SightingListState(
          status: SightingListStatus.failure, failure: UnknownFailure()));
    }
  }
}

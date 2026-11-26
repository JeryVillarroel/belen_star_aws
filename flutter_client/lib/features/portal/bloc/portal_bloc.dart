import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/models/case_models.dart';
import 'package:belen_star/core/models/countries.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/features/portal/data/portal_repository.dart';

/// Number of Active_Cases requested on every load.
const int _portalRequestLimit = 50;

/// Client-side country filter (Requirements 4.13, 12.3): keeps only the cases
/// whose `country` equals [country], preserving the original order.
List<PublicCase> filterByCountry(List<PublicCase> cases, String country) =>
    <PublicCase>[for (final PublicCase c in cases) if (c.country == country) c];

sealed class PortalEvent extends Equatable {
  const PortalEvent();
  @override
  List<Object?> get props => const <Object?>[];
}

/// The Portal opened: load the list.
class PortalOpened extends PortalEvent {
  const PortalOpened();
}

/// Retry / refresh action.
class PortalRefreshed extends PortalEvent {
  const PortalRefreshed();
}

/// The user picked a country in the Country_Filter.
class PortalCountrySelected extends PortalEvent {
  const PortalCountrySelected(this.country);
  final String country;
  @override
  List<Object?> get props => <Object?>[country];
}
sealed class PortalState extends Equatable {
  const PortalState({this.selectedCountry = defaultCountryCode});

  /// Country_Code currently used to filter the Portal list.
  final String selectedCountry;

  @override
  List<Object?> get props => <Object?>[selectedCountry];
}

class PortalInitial extends PortalState {
  const PortalInitial({super.selectedCountry});
}

class PortalLoading extends PortalState {
  const PortalLoading({super.selectedCountry});
}

class PortalLoaded extends PortalState {
  const PortalLoaded({required this.cases, super.selectedCountry});
  final List<PublicCase> cases;

  @override
  List<Object?> get props => <Object?>[selectedCountry, cases];
}

class PortalEmpty extends PortalState {
  const PortalEmpty({super.selectedCountry});
}

class PortalError extends PortalState {
  const PortalError({required this.failure, super.selectedCountry});
  final Failure failure;
  @override
  List<Object?> get props => <Object?>[selectedCountry, failure];
}

class PortalBloc extends Bloc<PortalEvent, PortalState> {
  PortalBloc({required PortalRepository repository})
      : _repo = repository,
        super(const PortalInitial()) {
    on<PortalOpened>((PortalOpened e, Emitter<PortalState> emit) => _load(emit, state.selectedCountry));
    on<PortalRefreshed>((PortalRefreshed e, Emitter<PortalState> emit) => _load(emit, state.selectedCountry));
    on<PortalCountrySelected>((PortalCountrySelected e, Emitter<PortalState> emit) {
      if (e.country == state.selectedCountry) return Future<void>.value();
      return _load(emit, e.country);
    });
  }

  final PortalRepository _repo;

  Future<void> _load(Emitter<PortalState> emit, String country) async {
    emit(PortalLoading(selectedCountry: country));
    try {
      final List<PublicCase> cases =
          await _repo.fetch(lat: null, lon: null, limit: _portalRequestLimit, country: country);
      if (state.selectedCountry != country) return; // stale response
      emit(cases.isEmpty
          ? PortalEmpty(selectedCountry: country)
          : PortalLoaded(cases: cases, selectedCountry: country));
    } on Failure catch (f) {
      if (state.selectedCountry != country) return;
      emit(PortalError(failure: f, selectedCountry: country));
    } catch (_) {
      if (state.selectedCountry != country) return;
      emit(PortalError(failure: const UnknownFailure(), selectedCountry: country));
    }
  }
}